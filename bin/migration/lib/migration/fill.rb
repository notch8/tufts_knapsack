# frozen_string_literal: true

require 'open3'

module Migration
  # Fills the app's derivatives folder with MIRA's derivatives for a batch's file sets, before the import, so the
  # import keeps them and generates only what is missing. This machine presigns each file in the drop bucket and
  # the app container downloads it, so the app never needs access to the drop bucket.
  class Fill
    NAMES = %w[thumbnail.jpeg mp3.mp3 mp4.mp4].freeze
    SLICE = 200
    BATCH_BYTES = 5 * 1024**3
    TIMEOUT = 1800
    ATTEMPTS = 3
    RESULTS = %i[filled present nothing failed].freeze
    DOWNLOAD = File.read(File.join(__dir__, 'download.rb'))
    LOCAL = %w[docker compose exec -T web].freeze

    RESULTS.each { |name| define_method(name) { @results[name] } }

    # Hyrax's derivative layout: the id in two-character folders, then the derivative's name.
    def self.pairtree(id)
      id.scan(/..?/).join('/')
    end

    # The app container to download into: the local web service, or CONTEXT/NAMESPACE/DEPLOYMENT on a cluster.
    def self.app(pod)
      return LOCAL unless pod

      context, namespace, deployment = pod.split('/', 3)
      ['kubectl', '--context', context, '-n', namespace, 'exec', '-i', "deploy/#{deployment}", '-c', 'hyrax', '--']
    end

    def initialize(client:, from:, app:, dry_run: false)
      @client = client
      @presigner = Aws::S3::Presigner.new(client:)
      @bucket, @prefix = Copy.location(from)
      @app = app
      @dry_run = dry_run
      @results = RESULTS.to_h { |name| [name, []] }
    end

    def run(ids)
      ids.each_slice(SLICE) { |slice| batches(slice.flat_map { |id| objects(id) }).each { |batch| download(batch) } }
      self
    end

    def to_s
      verb = @dry_run ? 'To fill' : 'Filled'
      ["#{verb}: #{filled.size}", "Already there: #{present.size}",
       Migration.listed('File sets with nothing to fill', nothing),
       Migration.listed('Failed', failed)].compact.join("\n")
    end

    def ok?
      failed.empty?
    end

    private

    def objects(id)
      prefix = "#{[@prefix, self.class.pairtree(id)].reject(&:empty?).join('/')}-"
      found = @client.list_objects_v2(bucket: @bucket, prefix:).contents
                     .select { |object| NAMES.include?(object.key.delete_prefix(prefix)) }
      @results[:nothing] << id if found.empty?
      found
    end

    def batches(objects)
      objects.each_with_object([]) do |object, batches|
        last = batches.last
        full = last.nil? || last.size == SLICE || last.sum(&:size) + object.size > BATCH_BYTES
        full ? batches << [object] : last << object
      end
    end

    def download(objects)
      out, err, status = attempt(objects)
      return objects.each { |object| @results[:failed] << "#{relative(object)} (#{err.lines.last.to_s.strip})" } unless status&.success?

      out.each_line { |line| record(*line.chomp.split("\t", 2)) }
    end

    def record(result, path)
      return @results[:failed] << "#{path} (#{result.delete_prefix('failed ')})" if result.start_with?('failed')

      @results[result == 'present' ? :present : :filled] << path
    end

    def attempt(objects, tries = 1)
      jobs = objects.map { |object| "#{presign(object)}\t#{relative(object)}\t#{object.size}\n" }
      result = capture(jobs.join)
      return result if result
      return ['', "ran past #{TIMEOUT}s #{tries} times in #{@app.join(' ')}", nil] if tries == ATTEMPTS

      attempt(objects, tries + 1)
    end

    def presign(object)
      @presigner.presigned_url(:get_object, bucket: @bucket, key: object.key, expires_in: 3600)
    end

    def relative(object)
      object.key.delete_prefix("#{@prefix}/")
    end

    def capture(input)
      Open3.popen3(*@app, 'ruby', '-e', DOWNLOAD, '--', *(@dry_run ? ['--dry-run'] : []), chdir: ROOT) do |stdin, stdout, stderr, wait|
        feed(stdin, input)
        out = Thread.new { stdout.read }
        err = Thread.new { stderr.read }
        return [out.value, err.value, wait.value] if wait.join(TIMEOUT)

        Process.kill('KILL', wait.pid)
        wait.join
        nil
      end
    end

    def feed(stdin, input)
      Thread.new do
        stdin.write(input)
      rescue IOError, Errno::EPIPE
        nil
      ensure
        stdin.close unless stdin.closed?
      end
    end
  end
end
