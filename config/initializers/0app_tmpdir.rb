# frozen_string_literal: true

require 'tmpdir'

# Ruby rejects a world-writable /tmp without the sticky bit (the fsGroup'd emptyDir) and falls back to the cwd.
system_tmp = File.stat('/tmp') if File.directory?('/tmp')

if ENV['TMPDIR'].blank? && system_tmp&.world_writable? && !system_tmp.sticky?
  app_tmp = '/tmp/app'
  FileUtils.mkdir_p(app_tmp, mode: 0o700)
  ENV['TMPDIR'] = app_tmp
  # MiniMagick read Dir.tmpdir when Hyku required it, before this ran.
  MiniMagick.tmpdir = app_tmp if defined?(MiniMagick)
end
