# frozen_string_literal: true

# OVERRIDE Hyrax 5.3.0: register a derivative already on disk but not yet on the file set, such as one
# filled from MIRA, instead of generating it
module Hyrax
  module FileSetDerivativesServiceDecorator
    private

    def derivative_outputs(type)
      registered = Hyrax.custom_queries.find_files(file_set: Hyrax.query_service.find_by(id: uri)).map(&:original_filename)
      super.reject { |output| register_filled(output, registered) }
    end

    def register_filled(output, registered)
      path = URI(output[:url]).path
      return false if !File.size?(path) || registered.include?(File.basename(path))

      File.open(path, 'rb') do |file|
        Hyrax::ValkyrieUpload.new(storage_adapter: filled_storage)
                             .upload(io: file, filename: File.basename(path), mime_type: output[:mime_type],
                                     file_set: Hyrax::ValkyriePersistDerivatives.fileset_for_directives(output),
                                     use: Hyrax::ValkyriePersistDerivatives.file_metadata(output))
      end
      true
    end

    def filled_storage
      Valkyrie::Storage::Disk.new(base_path: Hyrax.config.derivatives_path, path_generator: Hyrax::DerivativeBucketedStorage,
                                  file_mover: ->(_from, _to) {})
    end
  end
end

Hyrax::FileSetDerivativesService.prepend(Hyrax::FileSetDerivativesServiceDecorator)
