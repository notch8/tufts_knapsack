# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Hydra::Derivatives::Processors::ImageDecorator do
  let(:jp2) { HykuKnapsack::Engine.root.join('spec', 'fixtures', 'images', 'page.jp2').to_s }
  let(:pdf) { HykuKnapsack::Engine.root.join('spec', 'fixtures', 'pdfs', 'portrait.pdf').to_s }
  let(:directives) { { label: :thumbnail, format: 'jpg', size: '20x15>', layer: 0 } }
  let(:written) { [] }
  let(:output) { ->(io, _directives) { written << Vips::Image.new_from_buffer(io.read, '') } }
  let(:make_thumbnail) { ->(path) { Hydra::Derivatives::Processors::Image.new(path, directives, output_file_service: output).process } }

  # libvips 8.14 can't reopen a cached JP2 whose tiles are larger than the image, like page.jp2.
  around do |example|
    cache_max = Vips.cache_max
    Vips.cache_set_max(0)
    example.run
  ensure
    Vips.cache_set_max(cache_max)
  end

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('IMAGE_PROCESSOR').and_return('libvips')
    allow(Vips::Image).to receive(:thumbnail).and_call_original
    allow(Vips::Image).to receive(:new_from_file).and_call_original
  end

  it 'shrinks a JP2 thumbnail on load instead of decoding it in full' do
    make_thumbnail.call(jp2)

    expect(Vips::Image).to have_received(:thumbnail).with(jp2, 20, height: 15)
    expect([written.first.width, written.first.height]).to eq [20, 15]
  end

  it "loads a PDF thumbnail from the layer's page" do
    make_thumbnail.call(pdf)

    expect(Vips::Image).to have_received(:thumbnail).with("#{pdf}[page=0]", 20, height: 15)
    expect(written.first.height).to eq 15
  end

  context 'when the image already fits a shrink-only size' do
    let(:directives) { { label: :thumbnail, format: 'jpg', size: '200x150>' } }

    it 'leaves it at full size' do
      make_thumbnail.call(jp2)

      expect(Vips::Image).not_to have_received(:thumbnail)
      expect([written.first.width, written.first.height]).to eq [40, 30]
    end
  end

  context 'with a size that enlarges' do
    let(:directives) { { label: :thumbnail, format: 'jpg', size: '80x60' } }

    it 'resizes it to fit' do
      make_thumbnail.call(jp2)

      expect(Vips::Image).to have_received(:thumbnail).with(jp2, 80, height: 60)
      expect([written.first.width, written.first.height]).to eq [80, 60]
    end
  end

  context 'with a forced size' do
    let(:directives) { { label: :thumbnail, format: 'jpg', size: '30x30!' } }

    it 'ignores the aspect ratio' do
      make_thumbnail.call(jp2)

      expect([written.first.width, written.first.height]).to eq [30, 30]
    end
  end

  context 'without a size' do
    let(:directives) { { label: :access, format: 'jpg' } }

    it 'loads the image at full size' do
      make_thumbnail.call(jp2)

      expect(Vips::Image).to have_received(:new_from_file).with(jp2)
      expect(Vips::Image).not_to have_received(:thumbnail)
    end
  end
end
