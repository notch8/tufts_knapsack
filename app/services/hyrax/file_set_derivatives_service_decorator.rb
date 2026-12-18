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

      File.open(path, 'rb') { |file| Hydra::Derivatives.config.output_file_service.call(file, output) }
      true
    end
  end
end

Hyrax::FileSetDerivativesService.prepend(Hyrax::FileSetDerivativesServiceDecorator)
