# frozen_string_literal: true

module Migration
  # Turns a delivered batch into the sheet every environment imports.
  class Transform
    COLLECTION = 'Collection'
    FILE_SET = 'FileSet'

    attr_reader :headers, :rows, :excluded

    def initialize(batch, depositors: {}, migration_user: nil, mapping: MAPPING)
      @batch = batch
      @depositors = depositors
      @migration_user = migration_user
      @mapping = mapping
      run
    end

    def work?(row)
      ![COLLECTION, FILE_SET].include?(row['model'])
    end

    private

    def run
      @excluded = excluded_rows
      kept = @batch.rows.reject { |row| @excluded.include?(row) }
      @rows = kept.map { |row| transform(row) }
      @headers = @batch.headers
      @headers |= ['tufts_work_type'] if @rows.any? { |row| work?(row) }
      @headers |= ['sha1'] if @rows.any? { |row| row['model'] == FILE_SET }
    end

    def excluded_rows
      roots = @batch.rows.select { |row| @mapping['excluded_models'].include?(row['model']) }
      excluded_ids = roots.map { |row| row['source_identifier'] }
      loop do
        before = excluded_ids.size
        @batch.rows.each do |row|
          id = row['source_identifier']
          excluded_ids << id if !excluded_ids.include?(id) && Migration.numbered(row, 'parents').any? { |p| excluded_ids.include?(p) }
        end
        break if excluded_ids.size == before
      end
      @batch.rows.select { |row| excluded_ids.include?(row['source_identifier']) }
    end

    def transform(row)
      row = row.dup
      original = row['model']
      row['model'] = @mapping['models'].fetch(original, original)
      row['tufts_work_type'] = original if work?(row) && row['tufts_work_type'].to_s.empty?
      map_visibility(row)
      map_depositor(row) if work?(row)
      add_sha1(row) if row['model'] == FILE_SET
      row
    end

    def map_visibility(row)
      @mapping['visibility_columns'].each do |column|
        value = row[column].to_s.strip
        row[column] = @mapping['visibility'].fetch(value, value) if row.key?(column)
      end
    end

    def map_depositor(row)
      uid = row['depositor'].to_s.strip
      return if uid.empty?

      if @mapping['placeholder_depositors'].include?(uid)
        row['depositor'] = @migration_user if @migration_user
      elsif @depositors.key?(uid)
        row['depositor'] = @depositors[uid]
      end
    end

    def add_sha1(row)
      entry = @batch.manifest[row['source_identifier']]
      row['sha1'] = entry['checksum'] if entry && entry['checksum_algorithm'].to_s.casecmp?('SHA1')
    end
  end
end
