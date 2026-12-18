# frozen_string_literal: true

# OVERRIDE Hyku
#   - leave the search result fields to the M3 profile
#   - serve a Solr document's JSON at /catalog/:id to admins only
#   - keep a property flagged admin_only or editor_only at its top level out of the catalog, as
#     Hyrax does for one flagged in indexing, until Hyrax's catalog reads both as the show page does
#   - until Hyrax includes https://github.com/samvera/hyrax/pull/7816 and Tufts turns on its
#     separate_profile_views feature:
#     - keep the properties the profile hides from search results in keyword search
#     - leave a property with no view options out of search results, as the show page does
module CatalogControllerDecorator
  INDEXING_DIRECTIVES = %w[stored_searchable facetable admin_only editor_only].freeze

  module ClassMethods
    # OVERRIDE Hyrax: a property the profile hides from search results also leaves keyword search,
    # and a property with no view options still gets a search results column.
    # Remove this module, with the methods below it uses, once Hyrax includes samvera/hyrax#7816
    # and its separate_profile_views feature is on.
    def load_flexible_schema
      super.tap do |config|
        profile = Hyrax::FlexibleSchema.current_version
        CatalogControllerDecorator.search_profile_properties_by_keyword(config, profile)
        CatalogControllerDecorator.leave_viewless_properties_out_of_results(config, profile)
        CatalogControllerDecorator.leave_restricted_properties_out(config, profile)
      end
    end
  end

  class << self
    # OVERRIDE: Hyrax adds index fields per profile property but never removes the ones Hyku declares
    def leave_index_fields_to_the_profile(config)
      config.index_fields.slice!('all_text_tsimv')
    end

    def search_profile_properties_by_keyword(config, profile)
      solr_parameters = config.search_fields['all_fields'].solr_parameters
      solr_parameters[:qf] = (solr_parameters[:qf].split | keyword_search_fields(profile)).join(' ')
    end

    # The fields Hyrax would search if the profile showed every property in search results.
    def keyword_search_fields(profile)
      properties_of(profile).flat_map do |key, property|
        indexing = Array(property['indexing'])
        field = text_field(key, property)
        next [] if HykuKnapsack::RestrictedProperties.restricted?(property)
        next [] unless indexing.include?('stored_searchable') || indexing.include?(field)

        labeled?(property) && indexing.include?(field) ? [field, Hyrax::ControlledVocabularyFieldValues.label_key(field)] : [field]
      end.uniq
    end

    def leave_viewless_properties_out_of_results(config, profile)
      viewed, viewless = properties_of(profile).partition { |_key, property| property['view'].is_a?(Hash) && property['view'].present? }
      shown = viewed.reject { |_key, property| property['view']['search_results'] == false }.map { |key, property| text_field(key, property) }

      (viewless.map { |key, property| text_field(key, property) } - shown).each { |field| config.index_fields.delete(field) }
    end

    # OVERRIDE Hyrax: its catalog builder reads admin_only and editor_only only from indexing
    def leave_restricted_properties_out(config, profile)
      restricted = properties_of(profile).select { |_key, property| HykuKnapsack::RestrictedProperties.restricted?(property) }
      fields = restricted.flat_map { |key, property| solr_fields_of(key, property) }.uniq

      solr_parameters = config.search_fields['all_fields'].solr_parameters
      solr_parameters[:qf] = (solr_parameters[:qf].split - fields).join(' ')
      fields.each do |field|
        config.index_fields.delete(field)
        config.facet_fields.delete(field)
      end
    end

    private

    # The fields Hyrax's catalog builder removes for a property flagged in indexing.
    def solr_fields_of(key, property)
      name = property.fetch('name', key)
      fields = ["#{name}_tesim", "#{name}_sim"] | (Array(property['indexing']) - INDEXING_DIRECTIVES)
      fields | fields.map { |field| Hyrax::ControlledVocabularyFieldValues.label_key(field) }
    end

    def properties_of(profile)
      properties = profile.is_a?(Hash) ? profile.fetch('properties', {}) : {}
      properties.select { |_key, property| property.is_a?(Hash) }
    end

    # A `name:` entry stores into another property, so its fields are that property's.
    def text_field(key, property)
      "#{property.fetch('name', key)}_tesim"
    end

    # Hyrax writes label fields only for the first real source, and only when its labels resolve.
    def labeled?(property)
      sources = property['controlled_values'].is_a?(Hash) ? Array(property['controlled_values']['sources']) : []
      source = sources.map { |candidate| candidate.to_s.strip }.find { |candidate| candidate.present? && !candidate.casecmp?('null') }
      source.present? && Hyrax.config.controlled_vocabulary_label_service.resolvable?(source)
    rescue StandardError
      false
    end
  end

  module AdminOnlyShow
    # OVERRIDE Hyku: its show action renders the whole Solr document as JSON, staff-only fields included
    def show
      return head(:not_found) unless current_ability.admin?

      super
    end
  end
end

CatalogController.singleton_class.prepend(CatalogControllerDecorator::ClassMethods)
CatalogController.prepend(CatalogControllerDecorator::AdminOnlyShow)

CatalogController.configure_blacklight do |config|
  CatalogControllerDecorator.leave_index_fields_to_the_profile(config)
end
