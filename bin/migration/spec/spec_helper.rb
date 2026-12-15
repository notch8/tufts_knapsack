# frozen_string_literal: true

require 'tmpdir'
require_relative '../lib/migration'

module BatchHelpers
  MANIFEST_HEADERS = %w[source_identifier model title file bytes checksum_algorithm checksum].freeze

  def batch(rows, manifest = default_manifest(rows), name: '001')
    Migration::Batch.new(name, rows, manifest)
  end

  def default_manifest(rows)
    rows.map do |row|
      entry = { 'source_identifier' => row['source_identifier'], 'model' => row['model'], 'file' => row['file'] }
      row['model'] == 'FileSet' ? entry.merge('bytes' => '50000', 'checksum_algorithm' => 'SHA1', 'checksum' => "sha-#{row['source_identifier']}") : entry
    end
  end

  def work(id, model: 'Pdf', parent: 'col1', **extra)
    { 'model' => model, 'source_identifier' => id, 'parents_1' => parent, 'title_1' => "Work #{id}",
      'visibility' => 'open', 'file' => nil, 'depositor' => 'jsmith01' }.merge(extra.transform_keys(&:to_s))
  end

  def file_set(id, parent, **extra)
    { 'model' => 'FileSet', 'source_identifier' => id, 'parents_1' => parent, 'title_1' => "#{id}.pdf",
      'visibility' => 'open', 'file' => "#{id}_#{id}.pdf" }.merge(extra.transform_keys(&:to_s))
  end

  def write_batch(dir, rows, manifest = default_manifest(rows))
    FileUtils.mkdir_p(dir)
    write_csv(File.join(dir, 'metadata.csv'), rows)
    write_csv(File.join(dir, 'manifest.csv'), manifest, MANIFEST_HEADERS)
  end

  def write_csv(path, rows, headers = rows.flat_map(&:keys).uniq)
    CSV.open(path, 'w') do |csv|
      csv << headers
      rows.each { |row| csv << headers.map { |h| row[h] } }
    end
  end
end

RSpec.configure { |config| config.include BatchHelpers }
