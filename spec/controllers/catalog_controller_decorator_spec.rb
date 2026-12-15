# frozen_string_literal: true

require 'rails_helper'

RSpec.describe CatalogController do
  let(:profile) { YAML.safe_load_file(Hyrax::Schema.m3_schema_loader.config_paths.first.to_s) }
  let(:properties) { profile['properties'] }
  let(:config) { described_class.load_flexible_schema }
  let(:restricted) { properties.select { |_key, property| Array(property['indexing']).intersect?(%w[admin_only editor_only]) } }
  let(:hidden) { properties.select { |_key, property| property.dig('view', 'search_results') == false }.except(*restricted.keys) }
  let(:text_fields_of) do
    lambda do |selected|
      selected.filter_map do |key, property|
        field = "#{property.fetch('name', key)}_tesim"
        field if Array(property['indexing']).include?(field)
      end
    end
  end

  before { Hyrax::FlexibleSchema.new(profile:).save(validate: false) }

  describe 'the search result fields' do
    let(:declared) { properties.values.flat_map { |property| Array(property['indexing']) } }

    it 'include nothing the profile does not declare, besides the full-text snippets' do
      expect(config.index_fields.keys - ['all_text_tsimv']).to all(be_in(declared))
    end

    it 'include nothing the profile hides from search results' do
      expect(config.index_fields.keys & text_fields_of.call(hidden)).to be_empty
    end

    context 'when the profile gains text-indexed properties with and without view options' do
      let(:profile) do
        super().tap do |grown|
          grown['properties']['shelf_mark'] = { 'available_on' => { 'class' => ['GenericWorkResource'] }, 'indexing' => ['shelf_mark_tesim'] }
          grown['properties']['call_number'] = grown['properties']['shelf_mark'].merge('indexing' => ['call_number_tesim'], 'view' => { 'html_dl' => true })
        end
      end

      it 'leaves the one without view options out, as the show page does' do
        expect(config.index_fields.keys).not_to include('shelf_mark_tesim')
      end

      it 'includes the one with view options' do
        expect(config.index_fields.keys).to include('call_number_tesim')
      end
    end
  end

  describe 'keyword search' do
    let(:qf) { config.search_fields['all_fields'].solr_parameters[:qf].split }

    it 'searches the properties the profile hides from search results' do
      expect(qf).to include(*text_fields_of.call(hidden))
    end

    it 'leaves out staff-only properties' do
      expect(qf & text_fields_of.call(restricted)).to be_empty
    end

    it 'searches nothing twice' do
      expect(qf).to eq qf.uniq
    end

    context 'when the profile gains hidden properties with controlled vocabularies' do
      let(:profile) do
        super().tap do |grown|
          hidden_property = lambda do |name, source|
            { 'available_on' => { 'class' => ['GenericWorkResource'] }, 'controlled_values' => { 'sources' => ['null', source] },
              'indexing' => ["#{name}_tesim"], 'view' => { 'search_results' => false } }
          end
          grown['properties']['usage_license'] = hidden_property.call('usage_license', 'licenses')
          grown['properties']['shelf_mark'] = hidden_property.call('shelf_mark', 'shelf_marks')
        end
      end

      it 'searches them without a change to the decorator' do
        expect(qf).to include('usage_license_tesim', 'shelf_mark_tesim')
      end

      it 'searches the labels of the one whose vocabulary resolves' do
        expect(qf).to include('usage_license_label_tesim')
      end

      it 'leaves out labels nothing writes, for a vocabulary that does not resolve' do
        expect(qf).not_to include('shelf_mark_label_tesim')
      end

      context 'when one is indexed only as stored_searchable' do
        let(:profile) do
          super().tap do |grown|
            grown['properties']['usage_license']['indexing'] = ['stored_searchable']
          end
        end

        it 'leaves out its labels, which Hyrax writes only for a literal _tesim field' do
          expect(qf).not_to include('usage_license_label_tesim')
        end
      end

      context 'when the vocabulary label service raises' do
        before do
          allow(Hyrax.config.controlled_vocabulary_label_service).to receive(:resolvable?).and_raise(StandardError, 'vocabulary down')
        end

        it 'still searches the properties, without their labels' do
          expect(qf).to include('usage_license_tesim')
          expect(qf).not_to include('usage_license_label_tesim')
        end
      end
    end
  end

  context 'when the profile flags a property admin_only at its top level rather than in indexing' do
    let(:profile) do
      super().tap do |grown|
        grown['properties']['retention_note'] = { 'available_on' => { 'class' => ['GenericWorkResource'] }, 'admin_only' => true,
                                                  'indexing' => %w[retention_note_tesim retention_note_sim facetable],
                                                  'view' => { 'html_dl' => true } }
      end
    end

    it 'gives it no search results column' do
      expect(config.index_fields.keys).not_to include('retention_note_tesim')
    end

    it 'gives it no facet' do
      expect(config.facet_fields.keys).not_to include('retention_note_sim')
    end

    it 'leaves it out of keyword search' do
      expect(config.search_fields['all_fields'].solr_parameters[:qf].split).not_to include('retention_note_tesim')
    end
  end

  describe 'reloading the decorator, as to_prepare does on every dev reload' do
    it 'does not raise' do
      expect { load HykuKnapsack::Engine.root.join('app', 'controllers', 'catalog_controller_decorator.rb').to_s }.not_to raise_error
    end
  end
end
