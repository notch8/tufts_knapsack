# frozen_string_literal: true

module Migration
  # Each copied file set's key in the repository bucket, one file per batch. The parser reads the key
  # from here, and a rerun reuses it instead of copying the file set again.
  class CopyLog
    HEADERS = %w[source_identifier sha1 key].freeze

    def initialize(path)
      @path = path
      @keys = File.exist?(path) ? Migration.read_csv(path).to_h { |row| [row['source_identifier'], row['key']] } : {}
      @lock = Mutex.new
    end

    def key(id)
      @keys[id]
    end

    def add(id, sha1, key)
      @lock.synchronize do
        new_file = !File.exist?(@path)
        FileUtils.mkdir_p(File.dirname(@path))
        CSV.open(@path, 'a') do |csv|
          csv << HEADERS if new_file
          csv << [id, sha1, key]
        end
        @keys[id] = key
      end
    end
  end
end
