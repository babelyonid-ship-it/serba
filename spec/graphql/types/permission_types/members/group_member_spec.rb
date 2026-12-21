# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::PermissionTypes::Members::GroupMember, feature_category: :groups_and_projects do
  include GraphqlHelpers

  it 'has the correct permissions' do
    expected_permissions = [
      :read_group, :create_projects, :create_custom_emoji, :remove_group, :view_edit_page
    ]

    expected_permissions.each do |permission|
      expect(described_class).to have_graphql_field(permission)
    end
  end

  describe '#view_edit_page' do
    let_it_be(:member) { create(:group_member) }
    let_it_be(:user) { create(:user) }

    subject(:view_edit_page) { resolve_field(:view_edit_page, member, current_user: user) }

    it 'is false without any of the edit page permissions' do
      expect(view_edit_page).to be(false)
    end

    it 'is true with remove_group' do
      stub_ability(user, member, remove_group: true)

      expect(view_edit_page).to be(true)
    end

    it 'is true with archive_group' do
      stub_ability(user, member, archive_group: true)

      expect(view_edit_page).to be(true)
    end

    it 'is true with update_merge_request_setting' do
      stub_ability(user, member, update_merge_request_setting: true)

      expect(view_edit_page).to be(true)
    end
  end
end
