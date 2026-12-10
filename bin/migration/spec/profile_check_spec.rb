# frozen_string_literal: true

require_relative 'spec_helper'

RSpec.describe Migration::ProfileCheck do
  let(:properties) do
    {
      'title' => { 'available_on' => { 'class' => %w[GenericWorkResource Hyrax::FileSet] }, 'cardinality' => { 'minimum' => 1 } },
      'subject' => { 'available_on' => { 'class' => %w[GenericWorkResource] } },
      'rights_statement' => { 'available_on' => { 'class' => %w[GenericWorkResource] },
                              'cardinality' => { 'maximum' => 1 },
                              'controlled_values' => { 'sources' => ['rights_statements'] } }
    }
  end
  let(:authorities) { { 'rights_statements' => ['http://rightsstatements.org/vocab/NoC-US/1.0/'] } }
  let(:mapping) { { 'profile_classes' => { 'FileSet' => 'Hyrax::FileSet' }, 'import_columns' => %w[source_identifier model] } }

  def stops(*rows)
    described_class.new(properties, authorities, mapping:).stops(rows)
  end

  def row(**fields)
    { 'source_identifier' => 'w1', 'model' => 'GenericWorkResource', 'title_1' => 'A' }.merge(fields.transform_keys(&:to_s))
  end

  it 'passes a row the profile allows' do
    expect(stops(row(subject_1: 'Maps', rights_statement: 'http://rightsstatements.org/vocab/NoC-US/1.0/'))).to be_empty
  end

  it 'stops on a field the profile does not have for that class, counted per field' do
    expect(stops(row(call_number: 'MS001'), row(source_identifier: 'w2', call_number: 'MS002')))
      .to eq ['NOT IN PROFILE (would be dropped): 1 (call_number on GenericWorkResource x2)']
  end

  it 'reads the sheet model through profile_classes' do
    expect(stops(row(model: 'FileSet', subject_1: 'Maps'))).to eq ['NOT IN PROFILE (would be dropped): 1 (subject on Hyrax::FileSet x1)']
  end

  it 'ignores empty columns' do
    expect(stops(row(call_number: ' '))).to be_empty
  end

  it 'stops on a missing required field' do
    expect(stops(row(title_1: nil))).to eq ['MISSING REQUIRED BY PROFILE: 1 (w1 title)']
  end

  it 'stops on a second value in a single-value field' do
    expect(stops(row(rights_statement_1: 'http://rightsstatements.org/vocab/NoC-US/1.0/',
                     rights_statement_2: 'http://rightsstatements.org/vocab/NoC-US/1.0/')))
      .to eq ['ONE VALUE ALLOWED: 1 (w1 rights_statement (2))']
  end

  it 'stops on a value outside the controlled list' do
    expect(stops(row(rights_statement: 'Public domain'))).to eq ['NOT IN VOCABULARY: 1 (w1 rights_statement=Public domain)']
  end

  context 'with a field on a list kept in the database' do
    before do
      properties['department'] = { 'available_on' => { 'class' => %w[GenericWorkResource] },
                                   'controlled_values' => { 'sources' => ['tufts_departments'] } }
    end

    it 'stops when the list was not exported, rather than passing the values unchecked' do
      expect(stops(row(department: 'History')))
        .to eq ['VOCABULARY NOT LOADED (export it from Dashboard > Controlled vocabularies into --vocabularies): 1 (department (tufts_departments))']
    end

    it 'says nothing when no row uses the field' do
      expect(stops(row)).to be_empty
    end
  end

  it 'leaves fields on remote sources unchecked' do
    properties['subject']['controlled_values'] = { 'sources' => ['loc/subjects'] }
    properties['place'] = { 'available_on' => { 'class' => %w[GenericWorkResource] }, 'controlled_values' => { 'sources' => ['geonames'] } }
    expect(stops(row(subject_1: 'Maps', place: 'Medford'))).to be_empty
  end

  it 'uses only the first named source, as Hyku does' do
    properties['subject']['controlled_values'] = { 'sources' => [' loc/subjects', 'tufts_subjects'] }
    expect(stops(row(subject_1: 'http://id.loc.gov/authorities/subjects/sh85080672'))).to be_empty
  end

  it 'loads an exported list that has no terms yet' do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, 'tufts_departments.yml'), "source_key: tufts_departments\nlabel: Departments\nterms:\n")
      expect(described_class.exported(dir)).to eq('tufts_departments' => [])
    end
  end

  it 'reads lists exported from the dashboard, which win over a config file of the same name' do
    Dir.mktmpdir do |dir|
      properties['department'] = { 'available_on' => { 'class' => %w[GenericWorkResource] },
                                   'controlled_values' => { 'sources' => ['tufts_departments'] } }
      File.write(File.join(dir, 'profile.yml'), { 'properties' => properties }.to_yaml)
      FileUtils.mkdir_p(%W[#{dir}/authorities #{dir}/vocabularies])
      File.write(File.join(dir, 'authorities/rights_statements.yml'), { 'terms' => [{ 'id' => 'old' }] }.to_yaml)
      File.write(File.join(dir, 'vocabularies/rights_statements.yml'),
                 "source_key: rights_statements\nlabel: Rights statements\nterms:\n- id: new\n  term: New\n  active: true\n")
      File.write(File.join(dir, 'vocabularies/tufts_departments.csv'), "id,label,active\nhistory,History,true\n")
      check = described_class.load(File.join(dir, 'profile.yml'), File.join(dir, 'authorities'), File.join(dir, 'vocabularies'))
      expect(check.stops([row(rights_statement: 'old', department: 'History')]))
        .to eq ['NOT IN VOCABULARY: 2 (w1 rights_statement=old, w1 department=History)']
    end
  end

  it 'loads a profile and authority files from disk' do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, 'profile.yml'), { 'properties' => properties }.to_yaml)
      FileUtils.mkdir_p(File.join(dir, 'authorities'))
      File.write(File.join(dir, 'authorities/rights_statements.yml'),
                 { 'terms' => [{ 'id' => 'http://rightsstatements.org/vocab/NoC-US/1.0/' }] }.to_yaml)
      check = described_class.load(File.join(dir, 'profile.yml'), File.join(dir, 'authorities'))
      expect(check.stops([row(rights_statement: 'nope')])).to eq ['NOT IN VOCABULARY: 1 (w1 rights_statement=nope)']
    end
  end
end
