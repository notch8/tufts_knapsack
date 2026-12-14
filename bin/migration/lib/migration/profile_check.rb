# frozen_string_literal: true

module Migration
  # Checks a prepared sheet against the tenant's M3 metadata profile: a value Hyku has no field for,
  # a missing required field, a second value in a single-value field, or a value outside a controlled
  # list would otherwise import quietly, since the migration factory skips validation.
  class ProfileCheck
    extend ProfileLoading

    # Sources Hyku looks up outside the app: their terms can't be listed, so they go unchecked.
    REMOTE_SOURCES = %w[discogs fast geonames mesh].freeze
    # Bulkrax's qa_controlled_properties: it adds a missing trailing slash and tries the other scheme, never strips one.
    URI_LENIENT_FIELDS = %w[rights_statement license].freeze

    def initialize(properties, authorities, mapping: MAPPING, aliases: {})
      @properties = properties
      @aliases = aliases.select { |_column, field| properties.key?(field) }
      @authorities = authorities
      @classes = mapping.fetch('profile_classes', {})
      @import_columns = mapping.fetch('import_columns', [])
    end

    def stops(rows)
      [unknown_fields(rows), missing_required(rows), too_many_values(rows), not_in_vocabulary(rows), unloaded_vocabularies(rows)].compact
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
          next [] unless allowed

          values.reject { |value| allowed?(field, value, allowed) }.map { |value| "#{row['source_identifier']} #{field}=#{value}" }
        end
      end
      Migration.listed('NOT IN VOCABULARY', found)
    end

    # A controlled field with values whose list wasn't found would otherwise pass unchecked.
    def unloaded_vocabularies(rows)
      found = rows.flat_map { |row| fields(row).keys }.uniq.filter_map do |field|
        name = source(field)
        "#{field} (#{name})" if name && !remote?(name) && !@authorities.key?(name)
      end
      Migration.listed('VOCABULARY NOT LOADED (export it from Dashboard > Controlled vocabularies into --vocabularies)', found)
    end

    def allowed?(field, value, allowed)
      return allowed.include?(value) unless URI_LENIENT_FIELDS.include?(field)

      allowed.include?(bulkrax_candidate(value)) || allowed.include?(scheme_swapped(bulkrax_candidate(value)))
    end

    # Mirrors Bulkrax's ImportBehavior#validate_value.
    def bulkrax_candidate(value)
      return value unless value.match?(URI::DEFAULT_PARSER.make_regexp)

      value.end_with?('/') ? value : "#{value}/"
    end

    def scheme_swapped(value)
      value.include?('https') ? value.sub('https', 'http') : value.sub('http', 'https')
    end

    # A row's non-empty values by field, with `title_1`, `title_2` read as one `title` field and aliased
    # columns read as the field Bulkrax fills.
    def fields(row)
      row.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(column, value), by_field|
        field = column.sub(/_\d+\z/, '')
        by_field[@aliases.fetch(field, field)] << value.strip unless value.to_s.strip.empty?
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
      @authorities[source(field)]
    end

    # Hyku uses a field's first known source. Offline, a list that wasn't exported looks the same as one
    # that doesn't exist, so take the first named one and stop if it's missing rather than check the wrong list.
    def source(field)
      Array(@properties.dig(field, 'controlled_values', 'sources')).map { |name| name.to_s.strip }
                                                                   .find { |name| !name.empty? && name != 'null' }
    end

    def remote?(name)
      name.include?('/') || REMOTE_SOURCES.include?(name)
    end
  end
end
