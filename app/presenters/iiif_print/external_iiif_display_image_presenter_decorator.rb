# frozen_string_literal: true

# OVERRIDE IiifPrint 3.3.1 IiifPrint::ExternalIiifDisplayImagePresenter#display_image_url, #iiif_endpoint: builds image URLs on the requesting tenant's own host.
#   Keep: IiifPrint supports one external host, not one per tenant.

# to_prepare loads decorators before IiifPrint's own classes can be autoloaded.
require File.join(IiifPrint::GEM_PATH, 'app/presenters/iiif_print/external_iiif_display_image_presenter')

module IiifPrint
  module ExternalIiifDisplayImagePresenterDecorator
    def display_image_url(base_url = nil)
      return if latest_file_id.blank?

      "#{iiif_file_url(base_url)}/full/#{Hyrax.config.iiif_image_size_default}/0/default.jpg"
    end

    def iiif_endpoint(_file_id = nil, base_url: nil)
      return if latest_file_id.blank?

      IIIFManifest::IIIFEndpoint.new(iiif_file_url(base_url), profile: Hyrax.config.iiif_image_compliance_level_uri)
    end

    private

    # Hyrax passes a bare hostname; without a scheme, viewers resolve the URL against their own path.
    def iiif_file_url(base_url)
      host = (base_url.presence || hostname).to_s.sub(%r{\Ahttps?://}, '').chomp('/')
      "https://#{host}/iiif/2/#{latest_file_id}"
    end
  end
end

IiifPrint::ExternalIiifDisplayImagePresenter.prepend(IiifPrint::ExternalIiifDisplayImagePresenterDecorator)
