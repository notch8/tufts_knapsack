# frozen_string_literal: true

# The SDK reads the endpoint and other OTEL_* variables (e.g. OTEL_RESOURCE_ATTRIBUTES) itself.
if ENV['OTEL_EXPORTER_OTLP_ENDPOINT'].present?
  require 'opentelemetry/sdk'
  require 'opentelemetry/exporter/otlp'
  require HykuKnapsack::Engine.root.join('lib', 'hyku_knapsack', 'otel_scrubbing_exporter').to_s

  OpenTelemetry::SDK.configure do |c|
    c.service_name = ENV.fetch('OTEL_SERVICE_NAME', 'tufts-knapsack')
    c.add_span_processor(
      OpenTelemetry::SDK::Trace::Export::BatchSpanProcessor.new(
        HykuKnapsack::OtelScrubbingExporter.new(OpenTelemetry::Exporter::OTLP::Exporter.new)
      )
    )
    c.use_all(
      # Mail subjects can carry names.
      'OpenTelemetry::Instrumentation::ActionMailer' => { enabled: false },
      # traceparent SQL comments link Postgres log lines to their spans.
      'OpenTelemetry::Instrumentation::PG' => { db_statement: :obfuscate, propagator: 'tracecontext' },
      'OpenTelemetry::Instrumentation::Redis' => { db_statement: :omit }
    )
  end
end
