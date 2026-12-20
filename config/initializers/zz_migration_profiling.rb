# frozen_string_literal: true

# Profiling only, never merged. Install as config/initializers/zz_migration_profiling.rb and set
# MIGRATION_PROFILING=1. Each job writes one JSON line per span path to MIGRATION_PROFILING_LOG (or LOG_DIR).
require 'fileutils'
require 'json'
require 'socket'

module MigrationProfiling
  module_function

  def enabled? = ENV['MIGRATION_PROFILING'] == '1'

  # One file per host under MIGRATION_PROFILING_LOG_DIR: appends from several hosts to one NFS file can interleave.
  def log_path
    dir = ENV.fetch('MIGRATION_PROFILING_LOG_DIR', nil)
    return File.join(dir, "#{Socket.gethostname}.jsonl") if dir

    ENV.fetch('MIGRATION_PROFILING_LOG') { Rails.root.join('log/migration_profiling.jsonl').to_s }
  end

  def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC, :float_millisecond)
  def context = Thread.current[:migration_profiling]

  # Nests spans in the app's own traces where OpenTelemetry is configured.
  def tracer
    return @tracer if defined?(@tracer)

    @tracer = (OpenTelemetry.tracer_provider.tracer('migration_profiling') if defined?(OpenTelemetry::SDK))
  end

  def write(record)
    @mutex ||= Mutex.new
    @mutex.synchronize do
      # Reopen after fork so each GoodJob/Puma process appends through its own handle.
      @io = nil unless @pid == Process.pid
      FileUtils.mkdir_p(File.dirname(log_path)) unless @io
      @io ||= File.open(log_path, 'a').tap { |io| io.sync = true } # rubocop:disable Style/FileOpen
      @pid = Process.pid
      @io.puts(JSON.generate(record.merge(pid: Process.pid, at: Time.now.utc.iso8601(3))))
    end
  end

  def span(name, &)
    ctx = context
    return yield unless ctx

    ctx[:stack].push(name)
    path = ctx[:stack].join(' > ')
    start = clock
    begin
      tracer ? tracer.in_span(name, &) : yield
    ensure
      totals = ctx[:paths][path]
      totals[:count] += 1
      totals[:ms] += clock - start
      ctx[:stack].pop
    end
  end

  def record_sql(event)
    ctx = context
    return unless ctx && event.payload[:name] != 'SCHEMA'

    ctx[:sql_count] += 1
    ctx[:sql_ms] += event.duration
    totals = ctx[:paths][ctx[:stack].join(' > ')] unless ctx[:stack].empty?
    return unless totals

    totals[:sql_count] += 1
    totals[:sql_ms] += event.duration
  end

  # Jobs run inline by another job (perform_now) get their own context; the outer job's is restored after.
  def around_job(job, &)
    outer = Thread.current[:migration_profiling]
    start_wall = Time.now.utc
    ctx = Thread.current[:migration_profiling] = {
      stack: [], sql_count: 0, sql_ms: 0.0,
      paths: Hash.new { |h, k| h[k] = { count: 0, ms: 0.0, sql_count: 0, sql_ms: 0.0 } }
    }
    # A start line lets the report count jobs killed before they finished (e.g. OOMKilled).
    write(type: 'start', job: job.class.name, job_id: job.job_id)
    start = clock
    error = nil
    begin
      sample(job, &)
    rescue Exception => e # rubocop:disable Lint/RescueException
      error = e.class.name
      raise
    ensure
      Thread.current[:migration_profiling] = outer
      finish(job, ctx, start_wall, clock - start, error)
    end
  end

  # Never lets a profiling failure fail or retry the job.
  def finish(job, ctx, start_wall, duration, error)
    base = { job: job.class.name, job_id: job.job_id, arg: simple_arg(job) }
    write(base.merge(type: 'job', ms: duration.round(2), wait_ms: wait_ms(job, start_wall), error:,
                     executions: job.executions, sql_count: ctx[:sql_count], sql_ms: ctx[:sql_ms].round(2)))
    ctx[:paths].each do |path, t|
      write(base.merge(type: 'span', path:, count: t[:count], ms: t[:ms].round(2),
                       sql_count: t[:sql_count], sql_ms: t[:sql_ms].round(2)))
    end
  rescue StandardError => e
    Rails.logger.warn("migration profiling: #{e.class}: #{e.message}")
  end

  def simple_arg(job)
    arg = job.arguments.first
    arg if arg.is_a?(Integer) || arg.is_a?(String)
  end

  def wait_ms(job, start_wall)
    ready = job.scheduled_at || job.enqueued_at
    ready = Time.iso8601(ready) if ready.is_a?(String)
    ready && ((start_wall - ready.to_time) * 1000).round
  end

  def sample(job, &)
    limit = Integer(ENV.fetch('MIGRATION_PROFILING_STACKPROF', 0))
    @samples ||= 0
    return yield unless limit.positive? && job.is_a?(Bulkrax::ImportWorkJob) && defined?(StackProf) && @samples < limit

    @samples += 1
    StackProf.run(mode: :wall, raw: true, out: Rails.root.join("log/stackprof-#{Process.pid}-#{@samples}.dump").to_s, &)
  end

  # Prepends a timer around each named method that the class actually defines.
  def wrap(klass, methods, prefix: "#{klass.name}#")
    found = methods.select { |m| klass.method_defined?(m) || klass.private_method_defined?(m) }
    klass.prepend(Module.new do
      found.each do |m|
        define_method(m) { |*args, **kw, &blk| MigrationProfiling.span("#{prefix}#{m}") { super(*args, **kw, &blk) } }
      end
    end)
    found
  end

  def install
    wrapped = {}
    add = ->(klass, methods, **opts) { wrapped[klass.name] = wrap(klass, methods, **opts) }

    add.call(Bulkrax::Entry, %i[build])
    add.call(Bulkrax::CsvEntry, %i[build_metadata])
    add.call(Bulkrax::CsvParser, %i[records create_objects create_works])
    add.call(Bulkrax::Importer, %i[record_status])
    add.call(Bulkrax::ImporterRun.singleton_class, %i[find increment_counter decrement_counter], prefix: 'ImporterRun.')
    add.call(Bulkrax.object_factory, %i[run find create update])
    add.call(Hyrax.persister.class, %i[save save_all delete])
    add.call(Hyrax.query_service.class,
             Hyrax.query_service.class.public_instance_methods(false).grep(/\A(find|count)_/))
    add.call(Hyrax.index_adapter.class, %i[save save_all delete])
    add.call(RSolr::Client, %i[execute])

    publisher = Module.new do
      define_method(:publish) do |event_id, *args, **kw, &blk|
        MigrationProfiling.span("publish #{event_id}") { super(event_id, *args, **kw, &blk) }
      end
    end
    Hyrax.publisher.class.prepend(publisher)

    steps = Hyrax::Transactions::Container.keys.filter_map do |key|
      Hyrax::Transactions::Container[key].class
    rescue StandardError
      nil
    end
    steps.uniq.each { |klass| wrapped[klass.name] = wrap(klass, %i[call], prefix: "#{klass.name.delete_prefix('Hyrax::Transactions::')}#") }

    ActiveSupport::Notifications.subscribe('sql.active_record') { |event| record_sql(event) }
    write(type: 'setup', wrapped: wrapped.reject { |_, m| m.empty? }, missing: wrapped.select { |_, m| m.empty? }.keys)
  end
end

if MigrationProfiling.enabled?
  ActiveSupport.on_load(:active_job) do
    around_perform { |job, block| MigrationProfiling.around_job(job) { block.call } }
  end
  Rails.application.config.after_initialize { MigrationProfiling.install }
end
