# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::GroupOauthAppDisabledUser, feature_category: :ai_governance do
  let_it_be(:group) { create(:group) }
  let_it_be(:user) { create(:user) }

  describe 'associations' do
    it { is_expected.to belong_to(:group).required }
    it { is_expected.to belong_to(:user).required }
  end

  describe 'foreign keys' do
    it 'is deleted with its group' do
      row = create(:ai_group_oauth_app_disabled_user)

      Namespace.id_in(row.group_id).delete_all

      expect(described_class.exists?(row.id)).to be(false)
    end

    it 'is deleted with its user' do
      row = create(:ai_group_oauth_app_disabled_user)

      User.id_in(row.user_id).delete_all

      expect(described_class.exists?(row.id)).to be(false)
    end
  end

  describe 'validations' do
    subject(:disabled_user) { create(:ai_group_oauth_app_disabled_user, group: group, user: user) }

    it { is_expected.to validate_uniqueness_of(:user_id).scoped_to(:group_id) }

    context 'when the group is a subgroup' do
      it 'is invalid' do
        disabled_user.group = create(:group, parent: group)

        expect(disabled_user).not_to be_valid
        expect(disabled_user.errors[:group]).to include('must be a top-level group')
      end
    end
  end
end
