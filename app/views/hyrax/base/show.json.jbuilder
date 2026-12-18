# frozen_string_literal: true

# OVERRIDE Hyrax v5.3.0 to leave admin_only and editor_only profile properties out of a work's JSON
# for users the show page would hide them from, until Tufts' Hyrax includes
# https://github.com/samvera/hyrax/pull/7819
# OVERRIDE: read from the Valkyrie work, which carries the profile version it was saved under
restricted = HykuKnapsack::RestrictedProperties.hidden_from(current_ability, @curation_concern)

@curation_concern = ::Wings::ActiveFedoraConverter.convert(resource: @curation_concern) if
  @curation_concern.is_a?(Hyrax::Resource) && Object.const_defined?("Wings")

json.extract! @curation_concern, *@curation_concern.class.fields.reject { |f| [:has_model, *restricted].include? f }
json.id @curation_concern.id.to_s
json.version @curation_concern.try(:etag)
