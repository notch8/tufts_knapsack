# frozen_string_literal: true

# OVERRIDE Hyrax v5.3.0 to keep a property off the show page when its only view options
# are for search results, until Hyrax includes https://github.com/samvera/hyrax/pull/7816 and
# Tufts turns on its separate_profile_views feature
module Hyrax
  module M3SchemaLoaderDecorator
    NOT_FOR_THE_SHOW_PAGE = %i[display_label admin_only editor_only search_results search_results_truncate].freeze

    def view_definitions_for(schema:, version: 1, contexts: nil)
      super.reject { |_name, options| options.without(*NOT_FOR_THE_SHOW_PAGE).empty? }
    end
  end
end

Hyrax::M3SchemaLoader.prepend(Hyrax::M3SchemaLoaderDecorator)
