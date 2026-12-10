# frozen_string_literal: true

require_relative 'spec_helper'

RSpec.describe Migration::Preflight do
  let(:depositors) { { 'jsmith01' => 'jane.smith@tufts.edu' } }

  def stops(rows, manifest = default_manifest(rows), known_ids: ['col1'])
    b = batch(rows, manifest)
    described_class.new(Migration::Transform.new(b, depositors:), b.manifest, known_ids:).stops
  end

  it 'passes a clean batch' do
    expect(stops([work('w1'), file_set('f1', 'w1')])).to be_empty
  end

  it 'stops on a missing required value' do
    expect(stops([work('w1', title_1: '')])).to eq ['MISSING REQUIRED: 1 (w1 title_1)']
  end

  it 'requires a parent for everything but collections' do
    expect(stops([work('w1', parent: nil)])).to eq ['MISSING REQUIRED: 1 (w1 parents_1)']
  end

  it 'stops on a file set the manifest does not list' do
    rows = [work('w1'), file_set('f1', 'w1')]
    expect(stops(rows, default_manifest(rows).first(1))).to include('UNMATCHED FILES: 1 (f1 not in manifest.csv)')
  end

  it 'stops on a manifest file with no metadata row' do
    rows = [work('w1'), file_set('f1', 'w1')]
    expect(stops([rows.first], default_manifest(rows))).to eq ['UNMATCHED FILES: 1 (f1 not in metadata.csv)']
  end

  it "does not count a left-out work's files as unmatched" do
    rows = [work('t1', model: 'Tei'), file_set('f1', 't1')]
    expect(stops(rows)).to be_empty
  end

  it 'stops on a file set with no sha1' do
    rows = [work('w1'), file_set('f1', 'w1')]
    manifest = default_manifest(rows).map { |e| e.merge('checksum' => nil) }
    expect(stops(rows, manifest)).to eq ['NO SHA1: 1 (f1)']
  end

  it 'lets a file set with no file in MIRA through, to be created without one' do
    rows = [work('w1'), file_set('f1', 'w1')]
    manifest = default_manifest(rows).map { |e| e.merge('bytes' => nil, 'checksum' => nil) }
    expect(stops(rows, manifest)).to be_empty
  end

  it 'stops on a parent that is in neither this batch nor an earlier sheet' do
    expect(stops([work('w1', parent: 'nowhere')])).to eq ['UNKNOWN PARENT (not in this batch or an earlier prepared sheet): 1 (w1 -> nowhere)']
  end

  it 'stops on a transcript pointing at a file set that is not there' do
    rows = [work('w1'), file_set('f1', 'w1', tufts_transcript_of: 'gone')]
    expect(stops(rows)).to eq ['UNKNOWN TRANSCRIPT TARGET: 1 (f1 -> gone)']
  end

  it 'stops on a depositor uid with no email' do
    expect(stops([work('w1', depositor: 'nobody')])).to eq ['UNMAPPED DEPOSITOR (add the uid to the depositors file): 1 (nobody)']
  end

  it 'stops on a model with no mapping' do
    expect(stops([work('w1', model: 'Mystery')])).to eq ['UNKNOWN MODEL: 1 (w1 (Mystery))']
  end

  it 'stops on a visibility Hyku does not have' do
    expect(stops([work('w1', visibility: 'private')])).to eq ['UNKNOWN VISIBILITY: 1 (w1 visibility=private)']
  end

  it 'lists the first five and counts the rest' do
    rows = (1..7).map { |i| work("w#{i}", title_1: '') }
    expect(stops(rows).first).to eq 'MISSING REQUIRED: 7 (w1 title_1, w2 title_1, w3 title_1, w4 title_1, w5 title_1, and 2 more)'
  end
end
