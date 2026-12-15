# frozen_string_literal: true

require 'rails_helper'

# rubocop:disable RSpec/DescribeClass
RSpec.describe 'config/initializers/deprecation.rb' do
  let(:initializer) { HykuKnapsack::Engine.root.join('config', 'initializers', 'deprecation.rb') }
  let(:active_support) { ActiveSupport::OrderedOptions.new }

  before do
    allow(Rails.application.config).to receive(:active_support).and_return(active_support)
    allow(Deprecation).to receive(:default_deprecation_behavior=)
  end

  it 'silences the deprecation gem when Rails deprecations are off' do
    active_support.report_deprecations = false
    load initializer
    expect(Deprecation).to have_received(:default_deprecation_behavior=).with(:silence)
  end

  it 'leaves the deprecation gem alone otherwise' do
    load initializer
    expect(Deprecation).not_to have_received(:default_deprecation_behavior=)
  end
end
# rubocop:enable RSpec/DescribeClass
