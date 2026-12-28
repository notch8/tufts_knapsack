# frozen_string_literal: true

require 'rails_helper'

RSpec.describe IiifPrint::ExternalIiifDisplayImagePresenterDecorator do
  subject(:presenter) { IiifPrint::ExternalIiifDisplayImagePresenter.new(SolrDocument.new(id: 'fs-1')) }

  let(:storage_id) { 'fs-1/file-1' }
  let(:file_url) { 'https://demo.example.edu/iiif/2/fs-1%2Ffile-1' }

  before { allow(presenter.model).to receive(:storage_file_identifier).and_return(storage_id) }

  ['demo.example.edu', 'http://demo.example.edu', 'https://demo.example.edu/'].each do |base_url|
    context "when Hyrax passes #{base_url}" do
      it 'builds https URLs on the tenant host' do
        expect(presenter.iiif_endpoint(nil, base_url:).url).to eq(file_url)
        expect(presenter.display_image_url(base_url))
          .to eq("#{file_url}/full/#{Hyrax.config.iiif_image_size_default}/0/default.jpg")
      end
    end
  end

  it "falls back to the presenter's hostname" do
    presenter.hostname = 'other.example.edu'

    expect(presenter.iiif_endpoint.url).to eq('https://other.example.edu/iiif/2/fs-1%2Ffile-1')
  end

  context 'when the file set has no stored file' do
    let(:storage_id) { nil }

    before { allow(presenter).to receive(:latest_file_id).and_return(nil) }

    it 'builds no URLs' do
      expect(presenter.iiif_endpoint(nil, base_url: 'demo.example.edu')).to be_nil
      expect(presenter.display_image_url('demo.example.edu')).to be_nil
    end
  end
end
