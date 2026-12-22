# frozen_string_literal: true

# OVERRIDE Hydra::Derivatives 4.1.0 Processors::Image#create_resized_image_with_libvips: shrinks libvips thumbnails on load instead of decoding the whole image first.
#   Remove once samvera/hydra-derivatives#272 is released.
module Hydra
  module Derivatives
    module Processors
      module ImageDecorator
        protected

        def create_resized_image_with_libvips
          return create_image unless size

          width, height, option = size.match(/(\d+)x(\d+)(.)?/).captures.then { |w, h, o| [w.to_i, h.to_i, o] }
          page = vips_pdf_page
          source = page ? "#{source_path}[page=#{page}]" : source_path
          return create_image unless vips_resizes?(Vips::Image.new_from_file(source), width, height, option)

          options = option == '!' ? { height:, size: :force } : { height: }
          write_image_with_vips(Vips::Image.thumbnail(source, width, **options), directives)
        end

        private

        # ImageMagick's > and < geometry flags. libvips 8.16 and earlier mis-size JP2s with size: :down or :up, so they're checked here.
        def vips_resizes?(image, width, height, option)
          case option
          when '>' then image.width > width || image.height > height
          when '<' then image.width < width && image.height < height
          else true
          end
        end

        # Vips specifies PDF layers at load time.
        def vips_pdf_page
          layer = directives.fetch(:layer, false)
          layer if layer && Vips::Image.new_from_file(source_path).get('vips-loader') == 'pdfload'
        end
      end
    end
  end
end

Hydra::Derivatives::Processors::Image.prepend(Hydra::Derivatives::Processors::ImageDecorator)
