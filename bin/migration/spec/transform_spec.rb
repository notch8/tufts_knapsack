# frozen_string_literal: true

require_relative 'spec_helper'

RSpec.describe Migration::Transform do
  def transform(rows, **options)
    described_class.new(batch(rows), **options)
  end

  it 'maps MIRA work types to the Hyku model and keeps the MIRA type' do
    row = transform([work('w1', model: 'Image')]).rows.first
    expect(row.values_at('model', 'tufts_work_type')).to eq %w[GenericWorkResource Image]
  end

  it 'keeps a tufts_work_type Tufts already sent' do
    row = transform([work('w1', model: 'ImageResource', tufts_work_type: 'Image')]).rows.first
    expect(row['tufts_work_type']).to eq 'Image'
  end

  it 'leaves collections and file sets as they are' do
    rows = transform([{ 'model' => 'Collection', 'source_identifier' => 'col1' }, work('w1'), file_set('f1', 'w1')]).rows
    expect(rows.map { |row| row['model'] }).to eq %w[Collection GenericWorkResource FileSet]
  end

  it 'leaves out TEI, RCR and VotingRecord works with everything under them' do
    result = transform([work('t1', model: 'Tei'), file_set('f1', 't1'), work('p1'), file_set('f2', 'p1')])
    expect(result.rows.map { |row| row['source_identifier'] }).to eq %w[p1 f2]
    expect(result.excluded.map { |row| row['source_identifier'] }).to eq %w[t1 f1]
  end

  it 'turns Tufts-only visibility into authenticated, including embargo and lease visibility' do
    row = transform([work('w1', visibility: 'tufts', visibility_after_embargo: 'tufts', visibility_during_lease: 'open')]).rows.first
    expect(row.values_at('visibility', 'visibility_after_embargo', 'visibility_during_lease')).to eq %w[authenticated authenticated open]
  end

  it 'maps depositor uids to emails' do
    row = transform([work('w1')], depositors: { 'jsmith01' => 'jane.smith@tufts.edu' }).rows.first
    expect(row['depositor']).to eq 'jane.smith@tufts.edu'
  end

  it 'gives placeholder depositors the migration user' do
    mapping = Migration::MAPPING.merge('placeholder_depositors' => ['fedora3'])
    row = described_class.new(batch([work('w1', depositor: 'fedora3')]), migration_user: 'migration@notch8.com', mapping:).rows.first
    expect(row['depositor']).to eq 'migration@notch8.com'
  end

  it "adds each file set's sha1 from the manifest" do
    rows = transform([work('w1'), file_set('f1', 'w1')]).rows
    expect(rows.last['sha1']).to eq 'sha-f1'
  end

  it 'adds the sha1 and tufts_work_type columns to the headers' do
    expect(transform([work('w1'), file_set('f1', 'w1')]).headers).to include('sha1', 'tufts_work_type')
  end
end
