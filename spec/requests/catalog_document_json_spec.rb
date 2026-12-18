# frozen_string_literal: true

require 'rails_helper'

RSpec.describe "the catalog's document JSON", type: :request, singletenant: true, clean: true do
  let(:profile) { YAML.safe_load_file(Hyrax::Schema.m3_schema_loader.config_paths.first.to_s) }
  let(:work) do
    FactoryBot.valkyrie_create(:generic_work_resource, title: ['Harbor survey'], internal_note: ['staff only'], visibility_setting: 'open')
  end

  before do
    Hyrax::FlexibleSchema.new(profile:).save(validate: false)
    Hyrax.index_adapter.save(resource: work)
  end

  it 'is not found for an anonymous visitor' do
    get "/catalog/#{work.id}"

    expect(response).to have_http_status(:not_found)
  end

  it 'is served to an admin' do
    login_as FactoryBot.create(:user, roles: [:admin])
    get "/catalog/#{work.id}"

    expect(JSON.parse(response.body)).to include('internal_note_tesim' => ['staff only'])
  end

  it 'is served to a member of a group with the admin role' do
    group_admin = FactoryBot.create(:user)
    admin_group = FactoryBot.create(:group, name: 'catalog_admins')
    admin_group.roles << FactoryBot.create(:role, :admin)
    admin_group.add_members_by_id(group_admin.id)
    login_as group_admin
    get "/catalog/#{work.id}"

    expect(JSON.parse(response.body)).to include('internal_note_tesim' => ['staff only'])
  end
end
