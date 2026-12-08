# frozen_string_literal: true

module Migration
  # Everything that would import wrong. The migration factory skips validation, so this is the
  # only place a missing required value is caught.
  class Preflight
    VISIBILITIES = %w[open authenticated restricted].freeze
    SHOWN = 5

    def initialize(transform, manifest, known_ids: [])
      @transform = transform
      @rows = transform.rows
      @manifest = manifest
      @ids = @rows.map { |row| row['source_identifier'] }
      @known = @ids | known_ids
      @excluded_ids = transform.excluded.map { |row| row['source_identifier'] }
    end

    def stops
      [unknown_models, missing_required, unmatched_files, no_sha1, unknown_parents, unknown_transcripts,
       unmapped_depositors, bad_visibility].compact
    end

    private

    def unknown_models
      allowed = MAPPING['models'].values
      ids = @rows.reject { |row| allowed.include?(row['model']) }.map { |row| "#{row['source_identifier']} (#{row['model']})" }
      line('UNKNOWN MODEL', ids)
    end

    def missing_required
      missing = @rows.flat_map do |row|
        required(row).select { |column| row[column].to_s.strip.empty? }.map { |column| "#{row['source_identifier']} #{column}" }
      end
      missing += @rows.reject { |row| row['model'] == Transform::COLLECTION || Migration.numbered(row, 'parents').any? }
                      .map { |row| "#{row['source_identifier']} parents_1" }
      line('MISSING REQUIRED', missing)
    end

    def required(row)
      base = %w[source_identifier model title_1 visibility]
      return base + ['file'] if row['model'] == Transform::FILE_SET

      @transform.work?(row) ? base + ['depositor'] : base
    end

    def unmatched_files
      file_sets = file_set_rows.map { |row| row['source_identifier'] }
      no_manifest = file_sets.reject { |id| @manifest.key?(id) }.map { |id| "#{id} not in manifest.csv" }
      no_row = @manifest.values.select { |entry| entry['model'] == Transform::FILE_SET }
                        .map { |entry| entry['source_identifier'] }
                        .reject { |id| file_sets.include?(id) || @excluded_ids.include?(id) }
                        .map { |id| "#{id} not in metadata.csv" }
      line('UNMATCHED FILES', no_manifest + no_row)
    end

    def no_sha1
      ids = file_set_rows.select { |row| row['sha1'].to_s.empty? && !@manifest.dig(row['source_identifier'], 'bytes').to_s.empty? }
      line('NO SHA1', ids.map { |row| row['source_identifier'] })
    end

    def unknown_parents
      ids = @rows.flat_map do |row|
        Migration.numbered(row, 'parents').reject { |parent| @known.include?(parent) }.map { |parent| "#{row['source_identifier']} -> #{parent}" }
      end
      line('UNKNOWN PARENT (not in this batch or an earlier prepared sheet)', ids)
    end

    def unknown_transcripts
      ids = @rows.reject { |row| row['tufts_transcript_of'].to_s.empty? || @known.include?(row['tufts_transcript_of']) }
                 .map { |row| "#{row['source_identifier']} -> #{row['tufts_transcript_of']}" }
      line('UNKNOWN TRANSCRIPT TARGET', ids)
    end

    def unmapped_depositors
      uids = @rows.select { |row| @transform.work?(row) }.map { |row| row['depositor'].to_s.strip }
                  .reject { |value| value.empty? || value.include?('@') }.uniq
      line('UNMAPPED DEPOSITOR (add the uid to the depositors file)', uids)
    end

    def bad_visibility
      bad = @rows.flat_map do |row|
        MAPPING['visibility_columns'].filter_map do |column|
          value = row[column].to_s.strip
          "#{row['source_identifier']} #{column}=#{value}" unless value.empty? || VISIBILITIES.include?(value)
        end
      end
      line('UNKNOWN VISIBILITY', bad)
    end

    def file_set_rows
      @rows.select { |row| row['model'] == Transform::FILE_SET }
    end

    def line(label, items)
      return if items.empty?

      more = items.size > SHOWN ? ", and #{items.size - SHOWN} more" : ''
      "#{label}: #{items.size} (#{items.first(SHOWN).join(', ')}#{more})"
    end
  end
end
