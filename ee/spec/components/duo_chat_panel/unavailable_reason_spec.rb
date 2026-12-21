# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DuoChatPanel::UnavailableReason, feature_category: :duo_chat do
  using RSpec::Parameterized::TableSyntax

  let(:user) { build_stubbed(:user) }
  let(:project) { nil }
  let(:group) { nil }
  let(:root_group) { build_stubbed(:group) }
  let(:subscription) { nil }
  let(:chat_access) { false }
  let(:identity_verification_required) { false }
  let(:instance) { described_class.new(user: user, project: project, group: group) }

  subject(:reason) { instance.execute }

  before do
    stub_ability(user, :global, access_duo_entry_point: chat_access) if user
    allow(::Gitlab::CurrentSettings).to receive(:duo_never_on?).and_return(false)
    allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
      allow(authorizer).to receive(:dap_identity_verification_required?)
        .and_return(identity_verification_required)
    end
  end

  def stub_container(container, duo_enabled: true, can_admin: false)
    root = container.is_a?(Project) ? root_group : container
    admin_ability = container.is_a?(Project) ? :admin_project : :admin_group

    allow(container).to receive_messages(duo_features_enabled: duo_enabled, root_ancestor: root)
    allow(root).to receive(:actual_gitlab_subscription).and_return(subscription)
    stub_ability(user, container, access_duo_features: duo_enabled, admin_ability => can_admin)
  end

  def stub_trial_eligibility(root, eligible)
    allow(root).to receive(:has_free_or_no_subscription?).and_return(true)
    stub_ability(user, root, start_trial: eligible)
  end

  context 'without a user' do
    let(:user) { nil }

    it { is_expected.to be_nil }
  end

  context 'when GitLab Duo is turned off for the instance' do
    let(:chat_access) { true }

    before do
      allow(::Gitlab::CurrentSettings).to receive(:duo_never_on?).and_return(true)
    end

    it { is_expected.to eq(:duo_turned_off) }
  end

  context 'when the user has access to GitLab Duo Chat' do
    let(:chat_access) { true }

    it { is_expected.to be_nil }

    context 'with a project that has GitLab Duo turned on' do
      let(:project) { build_stubbed(:project) }

      before do
        stub_container(project)
      end

      it { is_expected.to be_nil }
    end
  end

  context 'when the user has no access to GitLab Duo Chat' do
    it { is_expected.to eq(:access_denied) }

    context 'on GitLab.com, where the panel offers a trial', :saas_gitlab_com_subscriptions do
      it 'gives no reason that offers a trial' do
        expect(reason).to eq(:access_denied)
      end
    end
  end

  context 'when GitLab Duo is turned off for the project' do
    let(:project) { build_stubbed(:project) }
    let(:chat_access) { true }

    context 'when the user cannot turn it on' do
      before do
        stub_container(project, duo_enabled: false, can_admin: false)
      end

      it 'wins over access the user has elsewhere' do
        expect(reason).to eq(:duo_turned_off)
      end

      it 'does not check identity verification' do
        allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
          expect(authorizer).not_to receive(:dap_identity_verification_required?)
        end

        reason
      end
    end

    context 'when the user can turn it on' do
      before do
        stub_container(project, duo_enabled: false, can_admin: true)
      end

      it { is_expected.to eq(:duo_turned_off) }

      context 'when the user has no access to GitLab Duo Chat' do
        let(:chat_access) { false }

        it 'gives the missing access, as the panel does' do
          expect(reason).to eq(:access_denied)
        end

        context 'on a Dedicated instance', :dedicated do
          it { is_expected.to eq(:duo_turned_off) }
        end
      end
    end
  end

  context 'when GitLab Duo is turned off for the group' do
    let(:group) { build_stubbed(:group) }
    let(:chat_access) { true }

    before do
      stub_container(group, duo_enabled: false, can_admin: false)
    end

    it { is_expected.to eq(:duo_turned_off) }
  end

  context 'when GitLab Duo is turned off for the default GitLab Duo namespace of the user' do
    let(:default_namespace) { build_stubbed(:group) }
    let(:chat_access) { true }

    before do
      allow(::Gitlab::Llm::DuoChat).to receive(:duo_scope_hash)
        .with(user, nil, nil, nil)
        .and_return({ namespace: default_namespace, default_namespace_applied: true })
      stub_container(default_namespace, duo_enabled: false, can_admin: can_admin)
    end

    context 'when the user cannot turn it on' do
      let(:can_admin) { false }

      it { is_expected.to eq(:duo_turned_off) }
    end

    context 'when the user can turn it on' do
      let(:can_admin) { true }

      it { is_expected.to eq(:duo_turned_off) }
    end
  end

  context 'when the user must verify their identity' do
    let(:identity_verification_required) { true }

    context 'with a project' do
      let(:project) { build_stubbed(:project) }

      before do
        stub_container(project)
      end

      it { is_expected.to eq(:identity_verification_required) }

      context 'when the user has access to GitLab Duo Chat elsewhere' do
        let(:chat_access) { true }

        it { is_expected.to eq(:identity_verification_required) }
      end

      context 'when the subscription has also expired' do
        before do
          allow(License).to receive(:current).and_return(build(:license, :expired_paid))
        end

        it { is_expected.to eq(:identity_verification_required) }
      end
    end

    context 'without a project or group' do
      it 'is not checked, as on a page of the panel without one' do
        expect(reason).to eq(:access_denied)
      end
    end
  end

  context 'when the subscription has expired' do
    context 'on a self-managed instance' do
      before do
        allow(License).to receive(:current).and_return(build(:license, :expired_paid))
      end

      it { is_expected.to eq(:subscription_expired) }

      context 'when the user has access to GitLab Duo Chat' do
        let(:chat_access) { true }

        it { is_expected.to eq(:subscription_expired) }
      end

      context 'when GitLab Duo is also turned off for a project the user can administer' do
        let(:project) { build_stubbed(:project) }
        let(:chat_access) { true }

        before do
          stub_container(project, duo_enabled: false, can_admin: true)
        end

        it { is_expected.to eq(:subscription_expired) }
      end
    end

    context 'on GitLab.com', :saas_gitlab_com_subscriptions do
      let(:group) { build_stubbed(:group) }
      let(:subscription) { instance_double(GitlabSubscription, paid_and_expired?: true) }

      before do
        stub_container(group)
        allow(GitlabSubscriptions::Trials).to receive(:free_plan_expired?).with(group).and_return(true)
      end

      it 'wins over an expired trial' do
        expect(reason).to eq(:subscription_expired)
      end

      context 'when the subscription is not paid and expired' do
        let(:subscription) { instance_double(GitlabSubscription, paid_and_expired?: false) }

        it { is_expected.to eq(:trial_expired) }
      end
    end
  end

  context 'when the user has no default GitLab Duo namespace' do
    let(:chat_access) { true }

    context 'on GitLab.com', :saas_gitlab_com_subscriptions do
      it { is_expected.to eq(:default_namespace_missing) }

      context 'with a project' do
        let(:project) { build_stubbed(:project) }

        before do
          stub_container(project)
        end

        it { is_expected.to be_nil }
      end

      context 'when the user has no access to GitLab Duo Chat' do
        let(:chat_access) { false }

        it { is_expected.to eq(:access_denied) }
      end
    end

    context 'on a self-managed instance' do
      it { is_expected.to be_nil }
    end
  end

  context 'when the trial has ended' do
    context 'on GitLab.com', :saas_gitlab_com_subscriptions do
      let(:project) { build_stubbed(:project) }

      before do
        stub_container(project)
        allow(GitlabSubscriptions::Trials).to receive(:free_plan_expired?).with(root_group).and_return(true)
        stub_trial_eligibility(root_group, true)
      end

      it 'wins over a trial that can be started' do
        expect(reason).to eq(:trial_expired)
      end

      context 'when the user has access to GitLab Duo Chat' do
        let(:chat_access) { true }

        it { is_expected.to be_nil }
      end
    end

    context 'on a self-managed instance' do
      before do
        allow(License).to receive(:current).and_return(build(:license, :ultimate_trial, expired: true))
      end

      it { is_expected.to eq(:trial_expired) }
    end
  end

  context 'on a Dedicated instance, when the user can administer the project', :dedicated do
    let(:project) { build_stubbed(:project) }

    before do
      stub_container(project, duo_enabled: true, can_admin: true)
    end

    it 'gives the missing access, where the panel links to the GitLab Duo settings' do
      expect(reason).to eq(:access_denied)
    end
  end

  context 'when a trial is being set up',
    :saas_gitlab_com_subscriptions, :use_clean_rails_memory_store_caching do
    let(:group) { build_stubbed(:group) }

    before do
      stub_container(group)
      allow(GitlabSubscriptions::Trials).to receive(:free_plan_expired?).with(group).and_return(false)
      stub_trial_eligibility(group, true)
      GitlabSubscriptions::Trials::PendingTrialMarker.set(group.id)
    end

    it { is_expected.to eq(:trial_pending) }

    context 'when the user cannot start a trial' do
      before do
        stub_trial_eligibility(group, false)
      end

      it 'gives the missing access, as the panel does' do
        expect(reason).to eq(:access_denied)
      end
    end

    context 'when the user has access to GitLab Duo Chat' do
      let(:chat_access) { true }

      it { is_expected.to be_nil }
    end

    context 'when not on GitLab.com' do
      before do
        stub_saas_features(gitlab_com_subscriptions: false)
      end

      it { is_expected.to eq(:access_denied) }
    end
  end
end
