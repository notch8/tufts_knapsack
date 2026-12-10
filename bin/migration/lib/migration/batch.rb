# frozen_string_literal: true

module Migration
  # One delivered batch: a folder holding Tufts' metadata.csv and manifest.csv.
  class Batch
    attr_reader :name, :rows, :manifest

    def self.read(dir)
      new(File.basename(dir.chomp('/')),
          Migration.read_csv(File.join(dir, 'metadata.csv')),
          Migration.read_csv(File.join(dir, 'manifest.csv')))
    end

    def initialize(name, rows, manifest_rows)
      @name = name
      @rows = rows
      @manifest = manifest_rows.each_with_object({}) { |row, by_id| by_id[row['source_identifier']] = row }
    end

    def headers
      rows.flat_map(&:keys).uniq
    end
  end
end
