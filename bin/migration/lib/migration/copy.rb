# frozen_string_literal: true

require 'securerandom'

module Migration
  # Copies each file set's original, server side, from the drop bucket (Fedora's binary store, keyed by sha1)
  # to the repository bucket under the key an upload would get. The log keeps each file set's key, so a
  # rerun skips what is already there and never copies a file set twice.
  class Copy
    MAX_SINGLE_COPY = 5 * 1024**3
    RESULTS = %i[copied skipped missing small failed].freeze

    RESULTS.each { |name| define_method(name) { @results[name] } }

    def self.location(url)
      bucket, prefix = url.delete_prefix('s3://').split('/', 2)
      [bucket, prefix.to_s.chomp('/')]
    end

    # Fedora's file binary store: three two-character folders from the sha1, then the sha1.
    def self.source_key(prefix, sha1)
      [prefix, sha1[0, 2], sha1[2, 2], sha1[4, 2], sha1].reject(&:empty?).join('/')
    end

    # The prepared sheet's file sets that have a file, with their size from the manifest.
    def self.files(sheet, manifest)
      sheet.select { |row| row['model'] == Transform::FILE_SET && !row['sha1'].to_s.empty? }
           .map { |row| row.merge('bytes' => manifest.dig(row['source_identifier'], 'bytes').to_i) }
    end

    def initialize(client:, log:, from:, to:, dry_run: false)
      @client = client
      @log = log
      @source_bucket, @source_prefix = self.class.location(from)
      @target_bucket, = self.class.location(to)
      @dry_run = dry_run
      @results = RESULTS.to_h { |name| [name, []] }
      @lock = Mutex.new
    end

    def run(files, threads: 8)
      queue = Queue.new
      files.each { |row| queue << row }
      Array.new(threads) { Thread.new { while (row = pop(queue)) do handle(row) end } }.each(&:join)
      self
    end

    def to_s
      verb = @dry_run ? 'To copy' : 'Copied'
      ["#{verb}: #{copied.size}", "Already copied: #{skipped.size}",
       Migration.listed('Missing from the drop bucket', missing),
       Migration.listed("Under 4 KB, kept in Fedora's database, not copied", small),
       Migration.listed('Failed', failed)].compact.join("\n")
    end

    def ok?
      missing.empty? && failed.empty?
    end

    private

    def pop(queue)
      queue.pop(true)
    rescue ThreadError
      nil
    end

    def handle(row)
      id = row['source_identifier']
      bytes = row['bytes']
      return record(:small, id) if bytes < SMALL_FILE_BYTES

      key = @log.key(id)
      return record(:skipped, id) if key && exists?(@target_bucket, key)

      source_key = self.class.source_key(@source_prefix, row['sha1'])
      return record(:missing, "#{id} (#{source_key})") unless exists?(@source_bucket, source_key)
      return record(:copied, id) if @dry_run

      copy(id, row['sha1'], source_key, key || "#{id}/#{SecureRandom.uuid}", bytes)
    rescue StandardError => e
      record(:failed, "#{id} (#{e.message.empty? ? e.class.name : e.message})")
    end

    def copy(id, sha1, source_key, key, bytes)
      if bytes > MAX_SINGLE_COPY
        copy_large(source_key, key, bytes)
      else
        copied = @client.copy_object(bucket: @target_bucket, key:, copy_source: "#{@source_bucket}/#{source_key}",
                                     checksum_algorithm: 'SHA1').copy_object_result.checksum_sha1
        return mismatch(id, key, copied) unless hex(copied) == sha1
      end
      @log.add(id, sha1, key)
      record(:copied, id)
    end

    # A multipart copy's checksum is not the file's sha1, so a file over 5 GB is checked by size.
    def copy_large(source_key, key, bytes)
      Aws::S3::Object.new(@target_bucket, key, client: @client)
                     .copy_from("#{@source_bucket}/#{source_key}", multipart_copy: true, content_length: bytes)
      size = @client.head_object(bucket: @target_bucket, key:).content_length
      raise "copied #{size} bytes, expected #{bytes}" unless size == bytes
    end

    def mismatch(id, key, copied)
      @client.delete_object(bucket: @target_bucket, key:)
      record(:failed, "#{id} (sha1 #{hex(copied)} does not match the manifest)")
    end

    def hex(base64)
      base64.to_s.unpack1('m0').unpack1('H*')
    end

    def exists?(bucket, key)
      @client.head_object(bucket:, key:)
      true
    rescue Aws::S3::Errors::NotFound
      false
    end

    def record(list, item)
      @lock.synchronize { @results[list] << item }
    end
  end
end
