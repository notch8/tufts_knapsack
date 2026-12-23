# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Hyrax::FileSetDerivativesServiceDecorator do
  let(:file_set) { Hyrax.persister.save(resource: Hyrax::FileSet.new) }
  let(:file_metadata) { Hyrax::FileMetadata.new(file_set_id: file_set.id, mime_type: 'video/mp4') }
  let(:service) { Hyrax::FileSetDerivativesService.new(file_metadata) }

  before { allow(Hydra::Derivatives::VideoDerivatives).to receive(:create) }

  after { FileUtils.rm_f(Hyrax::DerivativePath.derivatives_for_reference(file_set.id.to_s)) }

  def fill(*names)
    names.each do |name|
      path = Hyrax::DerivativePath.derivative_path_for_reference(file_set.id.to_s, name)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, name)
    end
  end

  def registered_mime_types
    Hyrax.custom_queries.find_files(file_set: Hyrax.query_service.find_by(id: file_set.id)).map(&:mime_type)
  end

  it 'registers a derivative already on disk and generates only the missing ones' do
    fill('mp4')

    service.create_derivatives('/tmp/original.mp4')

    expect(Hydra::Derivatives::VideoDerivatives).to have_received(:create)
      .with('/tmp/original.mp4', outputs: [hash_including(label: :thumbnail)])
    expect(registered_mime_types).to eq ['video/mp4']
  end

  it 'registers the filled file where it is, without copying it through a tempfile' do
    allow(Tempfile).to receive(:new).and_call_original
    fill('mp4')
    path = Hyrax::DerivativePath.derivative_path_for_reference(file_set.id.to_s, 'mp4')

    service.create_derivatives('/tmp/original.mp4')

    file = Hyrax.custom_queries.find_files(file_set: Hyrax.query_service.find_by(id: file_set.id)).sole
    expect([file.file_identifier.to_s, File.read(path)]).to eq ["disk://#{path}", 'mp4']
    expect(Tempfile).not_to have_received(:new)
  end

  it 'generates a derivative whose file on disk is empty' do
    fill('mp4')
    File.write(Hyrax::DerivativePath.derivative_path_for_reference(file_set.id.to_s, 'mp4'), '')

    service.create_derivatives('/tmp/original.mp4')

    expect(Hydra::Derivatives::VideoDerivatives).to have_received(:create)
      .with('/tmp/original.mp4', outputs: [hash_including(label: :thumbnail), hash_including(label: 'mp4')])
  end

  it 'regenerates derivatives already registered, as for a new version of the file' do
    fill('thumbnail', 'mp4')
    service.create_derivatives('/tmp/original.mp4')
    expect(Hydra::Derivatives::VideoDerivatives).not_to have_received(:create)

    service.create_derivatives('/tmp/version2.mp4')

    expect(Hydra::Derivatives::VideoDerivatives).to have_received(:create)
      .with('/tmp/version2.mp4', outputs: [hash_including(label: :thumbnail), hash_including(label: 'mp4')])
  end
end
