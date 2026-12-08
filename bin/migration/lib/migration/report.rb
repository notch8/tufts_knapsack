# frozen_string_literal: true

module Migration
  # What a person reads before importing: counts, what was left out, and what stops the batch.
  class Report
    def initialize(batch, transform, stops)
      @batch = batch
      @transform = transform
      @stops = stops
    end

    def to_s
      [summary, excluded, without_file, small_files, stop_lines].compact.flatten.join("\n")
    end

    private

    def summary
      counts = @transform.rows.group_by { |row| row['tufts_work_type'] || row['model'] }.transform_values(&:size)
      "#{@batch.name}: #{@transform.rows.size} #{@transform.rows.size == 1 ? 'row' : 'rows'} (#{counts.sort.map { |k, v| "#{k} #{v}" }.join(', ')})"
    end

    def excluded
      return if @transform.excluded.empty?

      by_model = @transform.excluded.group_by { |row| row['model'] }.transform_values(&:size)
      "Left out, not migrating: #{@transform.excluded.size} (#{by_model.sort.map { |k, v| "#{k} #{v}" }.join(', ')})"
    end

    def without_file
      ids = @transform.rows.select { |row| fileless?(row) }.map { |row| row['source_identifier'] }
      "Created without a file (no file in MIRA): #{ids.size} (#{ids.first(5).join(', ')})" if ids.any?
    end

    def fileless?(row)
      entry = @batch.manifest[row['source_identifier']]
      row['model'] == Transform::FILE_SET && row['sha1'].to_s.empty? && entry && entry['bytes'].to_s.empty?
    end

    def small_files
      ids = @transform.rows.map { |row| row['source_identifier'] }
      small = @batch.manifest.values.select do |entry|
        ids.include?(entry['source_identifier']) && !entry['bytes'].to_s.empty? && entry['bytes'].to_i < SMALL_FILE_BYTES
      end
      return if small.empty?

      "Files under 4 KB (stored in Fedora's database, not in the folder copy): #{small.size} " \
        "(#{small.first(5).map { |e| e['file'] }.join(', ')})"
    end

    def stop_lines
      @stops.empty? ? 'Pre-flight: OK' : ['Pre-flight: STOP', *@stops.map { |stop| "  #{stop}" }]
    end
  end
end
