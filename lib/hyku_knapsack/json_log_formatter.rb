# frozen_string_literal: true

module HykuKnapsack
  # One JSON object per log line, with the active trace so SigNoz can link the line to it.
  class JsonLogFormatter < ::Logger::Formatter
    include ActiveSupport::TaggedLogging::Formatter

    def call(severity, time, progname, msg)
      entry = { time: time.utc.iso8601(6), level: severity.downcase }
      entry[:progname] = progname if progname
      entry[:tags] = current_tags if current_tags.any?
      entry.merge!(msg.is_a?(Hash) ? msg : { message: msg2str(msg) })
      "#{entry.merge!(trace).to_json}\n"
    end

    private

    def trace
      return {} unless defined?(OpenTelemetry::Trace)

      context = OpenTelemetry::Trace.current_span.context
      context.valid? ? { trace_id: context.hex_trace_id, span_id: context.hex_span_id } : {}
    end
  end
end
