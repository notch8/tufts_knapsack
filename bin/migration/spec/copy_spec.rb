# frozen_string_literal: true

require 'aws-sdk-s3'
require_relative 'spec_helper'

RSpec.describe Migration::Copy do
  let(:tmp) { Dir.mktmpdir }
  let(:log) { File.join(tmp, 'copies', '001.csv') }
  let(:sha) { 'a1b2c3d4e5f60718293a4b5c6d7e8f9012345678' }
  let(:objects) { { 'drop' => { "fedora/a1/b2/c3/#{sha}" => 50_000 }, 'repo' => {} } }
  let(:client) { fake_s3 }

  after { FileUtils.rm_rf(tmp) }

  # Answers head_object and copy_object from `objects`, as S3 would, with the copy's SHA1.
  def fake_s3
    Aws::S3::Client.new(stub_responses: true).tap do |s3|
      s3.stub_responses(:head_object, lambda { |context|
        size = objects.dig(context.params[:bucket], context.params[:key])
        size ? { content_length: size } : 'NotFound'
      })
      s3.stub_responses(:copy_object, lambda { |context|
        bucket, key = context.params[:copy_source].split('/', 2)
        objects['repo'][context.params[:key]] = objects.dig(bucket, key)
        { copy_object_result: { checksum_sha1: [[copied_sha].pack('H*')].pack('m0') } }
      })
    end
  end

  def copied_sha = sha

  def run(sheet, manifest, dry_run: false)
    described_class.new(client:, log: Migration::CopyLog.new(log), from: 's3://drop/fedora/', to: 's3://repo',
                        dry_run:).run(described_class.files(sheet, manifest), threads: 2)
  end

  def file_set_row(id, sha1 = sha) = { 'model' => 'FileSet', 'source_identifier' => id, 'sha1' => sha1 }
  def manifest_for(*ids, bytes: '50000') = ids.to_h { |id| [id, { 'source_identifier' => id, 'bytes' => bytes }] }

  it 'reads the drop key from the sha1 the way Fedora stores binaries' do
    expect(described_class.source_key('fedora', sha)).to eq "fedora/a1/b2/c3/#{sha}"
  end

  it 'copies each file set to its own key and logs it, even when two share a file' do
    copy = run([file_set_row('f1'), file_set_row('f2')], manifest_for('f1', 'f2'))
    expect(copy.copied).to contain_exactly('f1', 'f2')
    keys = Migration.read_csv(log).map { |row| row['key'] }
    expect(keys).to all(match(%r{\Af[12]/\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z}))
    expect(objects['repo'].keys).to match_array(keys)
  end

  it 'skips what is already copied on a second run' do
    run([file_set_row('f1')], manifest_for('f1'))
    copy = run([file_set_row('f1')], manifest_for('f1'))
    expect([copy.copied, copy.skipped]).to eq [[], ['f1']]
    expect(Migration.read_csv(log).size).to eq 1
  end

  it 'lists files missing from the drop bucket and files under 4 KB' do
    copy = run([file_set_row('gone', 'ff' * 20), file_set_row('tiny')],
               manifest_for('gone').merge(manifest_for('tiny', bytes: '100')))
    expect(copy.missing).to eq ["gone (fedora/ff/ff/ff/#{'ff' * 20})"]
    expect(copy.small).to eq ['tiny']
    expect(copy).not_to be_ok
  end

  it 'leaves out file sets with no file' do
    copy = run([file_set_row('empty', nil)], manifest_for('empty', bytes: nil))
    expect(copy.to_s).to eq "Copied: 0\nAlready copied: 0"
  end

  it 'copies nothing on a dry run' do
    copy = run([file_set_row('f1')], manifest_for('f1'), dry_run: true)
    expect(copy.to_s).to start_with('To copy: 1')
    expect(objects['repo']).to be_empty
    expect(File).not_to exist(log)
  end

  context 'when the copy does not match the manifest sha1' do
    def copied_sha = '0' * 40

    it 'removes the copy and reports it' do
      copy = run([file_set_row('f1')], manifest_for('f1'))
      expect(copy.failed).to eq ["f1 (sha1 #{'0' * 40} does not match the manifest)"]
      expect(client.api_requests.map { |r| r[:operation_name] }).to include(:delete_object)
      expect(File).not_to exist(log)
    end
  end
end
