# frozen_string_literal: true

module HykuKnapsack
  # GET /monitoring/metrics: Puma and GoodJob gauges in Prometheus text format, for in-cluster scraping.
  class MonitoringMiddleware
    PATH = '/monitoring/metrics'

    PUMA_METRICS = {
      backlog: 'Requests accepted but not yet assigned a thread',
      running: 'Threads currently spawned',
      pool_capacity: 'Additional requests this process could accept now (0 = saturated)',
      max_threads: 'Configured maximum threads'
    }.freeze

    def initialize(app)
      @app = app
    end

    def call(env)
      return @app.call(env) unless env['PATH_INFO'] == PATH && env['REQUEST_METHOD'] == 'GET'

      [200, { 'content-type' => 'text/plain; version=0.0.4' }, [(puma_metrics + good_job_metrics).join]]
    end

    private

    def puma_metrics
      stats = puma_stats
      PUMA_METRICS.filter_map { |key, help| gauge("puma_#{key}", help, stats[key]) if stats.key?(key) }
    end

    # Puma.stats_hash raises NoMethodError until the launcher registers its stats, as under rake or a console.
    def puma_stats
      return {} unless defined?(Puma) && Puma.respond_to?(:stats_hash)

      Puma.stats_hash
    rescue NoMethodError
      {}
    end

    def good_job_metrics
      count, oldest = queued_jobs
      [
        gauge('good_job_queued_jobs', 'Jobs due to run that no worker has started (same on every web pod; use max() across pods)', count),
        gauge('good_job_queue_latency_seconds', 'How long the oldest queued job has been due (same on every web pod; use max() across pods)', oldest ? (Time.current - oldest).round(1) : 0)
      ]
    rescue ActiveRecord::ActiveRecordError
      # Puma's numbers matter most when the database is struggling.
      []
    end

    # This runs outside the Rails executor, so the connection has to be returned here.
    def queued_jobs
      GoodJob::Job.connection_pool.with_connection do
        GoodJob::Job.queued.pick(Arel.sql('COUNT(*)'), Arel.sql('MIN(scheduled_at)'))
      end
    end

    def gauge(name, help, value)
      "# HELP #{name} #{help}\n# TYPE #{name} gauge\n#{name} #{value}\n"
    end
  end
end
