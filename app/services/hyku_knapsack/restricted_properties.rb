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

    def hidden_in(profile, ability, work)
      profile.to_h.fetch('properties', {}).filter_map do |key, property|
        next unless property.is_a?(Hash)

        flags = Array(property['indexing']) + %w[admin_only editor_only].select { |flag| property[flag] }
        hidden = (flags.include?('admin_only') && !ability.admin?) ||
                 (flags.include?('editor_only') && !ability.can?(:edit, work))
        property.fetch('name', key).to_sym if hidden
      end
    end
  end
end
