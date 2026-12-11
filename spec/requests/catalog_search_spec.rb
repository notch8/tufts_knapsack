# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'searching the catalog', type: :request, singletenant: true, clean: true do
  let(:profile) { YAML.safe_load_file(Hyrax::Schema.m3_schema_loader.config_paths.first.to_s) }
  let(:work) do
    FactoryBot.valkyrie_create(:generic_work_resource, title: ['Harbor survey'], internal_note: ['zanzibarquill'], visibility_setting: 'open')
  end

  before do
    Hyrax::FlexibleSchema.new(profile:).save(validate: false)
    Hyrax.index_adapter.save(resource: work)
  end

  it 'finds a public work by its title' do
    get '/catalog.json', params: { q: 'Harbor', search_field: 'all_fields' }

    expect(JSON.parse(response.body)['data']).not_to be_empty
  end

  it 'does not find a public work by its staff note in a keyword search' do
    get '/catalog.json', params: { q: 'zanzibarquill', search_field: 'all_fields' }

    expect(JSON.parse(response.body)['data']).to be_empty
  end

  it 'does not find a public work by its staff note when the query names the field' do
    get '/catalog.json', params: { q: 'internal_note_tesim:zanzibarquill', search_field: 'all_fields' }

    expect(JSON.parse(response.body)['data']).to be_empty
  end

  it 'does not find a public work by its staff note when a title search names the field' do
    get '/catalog.json', params: { q: 'internal_note_tesim:zanzibarquill', search_field: 'title' }

    expect(JSON.parse(response.body)['data']).to be_empty
  end

  it 'does not find a public work by its staff note when a search with no search field names the field' do
    get '/catalog.json', params: { q: 'internal_note_tesim:zanzibarquill' }

    expect(JSON.parse(response.body)['data']).to be_empty
  end
end
