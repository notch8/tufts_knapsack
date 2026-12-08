# frozen_string_literal: true

require 'open3'
require_relative 'spec_helper'

RSpec.describe 'bin/migration/prepare_sheet' do
  let(:tmp) { Dir.mktmpdir }
  let(:out) { File.join(tmp, 'out') }
  let(:script) { File.expand_path('../prepare_sheet', __dir__) }

  after { FileUtils.rm_rf(tmp) }

  def run(dir, *args)
    Open3.capture2e(script, dir, '--out', out, '--profile', File.join(tmp, 'no-profile.yml'), *args)
  end

  def depositors
    path = File.join(tmp, 'depositors.csv')
    write_csv(path, [{ 'uid' => 'jsmith01', 'email' => 'jane.smith@tufts.edu' }])
    path
  end

  it 'prepares the collection batch, then a batch whose works belong to it' do
    write_batch(File.join(tmp, '000'), [{ 'model' => 'Collection', 'source_identifier' => 'col1', 'title_1' => 'C', 'visibility' => 'open' }])
    write_batch(File.join(tmp, '001'), [work('w1'), file_set('f1', 'w1', file: 'f1_small.srt')],
                [{ 'source_identifier' => 'w1', 'model' => 'Pdf' },
                 { 'source_identifier' => 'f1', 'model' => 'FileSet', 'file' => 'f1_small.srt', 'bytes' => '100',
                   'checksum_algorithm' => 'SHA1', 'checksum' => 'abc' }])

    _, status = run(File.join(tmp, '000'))
    expect(status).to be_success

    output, status = run(File.join(tmp, '001'), '--depositors', depositors)
    expect(status).to be_success
    expect(output).to include('Files under 4 KB', 'f1_small.srt', 'Pre-flight: OK')

    sheet = Migration.read_csv(File.join(out, '001.csv'))
    expect(sheet.map { |row| row.values_at('model', 'depositor', 'sha1') }).to eq [
      ['GenericWorkResource', 'jane.smith@tufts.edu', nil], ['FileSet', nil, 'abc']
    ]
  end

  it 'reports file sets that will be created without a file' do
    write_batch(File.join(tmp, '001'), [work('w1', parent: nil, model: 'Collection'), file_set('f1', 'w1')],
                [{ 'source_identifier' => 'f1', 'model' => 'FileSet', 'file' => 'f1_x.pdf' }])
    output, = run(File.join(tmp, '001'))
    expect(output).to include('Created without a file (no file in MIRA): 1 (f1)')
  end

  it 'with --limit writes the first works with everything under them, under its own name' do
    write_batch(File.join(tmp, '000'), [{ 'model' => 'Collection', 'source_identifier' => 'col1', 'title_1' => 'C', 'visibility' => 'open' }])
    run(File.join(tmp, '000'))
    rows = [work('w1'), file_set('f1', 'w1'), work('w2'), work('c1', parent: 'w2'), file_set('f2', 'c1'), work('w3')]
    write_batch(File.join(tmp, '001'), rows)
    _, status = Open3.capture2e(script, File.join(tmp, '001'), '--out', out, '--limit', '2', '--depositors', depositors)
    expect(status).to be_success
    sheet = Migration.read_csv(File.join(out, '001-first2.csv'))
    expect(sheet.map { |row| row['source_identifier'] }).to eq %w[w1 f1 w2 c1 f2]
  end

  it 'writes no sheet when pre-flight stops' do
    write_batch(File.join(tmp, '001'), [work('w1', parent: 'nowhere')])
    output, status = run(File.join(tmp, '001'), '--depositors', depositors)
    expect(status).not_to be_success
    expect(output).to include('Pre-flight: STOP', 'UNKNOWN PARENT')
    expect(File).not_to exist(File.join(out, '001.csv'))
  end
end
