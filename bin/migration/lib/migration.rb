# frozen_string_literal: true

require 'csv'
require 'uri'
require 'yaml'

module Migration
  ROOT = File.expand_path('../../..', __dir__)
  WORK_DIR = File.join(ROOT, 'tmp/migration')
  MAPPING = YAML.safe_load_file(File.expand_path('../config/mapping.yml', __dir__))
  SMALL_FILE_BYTES = 4096
  SHOWN = 5

  def self.read_csv(path)
    CSV.read(path, headers: true, encoding: 'bom|utf-8').map(&:to_h)
  end

  def self.listed(label, items)
    return if items.empty?

    more = items.size > SHOWN ? ", and #{items.size - SHOWN} more" : ''
    "#{label}: #{items.size} (#{items.first(SHOWN).join(', ')}#{more})"
  end

  def self.numbered(row, prefix)
    row.select { |key, value| key.match?(/\A#{prefix}_\d+\z/) && !value.to_s.strip.empty? }.values.map(&:strip)
  end
end

require_relative 'migration/batch'
require_relative 'migration/transform'
require_relative 'migration/preflight'
require_relative 'migration/report'
require_relative 'migration/slice'
require_relative 'migration/copy'
require_relative 'migration/copy_log'
require_relative 'migration/profile_loading'
require_relative 'migration/profile_check'
