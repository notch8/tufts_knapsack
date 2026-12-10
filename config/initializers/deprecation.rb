# frozen_string_literal: true

# Hyrax and Blacklight 7 warn through the deprecation gem, which writes to $stderr whatever report_deprecations or the log level says.
Deprecation.default_deprecation_behavior = :silence if Rails.application.config.active_support.report_deprecations == false
