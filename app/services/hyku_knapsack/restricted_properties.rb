# frozen_string_literal: true

module HykuKnapsack
  # The profile properties of a work that a user may not see, by the rule
  # Hyrax::AttributesHelper#field_visible? applies on the show page, except
  # that an admin is anyone the ability treats as one, as samvera/hyrax#7819
  # has the show page do too.
  module RestrictedProperties
    module_function

    # A work keeps the fields of the profile version it was saved under, so a
    # property is hidden if that version or the current one restricts it.
    def hidden_from(ability, work)
      versions = [work.try(:schema_version), Hyrax::FlexibleSchema.current_schema_id].compact.uniq
      Hyrax::FlexibleSchema.where(id: versions).flat_map { |schema| hidden_in(schema.profile, ability, work) }.uniq
    end

    FLAGS = %w[admin_only editor_only].freeze

    # Hyrax's show page reads a flag from indexing or the property's top level.
    def flags_of(property)
      FLAGS & (Array(property['indexing']) + FLAGS.select { |flag| property[flag] })
    end

    def restricted?(property)
      flags_of(property).any?
    end

    def hidden_in(profile, ability, work)
      profile.to_h.fetch('properties', {}).filter_map do |key, property|
        next unless property.is_a?(Hash)

        flags = flags_of(property)
        hidden = (flags.include?('admin_only') && !ability.admin?) ||
                 (flags.include?('editor_only') && !ability.can?(:edit, work))
        property.fetch('name', key).to_sym if hidden
      end
    end
  end
end
