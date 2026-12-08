# frozen_string_literal: true

module Migration
  # Checks a prepared sheet against the tenant's M3 metadata profile: a value Hyku has no field for,
  # a missing required field, a second value in a single-value field, or a value outside a controlled
  # list would otherwise import quietly, since the migration factory skips validation.
  class ProfileCheck
    def self.load(profile_path, authorities_dir)
      profile = YAML.safe_load_file(profile_path, aliases: true)
      authorities = Dir[File.join(authorities_dir, '*.yml')].to_h do |path|
        [File.basename(path, '.yml'), YAML.safe_load_file(path)['terms'].map { |term| term['id'] }]
      end
      new(profile['properties'], authorities)
    end

    def initialize(properties, authorities, mapping: MAPPING)
      @properties = properties
      @authorities = authorities
      @classes = mapping.fetch('profile_classes', {})
      @import_columns = mapping.fetch('import_columns', [])
    end

    def stops(rows)
      [unknown_fields(rows), missing_required(rows), too_many_values(rows), not_in_vocabulary(rows)].compact
    end

    private

    def unknown_fields(rows)
      found = rows.flat_map do |row|
        fields(row).keys.reject { |field| @import_columns.include?(field) || on_class?(field, row) }
                   .map { |field| "#{field} on #{profile_class(row)}" }
      end
      Migration.listed('NOT IN PROFILE (would be dropped)', found.tally.map { |item, count| "#{item} x#{count}" })
    end

    def missing_required(rows)
      found = rows.flat_map do |row|
        required_on(row).reject { |field| fields(row).key?(field) }.map { |field| "#{row['source_identifier']} #{field}" }
      end
      Migration.listed('MISSING REQUIRED BY PROFILE', found)
    end

    def too_many_values(rows)
      found = rows.flat_map do |row|
        fields(row).select { |field, values| values.size > 1 && @properties.dig(field, 'cardinality', 'maximum') == 1 }
                   .map { |field, values| "#{row['source_identifier']} #{field} (#{values.size})" }
      end
      Migration.listed('ONE VALUE ALLOWED', found)
    end

    def not_in_vocabulary(rows)
      found = rows.flat_map do |row|
        fields(row).flat_map do |field, values|
          allowed = vocabulary(field)
          allowed ? (values - allowed).map { |value| "#{row['source_identifier']} #{field}=#{value}" } : []
        end
      end
      Migration.listed('NOT IN VOCABULARY', found)
    end

    # A row's non-empty values by field, with `title_1`, `title_2` read as one `title` field.
    def fields(row)
      row.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(column, value), by_field|
        by_field[column.sub(/_\d+\z/, '')] << value.strip unless value.to_s.strip.empty?
      end
    end

    def profile_class(row)
      @classes.fetch(row['model'], row['model'])
    end

    def on_class?(field, row)
      Array(@properties.dig(field, 'available_on', 'class')).include?(profile_class(row))
    end

    def required_on(row)
      @properties.select { |field, _| on_class?(field, row) && @properties.dig(field, 'cardinality', 'minimum').to_i.positive? }.keys
    end

    def vocabulary(field)
      source = Array(@properties.dig(field, 'controlled_values', 'sources')).find { |name| @authorities.key?(name) }
      @authorities[source] if source
    end
  end
end
