# frozen_string_literal: true

require 'rails_helper'
require 'opentelemetry/sdk'
require HykuKnapsack::Engine.root.join('lib', 'hyku_knapsack', 'otel_scrubbing_exporter').to_s

RSpec.describe HykuKnapsack::OtelScrubbingExporter do
  let(:memory) { OpenTelemetry::SDK::Trace::Export::InMemorySpanExporter.new }
  let(:provider) do
    OpenTelemetry::SDK::Trace::TracerProvider.new.tap do |p|
      p.add_span_processor(OpenTelemetry::SDK::Trace::Export::SimpleSpanProcessor.new(described_class.new(memory)))
    end
  end

  def exported_span(attributes: nil, event_attributes: nil)
    span = provider.tracer('spec').start_span('GET', attributes:)
    span.add_event('exception', attributes: event_attributes) if event_attributes
    span.finish
    memory.finished_spans.last
  end

  it 'drops query strings' do
    attributes = exported_span(attributes: {
                                 'http.target' => '/catalog?q=x',
                                 'http.url' => 'http://solr/select?q=a',
                                 'url.full' => 'http://solr/select?q=b',
                                 'url.query' => 'q=c',
                                 'url.path' => '/catalog'
                               }).attributes
    expect(attributes).to eq(
      'http.target' => '/catalog', 'http.url' => 'http://solr/select', 'url.full' => 'http://solr/select', 'url.path' => '/catalog'
    )
  end

  it 'masks email addresses in span and event attributes' do
    span = exported_span(attributes: { 'db.statement' => "WHERE email = 'jo.doe@tufts.edu'", 'http.status_code' => 500 },
                         event_attributes: { 'exception.message' => 'Key (email)=(a+b@x.co.uk) already exists' })
    expect(span.attributes).to eq('db.statement' => "WHERE email = '[email]'", 'http.status_code' => 500)
    expect(span.events.first.attributes).to eq('exception.message' => 'Key (email)=([email]) already exists')
  end

  it 'masks credentials in URLs' do
    span = exported_span(event_attributes: { 'exception.message' => 'Connection refused: http://admin:s3cret@solr.solr.svc:8983/solr/' })
    expect(span.events.first.attributes).to eq('exception.message' => 'Connection refused: http://[credentials]@solr.solr.svc:8983/solr/')
  end

  it 'masks Authorization header values' do
    span = exported_span(event_attributes: { 'exception.stacktrace' => '{"Authorization"=>"Basic YWRtaW46czNjcmV0"}' })
    expect(span.events.first.attributes).to eq('exception.stacktrace' => '{"Authorization"=>"Basic [credentials]"}')
  end

  it 'keeps spans without attributes or events' do
    expect(exported_span.attributes).to be_blank
  end

  it 'delegates the rest of the exporter interface' do
    expect(described_class.new(memory).shutdown).to eq OpenTelemetry::SDK::Trace::Export::SUCCESS
  end
end
