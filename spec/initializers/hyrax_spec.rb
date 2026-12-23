# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'config/initializers/hyrax.rb' do
  it 'leaves the host application work type first in the curation concerns' do
    expect(Hyrax.config.registered_curation_concern_types.first).to eq 'GenericWork'
  end

  it 'registers only the work types config/work_types.yml lists' do
    expect(Hyrax.config.registered_curation_concern_types).to eq(HykuKnapsack.work_types.map { |type| type.to_s.camelize })
  end

  it 'makes mp4 video derivatives but not webm, which only Hyku still adds' do
    expect(Hyrax.config.derivative_options[:video].map { |output| output[:label] }).to eq [:thumbnail, 'mp4']
  end

  it 'makes mp3 audio derivatives but not ogg' do
    expect(Hyrax.config.derivative_options[:audio].map { |output| output[:label] }).to eq ['mp3']
  end
end
