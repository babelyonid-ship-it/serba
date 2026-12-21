# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Doorkeeper::OpenidConnect::Request, feature_category: :system_access do
  describe 'associations' do
    it { is_expected.to belong_to(:access_grant).class_name('Doorkeeper::AccessGrant').inverse_of(:openid_request) }
    it { is_expected.to belong_to(:organization).class_name('Organizations::Organization').optional(false) }
  end

  describe 'sharding key' do
    let_it_be(:access_grant) { create(:oauth_access_grant) }

    subject { build(:oauth_openid_request, access_grant: access_grant) }

    it { is_expected.to populate_sharding_key(:resource_owner_id).with(access_grant.resource_owner_id) }
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:access_grant_id) }
    it { is_expected.to validate_presence_of(:nonce) }
  end
end
