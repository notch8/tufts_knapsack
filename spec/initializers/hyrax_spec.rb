# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'config/initializers/hyrax.rb' do
  it 'leaves the host application work type first in the curation concerns' do
    expect(Hyrax.config.registered_curation_concern_types.first).to eq 'GenericWork'
  end

  it 'registers only the work types config/work_types.yml lists' do
    expect(Hyrax.config.registered_curation_concern_types).to eq(HykuKnapsack.work_types.map { |type| type.to_s.camelize })
  end
end
