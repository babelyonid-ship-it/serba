# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::LdapSyncHelper, feature_category: :system_access do
  let_it_be(:group) { build(:group) }

  describe '#ldap_sync_now_button_data' do
    sync_group_ldap_path = '/groups/foo-bar/-/ldap/sync'

    before do
      allow(helper).to receive(:sync_group_ldap_path).with(group).and_return(sync_group_ldap_path)
    end

    subject(:button_data) { helper.ldap_sync_now_button_data(group) }

    it 'sets `path` key correctly' do
      expect(button_data[:path]).to eq(sync_group_ldap_path)
    end

    it 'sets `modal_attributes` key to valid json' do
      expect(button_data[:modal_attributes]).to be_valid_json
    end
  end
end
