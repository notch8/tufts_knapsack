# frozen_string_literal: true

# Active Storage blocks libvips' untrusted loaders at boot; thumbnails need these two.
require 'ruby-vips'

Vips.block_untrusted(true)
Vips.block('VipsForeignLoadPdf', false)
Vips.block('VipsForeignLoadJp2k', false)
