# frozen_string_literal: true

# Use this to override any Hyrax configuration from the Knapsack

# Set a knapsack's own admin set and collection models here, outside after_initialize.
# Hyrax's controllers read them when they load, and some load before after_initialize
# runs: collection controllers in every environment, the admin sets controller under
# eager loading (as in production).
# Hyrax.config do |config|
#   config.admin_set_model = 'Department'
#   config.collection_model = 'Exhibit'
# end

# Needs to stay in #after_initialize
# @see https://github.com/notch8/palni_palci_knapsack/commit/e17e7e56
Rails.application.config.after_initialize do
  Hyrax.config do |config|
    config.flexible = ActiveModel::Type::Boolean.new.cast(ENV.fetch('HYRAX_FLEXIBLE', 'false'))
    config.derivative_options[:video].reject! { |output| output[:label] == 'webm' }
    config.derivative_options[:audio].reject! { |output| output[:label] == 'ogg' }

    # Prepend to ensure knapsack profile is checked before the host app's profiles.
    config.schema_loader_config_search_paths.unshift(HykuKnapsack::Engine.root) \
      if config.respond_to?(:schema_loader_config_search_paths)

    # OVERRIDE Hyku to register only the work types in config/work_types.yml
    config.instance_variable_get(:@registered_concerns).clear
    HykuKnapsack.work_types.each { |type| config.register_curation_concern type }
  end

  HykuKnapsack::ReseedValidChildConcerns.call
end
