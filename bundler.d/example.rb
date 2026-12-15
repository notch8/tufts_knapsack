# frozen_string_literal: true
# see https://github.com/kbrock/bundler-inject/tree/gem_path

# specify one or more ruby files in this directory to be injected into bundler
# you can use `gem` to add new gems, `override_gem` to change an existing gem
# or `ensure_gem` to make sure a gem is there w/o worrying about if it is an
# override or not

gem 'opentelemetry-exporter-otlp', '~> 0.37'
gem 'opentelemetry-instrumentation-aws_sdk', '~> 0.14'
gem 'opentelemetry-instrumentation-faraday', '~> 0.33'
gem 'opentelemetry-instrumentation-net_http', '~> 0.30'
gem 'opentelemetry-instrumentation-pg', '~> 0.37'
gem 'opentelemetry-instrumentation-rails', '~> 0.42'
gem 'opentelemetry-instrumentation-redis', '~> 0.29'
gem 'opentelemetry-sdk', '~> 1.14'
