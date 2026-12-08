# frozen_string_literal: true

require 'csv'
require 'yaml'

module Migration
  ROOT = File.expand_path('../../..', __dir__)
  WORK_DIR = File.join(ROOT, 'tmp/migration')
  MAPPING = YAML.safe_load_file(File.expand_path('../config/mapping.yml', __dir__))
  SMALL_FILE_BYTES = 4096

  def self.read_csv(path)
    CSV.read(path, headers: true, encoding: 'bom|utf-8').map(&:to_h)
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
