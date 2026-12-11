# frozen_string_literal: true

module HykuKnapsack
  # Wraps a span exporter to drop query strings and mask credentials, and email addresses, which Tufts' contract treats as PII.
  class OtelScrubbingExporter < SimpleDelegator
    URL_CREDENTIALS = %r{(?<=://)[^/\s@]+@}
    AUTHORIZATION = %r{\b(Basic|Bearer) [\w+/=.~-]+}
    EMAIL = /[\w.%+-]+@[\w-]+(?:\.[\w-]+)+/
    URL_KEYS = %w[http.target http.url url.full].freeze

    def export(span_data, timeout: nil)
      __getobj__.export(span_data.map { |span| scrub_span(span) }, timeout:)
    end

    private

    def scrub_span(span)
      span.dup.tap do |scrubbed|
        scrubbed.attributes = scrub(span.attributes)
        scrubbed.events = span.events&.map { |event| event.dup.tap { |e| e.attributes = scrub(event.attributes) } }
      end
    end

    def scrub(attributes)
      attributes&.each_with_object({}) do |(key, value), scrubbed|
        next if key == 'url.query'

        value = value.split('?', 2).first if URL_KEYS.include?(key)
        scrubbed[key] = value.is_a?(String) ? scrub_string(value) : value
      end
    end

    def scrub_string(value)
      value.gsub(URL_CREDENTIALS, '[credentials]@').gsub(AUTHORIZATION, '\\1 [credentials]').gsub(EMAIL, '[email]')
    end
  end
end
