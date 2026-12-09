# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Hyrax::M3SchemaLoader do
  let(:profile) { YAML.safe_load_file(described_class.new.config_paths.first.to_s) }
  let(:schema) { Hyrax::FlexibleSchema.new(profile:).tap { |record| record.save(validate: false) } }
  let(:shown) { described_class.new.view_definitions_for(schema: 'GenericWorkResource', version: schema.id).keys.map(&:to_s) }

  before do
    profile['properties']['source']['view'] = { 'search_results' => false }
    profile['properties']['publisher']['view'] = { 'html_dl' => true, 'search_results' => false }
  end

  it 'leaves a property off the show page when its only view option is hiding it from search results' do
    expect(shown).not_to include('source')
  end

  it 'still shows a property hidden from search results that has show page options' do
    expect(shown).to include('publisher')
  end
end
