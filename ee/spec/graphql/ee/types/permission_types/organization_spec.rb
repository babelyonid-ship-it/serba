# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::PermissionTypes::Organization, feature_category: :organization do
  include GraphqlHelpers

  it 'has the organization analytics permissions' do
    expected_permissions = %i[
      read_ci_cd_analytics
      read_cycle_analytics
      read_dora4_analytics
      read_pro_ai_analytics
      start_artifact_central_trial
    ]

    expected_permissions.each do |permission|
      expect(described_class).to have_graphql_field(permission)
    end
  end

  describe 'organization analytics permissions' do
    let_it_be(:organization) { create(:organization) }
    let_it_be(:owner) { create(:organization_owner, organization: organization).user }
    let_it_be(:member) { create(:organization_user, organization: organization).user }

    before do
      stub_licensed_features(ai_analytics: true)
    end

    it 'grants an organization owner the ability' do
      expect(resolve_field(:read_pro_ai_analytics, organization, current_user: owner)).to be(true)
    end

    it 'withholds the ability from a regular organization member' do
      expect(resolve_field(:read_pro_ai_analytics, organization, current_user: member)).to be(false)
    end

    it 'withholds the ability when the feature is not licensed' do
      stub_licensed_features(ai_analytics: false)

      expect(resolve_field(:read_pro_ai_analytics, organization, current_user: owner)).to be(false)
    end

    it 'withholds the ability from an organization owner on GitLab.com' do
      allow(::Gitlab).to receive(:com?).and_return(true)

      expect(resolve_field(:read_pro_ai_analytics, organization, current_user: owner)).to be(false)
    end
  end

  describe 'start_artifact_central_trial' do
    let_it_be(:organization) { create(:organization) }
    let_it_be(:owner) { create(:organization_owner, organization: organization).user }
    let_it_be(:member) { create(:organization_user, organization: organization).user }

    subject(:can_start) { resolve_field(:start_artifact_central_trial, organization, current_user: current_user) }

    context 'on GitLab.com', :saas_gitlab_com_subscriptions do
      context 'with an organization owner' do
        let(:current_user) { owner }

        it { is_expected.to be(true) }
      end

      context 'with a regular organization member' do
        let(:current_user) { member }

        it { is_expected.to be(false) }
      end
    end

    context 'when off GitLab.com, where one trial covers the instance' do
      context 'with an organization owner who is not an administrator' do
        let(:current_user) { owner }

        it { is_expected.to be(false) }
      end

      context 'with an administrator', :enable_admin_mode do
        let(:current_user) { create(:admin) }

        it { is_expected.to be(true) }
      end
    end
  end
end
