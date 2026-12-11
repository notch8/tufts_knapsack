# frozen_string_literal: true

require 'rails_helper'

RSpec.describe "a work's JSON", type: :request, singletenant: true, clean: true do
  let(:profile) { YAML.safe_load_file(Hyrax::Schema.m3_schema_loader.config_paths.first.to_s) }
  let(:depositor) { FactoryBot.create(:user) }
  let(:work) do
    FactoryBot.valkyrie_create(:generic_work_resource, title: ['Harbor survey'], internal_note: ['staff only'],
                                                       visibility_setting: 'open', depositor: depositor.user_key,
                                                       edit_users: [depositor])
  end
  let(:json) do
    get "/concern/generic_works/#{work.id}.json"
    JSON.parse(response.body)
  end

  before { Hyrax::FlexibleSchema.new(profile:).save(validate: false) }

  it 'leaves staff notes out for an anonymous visitor' do
    expect(json).to include('title' => ['Harbor survey'])
    expect(json).not_to have_key('internal_note')
  end

  it 'keeps staff notes for an editor of the work' do
    login_as depositor

    expect(json).to include('internal_note' => ['staff only'])
  end

  it 'keeps staff notes for an admin' do
    login_as FactoryBot.create(:user, roles: [:admin])

    expect(json).to include('internal_note' => ['staff only'])
  end

  context 'with the MIRA sites a work displays in' do
    let(:work) do
      FactoryBot.valkyrie_create(:generic_work_resource, title: ['Harbor survey'], displays_in: ['dl'],
                                                         visibility_setting: 'open', depositor: depositor.user_key,
                                                         edit_users: [depositor])
    end

    it 'leaves them out for an editor of the work' do
      login_as depositor

      expect(json).not_to have_key('displays_in')
    end

    it 'keeps them for a member of a group with the admin role' do
      group_admin = FactoryBot.create(:user)
      admin_group = FactoryBot.create(:group, name: 'json_admins')
      admin_group.roles << FactoryBot.create(:role, :admin)
      admin_group.add_members_by_id(group_admin.id)
      login_as group_admin

      expect(json).to include('displays_in' => ['dl'])
    end
  end

  context 'when a later profile drops the staff note the work was saved with' do
    before do
      work
      Hyrax::FlexibleSchema.new(profile: profile.deep_dup.tap { |later| later['properties'].delete('internal_note') }).save(validate: false)
    end

    it 'still leaves it out for an anonymous visitor' do
      expect(json).not_to have_key('internal_note')
    end
  end
end
