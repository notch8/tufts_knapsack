# frozen_string_literal: true

# Deployed environments set RAILS_LOG_FORMAT=json; developers keep Rails' plain-text logs.
if ENV['RAILS_LOG_FORMAT'] == 'json'
  require HykuKnapsack::Engine.root.join('lib', 'hyku_knapsack', 'json_log_formatter').to_s

  Rails.logger.formatter = HykuKnapsack::JsonLogFormatter.new
  Rails.application.config.lograge.tap do |lograge|
    lograge.enabled = true
    lograge.formatter = Lograge::Formatters::Raw.new
    # Query strings can carry search terms.
    lograge.custom_options = ->(event) { { path: event.payload[:path].to_s.split('?', 2).first } }
  end
  # Job arguments are whole works, with titles and other metadata.
  ActiveSupport.on_load(:active_job) { self.log_arguments = false }
end
