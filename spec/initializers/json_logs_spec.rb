# frozen_string_literal: true

require 'rails_helper'

# rubocop:disable RSpec/DescribeClass
RSpec.describe 'config/initializers/json_logs.rb' do
  let(:initializer) { HykuKnapsack::Engine.root.join('config', 'initializers', 'json_logs.rb') }
  let(:logger) { Logger.new(StringIO.new) }
  let(:lograge) { ActiveSupport::OrderedOptions.new }

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(Rails).to receive(:logger).and_return(logger)
    allow(Rails.application.config).to receive(:lograge).and_return(lograge)
  end

  it 'leaves plain-text logs alone without RAILS_LOG_FORMAT=json' do
    allow(ENV).to receive(:[]).with('RAILS_LOG_FORMAT').and_return(nil)
    expect { load initializer }.not_to(change { logger.formatter })
    expect(lograge.enabled).to be_nil
  end

  context 'with RAILS_LOG_FORMAT=json' do
    before do
      allow(ENV).to receive(:[]).with('RAILS_LOG_FORMAT').and_return('json')
      load initializer
    end

    it 'formats logs as JSON' do
      expect(logger.formatter).to be_a HykuKnapsack::JsonLogFormatter
    end

    it 'logs one hash per request through lograge' do
      expect(lograge.enabled).to be true
      expect(lograge.formatter).to be_a Lograge::Formatters::Raw
    end

    it 'drops query strings from request paths' do
      event = instance_double(ActiveSupport::Notifications::Event, payload: { path: '/catalog?q=thesis' })
      expect(lograge.custom_options.call(event)).to eq(path: '/catalog')
    end
  end
end
# rubocop:enable RSpec/DescribeClass
