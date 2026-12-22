# frozen_string_literal: true

# OVERRIDE ActiveStorage 8.1.4.1 Vips.block_untrusted: re-enables libvips' PDF and JPEG 2000 loaders after Active Storage blocks them at boot.
#   Remove once samvera/hyku#3670 is released.
require 'ruby-vips'

Vips.block_untrusted(true)
Vips.block('VipsForeignLoadPdf', false)
Vips.block('VipsForeignLoadJp2k', false)

# libvips 8.14 reuses a finished JPEG 2000 loader from its operation cache, so opening the same file again fails.
Vips.cache_set_max(0)
