# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Users::IdentityVerification::AuthorizeExternalParticipants, :saas_gitlab_com_subscriptions,
  feature_category: :service_desk do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:free_group) { create(:group_with_plan, plan: :free_plan) }
  let_it_be(:trial_group) { create(:group_with_plan, plan: :ultimate_trial_plan) }
  let_it_be(:opensource_group) { create(:group_with_plan, plan: :opensource_plan) }
  let_it_be(:paid_group) { create(:group_with_plan, plan: :ultimate_plan) }
  let_it_be(:new_user) { create(:user, created_at: described_class::GRANDFATHERED_BEFORE + 1.day) }
  let_it_be(:old_user) { create(:user, created_at: described_class::GRANDFATHERED_BEFORE - 1.day) }
  let_it_be(:old_banned_user) { create(:user, :banned, created_at: described_class::GRANDFATHERED_BEFORE - 1.day) }

  describe '#identity_verification_required?' do
    subject { described_class.new(user: user, root_namespace: group).identity_verification_required? }

    where(:group, :user, :verified, :saas, :expected) do
      ref(:free_group)       | ref(:new_user)        | false | true  | true
      ref(:trial_group)      | ref(:new_user)        | false | true  | true
      ref(:free_group)       | ref(:new_user)        | true  | true  | false
      ref(:opensource_group) | ref(:new_user)        | false | true  | true
      ref(:paid_group)       | ref(:new_user)        | false | true  | false
      ref(:free_group)       | ref(:old_user)        | false | true  | false
      ref(:free_group)       | ref(:old_banned_user) | false | true  | false
      ref(:free_group)       | ref(:new_user)        | false | false | false
    end

    with_them do
      before do
        stub_saas_features(identity_verification: saas)
        allow(user).to receive(:identity_verified?).and_return(verified)
      end

      it { is_expected.to be(expected) }
    end

    context 'when the user is a service account' do
      let_it_be(:banned_user) { create(:user, :banned, created_at: described_class::GRANDFATHERED_BEFORE + 1.day) }
      let_it_be(:creator_service_account) { create(:user, :service_account, created_by: new_user) }

      let(:service_account) do
        create(:user, :service_account, created_by: creator, created_at: described_class::GRANDFATHERED_BEFORE - 1.day)
      end

      subject { described_class.new(user: service_account, root_namespace: group).identity_verification_required? }

      where(:group, :creator, :creator_verified, :expected) do
        ref(:free_group)  | ref(:new_user)                | false | true
        ref(:trial_group) | ref(:new_user)                | false | true
        ref(:free_group)  | ref(:new_user)                | true  | false
        ref(:free_group)  | ref(:old_user)                | false | false
        ref(:free_group)  | ref(:banned_user)             | true  | true
        ref(:free_group)  | ref(:creator_service_account) | true  | true
        ref(:free_group)  | nil                           | false | true
        ref(:paid_group)  | nil                           | false | false
      end

      with_them do
        before do
          stub_saas_features(identity_verification: true)
          allow(creator).to receive(:identity_verified?).and_return(creator_verified) if creator
        end

        it { is_expected.to be(expected) }
      end
    end

    context 'without a user' do
      subject { described_class.new(user: nil, root_namespace: free_group).identity_verification_required? }

      before do
        stub_saas_features(identity_verification: true)
      end

      it { is_expected.to be(false) }
    end

    context 'when the feature flag is disabled' do
      let(:user) { new_user }
      let(:group) { free_group }

      before do
        stub_saas_features(identity_verification: true)
        allow(user).to receive(:identity_verified?).and_return(false)
        stub_feature_flags(service_desk_external_participants_identity_verification: false)
      end

      it { is_expected.to be(false) }
    end

    context 'when the feature flag is enabled for another root namespace only' do
      let(:user) { new_user }
      let(:group) { free_group }

      before do
        stub_saas_features(identity_verification: true)
        allow(user).to receive(:identity_verified?).and_return(false)
        stub_feature_flags(service_desk_external_participants_identity_verification: paid_group)
      end

      it { is_expected.to be(false) }
    end
  end

  describe '#error_response' do
    subject(:response) { described_class.new(user: new_user, root_namespace: free_group).error_response }

    it 'logs the refusal and returns an error', :aggregate_failures do
      expect(Gitlab::AppLogger).to receive(:info).with(
        Labkit::Fields::LOG_MESSAGE => 'Identity verification required to add external email participants',
        Labkit::Fields::CLASS_NAME => described_class.name,
        Labkit::Fields::GL_USER_ID => new_user.id,
        Labkit::Fields::GL_ROOT_NAMESPACE_ID => free_group.id,
        plan: 'free'
      )

      expect(response).to be_error
      expect(response.reason).to eq(:identity_verification_required)
    end

    context 'when the user is a service account' do
      let_it_be(:service_account) { create(:user, :service_account, created_by: new_user) }

      subject(:response) { described_class.new(user: service_account, root_namespace: free_group).error_response }

      it 'asks for the creator to verify' do
        expect(response.message).to eq(
          format(
            s_('ServiceDesk|To add external email participants with this service account, ' \
              'the user who created it must verify their identity at %{url}. Then try again.'),
            url: Gitlab::Routing.url_helpers.identity_verification_url
          )
        )
      end

      context 'when the creator cannot be identity verified' do
        let_it_be(:service_account) { create(:user, :service_account, created_by: nil) }

        it 'explains that the service account cannot be used' do
          expect(response.message).to eq(
            s_('ServiceDesk|This service account cannot add external email participants because the user ' \
              'who created it cannot be identity verified. Use a service account created by a verified user.')
          )
        end
      end
    end
  end

  describe '.for_project' do
    it 'uses the root namespace of the project' do
      project = create(:project, group: create(:group, parent: free_group))

      expect(described_class.for_project(user: new_user, project: project).root_namespace).to eq(free_group)
    end
  end
end
