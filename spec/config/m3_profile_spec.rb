# frozen_string_literal: true

require 'rails_helper'

# rubocop:disable RSpec/DescribeClass
RSpec.describe 'config/metadata_profiles/m3_profile.yaml' do
  let(:path) { HykuKnapsack::Engine.root.join('config', 'metadata_profiles', 'm3_profile.yaml').to_s }
  let(:profile) { YAML.safe_load_file(path) }
  let(:validator) { Hyrax::FlexibleSchemaValidatorService.new(profile:).tap(&:validate!) }

  it 'is the profile a new tenant starts from' do
    expect(Hyrax::Schema.m3_schema_loader.config_paths.first).to eq path
  end

  it 'passes the validation Hyrax skips when it seeds a new tenant' do
    expect(validator.errors).to be_empty
  end

  it 'has no mapping or rendering problems, which an upload only warns about' do
    expect(validator.warnings.grep_v(/`redirects`/)).to be_empty
  end

  it 'gives every registered work type its fields' do
    profiled = profile['classes'].keys.map { |name| name.delete_suffix('Resource') }

    expect(profiled).to include(*Hyrax.config.registered_curation_concern_types.map { |name| name.delete_suffix('Resource') })
  end
end
# rubocop:enable RSpec/DescribeClass
