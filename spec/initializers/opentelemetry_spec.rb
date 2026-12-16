# frozen_string_literal: true

require 'rails_helper'
require 'opentelemetry/sdk'

# rubocop:disable RSpec/DescribeClass
RSpec.describe 'config/initializers/opentelemetry.rb' do
  let(:initializer) { HykuKnapsack::Engine.root.join('config', 'initializers', 'opentelemetry.rb') }
  let(:configurator) { instance_spy(OpenTelemetry::SDK::Configurator) }

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(OpenTelemetry::SDK).to receive(:configure).and_yield(configurator)
  end

  it 'stays off without an OTLP endpoint' do
    allow(ENV).to receive(:[]).with('OTEL_EXPORTER_OTLP_ENDPOINT').and_return(nil)
    load initializer
    expect(OpenTelemetry::SDK).not_to have_received(:configure)
  end

  context 'with an OTLP endpoint' do
    let(:processors) { [] }

    before do
      allow(ENV).to receive(:[]).with('OTEL_EXPORTER_OTLP_ENDPOINT').and_return('http://collector:4318')
      allow(configurator).to receive(:add_span_processor) { |processor| processors << processor }
      load initializer
    end

    after { processors.each(&:shutdown) }

    it 'names the service tufts-knapsack by default' do
      expect(configurator).to have_received(:service_name=).with('tufts-knapsack')
    end

    it 'names the service from OTEL_SERVICE_NAME' do
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with('OTEL_SERVICE_NAME', 'tufts-knapsack').and_return('hyrax-worker')
      load initializer
      expect(configurator).to have_received(:service_name=).with('hyrax-worker')
    end

    it 'batches spans through the scrubbing OTLP exporter' do
      exporter = processors.first.instance_variable_get(:@exporter)
      expect(exporter).to be_a HykuKnapsack::OtelScrubbingExporter
      expect(exporter.__getobj__).to be_a OpenTelemetry::Exporter::OTLP::Exporter
    end

    it 'keeps mail, SQL values and Redis commands out of spans' do
      expect(configurator).to have_received(:use_all).with(
        'OpenTelemetry::Instrumentation::ActionMailer' => { enabled: false },
        'OpenTelemetry::Instrumentation::PG' => { db_statement: :obfuscate, propagator: 'tracecontext' },
        'OpenTelemetry::Instrumentation::Redis' => { db_statement: :omit }
      )
    end
  end
end
# rubocop:enable RSpec/DescribeClass
