# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSubscriptions::OrganizationBilling, :saas, feature_category: :consumables_cost_management do
  describe '.credits_active?' do
    let_it_be_with_reload(:organization) { create(:organization) }

    subject { described_class.credits_active?(organization) }

    before do
      stub_ee_application_setting(should_check_namespace_plan: true)
    end

    def nominate(namespace, plan: :ultimate)
      create(:organization_gitlab_subscription, organization: organization,
        gitlab_subscription: create(:gitlab_subscription, plan, namespace: namespace))
    end

    context 'when an entitled group in the organization is nominated' do
      before do
        nominate(create(:group, organization: organization))
      end

      it { is_expected.to be(true) }

      context 'when organization_billing is disabled' do
        before do
          stub_feature_flags(organization_billing: false)
        end

        it { is_expected.to be(false) }
      end
    end

    context 'when the nominated group is not entitled to GitLab Credits' do
      before do
        nominate(create(:group, organization: organization), plan: :free)
      end

      it { is_expected.to be(false) }
    end

    context 'when the nominated group belongs to another organization' do
      before do
        nominate(create(:group, organization: create(:organization)))
      end

      it { is_expected.to be(false) }
    end

    context 'when the nominated namespace is a personal namespace' do
      before do
        nominate(create(:user_namespace, organization: organization))
      end

      it { is_expected.to be(false) }
    end

    context 'when the organization is not linked to a subscription' do
      it { is_expected.to be(false) }
    end
  end

  describe '.nominated?' do
    let_it_be_with_reload(:organization) { create(:organization) }

    subject { described_class.nominated?(organization) }

    def nominate(namespace, plan:)
      create(:organization_gitlab_subscription, organization: organization,
        gitlab_subscription: create(:gitlab_subscription, plan, namespace: namespace))
    end

    context 'when a Free group in the organization is nominated' do
      before do
        nominate(create(:group, organization: organization), plan: :free)
      end

      it { is_expected.to be(true) }

      context 'when organization_billing is disabled' do
        before do
          stub_feature_flags(organization_billing: false)
        end

        it { is_expected.to be(false) }
      end
    end

    context 'when the nominated group belongs to another organization' do
      before do
        nominate(create(:group, organization: create(:organization)), plan: :free)
      end

      it { is_expected.to be(false) }
    end

    context 'when the organization is not linked to a subscription' do
      it { is_expected.to be(false) }
    end
  end

  describe '.trialling?' do
    using RSpec::Parameterized::TableSyntax

    let_it_be_with_reload(:organization) { create(:organization) }

    subject { described_class.trialling?(organization) }

    where(:trait, :expected) do
      :free | false
      :premium | false
      :ultimate | false
      :premium_trial | true
      :ultimate_trial | true
      :ultimate_trial_paid_customer | true
    end

    with_them do
      before do
        create(:organization_gitlab_subscription, organization: organization,
          gitlab_subscription: create(:gitlab_subscription, trait,
            namespace: create(:group, organization: organization)))
      end

      it { is_expected.to eq(expected) }
    end

    context 'when the organization is not linked to a subscription' do
      it { is_expected.to be(false) }
    end
  end

  describe '.top_tier?' do
    using RSpec::Parameterized::TableSyntax

    let_it_be_with_reload(:organization) { create(:organization) }

    subject { described_class.top_tier?(organization) }

    where(:trait, :expected) do
      :free | false
      :premium | false
      :ultimate | true
      :gold | true
      :premium_trial | false
    end

    with_them do
      before do
        create(:organization_gitlab_subscription, organization: organization,
          gitlab_subscription: create(:gitlab_subscription, trait,
            namespace: create(:group, organization: organization)))
      end

      it { is_expected.to eq(expected) }
    end

    context 'when the organization is not linked to a subscription' do
      it { is_expected.to be(false) }
    end
  end

  describe '.billing_page_namespace' do
    let_it_be_with_reload(:organization) { create(:organization) }

    subject(:page_namespace) { described_class.billing_page_namespace(organization) }

    context 'when a group in the organization is nominated' do
      let_it_be(:nominated_group) { create(:group, organization: organization) }

      before_all do
        create(:group, organization: organization)
        create(:organization_gitlab_subscription, organization: organization,
          gitlab_subscription: create(:gitlab_subscription, :ultimate, namespace: nominated_group))
      end

      it { is_expected.to eq(nominated_group) }
    end

    context 'when no group is nominated' do
      context 'with a single top-level group' do
        let_it_be(:top_level_group) { create(:group, organization: organization) }

        before_all do
          create(:group, parent: top_level_group)
        end

        it { is_expected.to eq(top_level_group) }

        it 'looks the group up once per request', :request_store do
          described_class.billing_page_namespace(organization)

          expect { described_class.billing_page_namespace(organization) }.not_to exceed_query_limit(0)
        end

        context 'when the instance is not GitLab.com' do
          before do
            stub_saas_features(gitlab_com_subscriptions: false)
          end

          it { is_expected.to be_nil }
        end
      end

      context 'with several top-level groups' do
        before_all do
          create_list(:group, 2, organization: organization)
        end

        it { is_expected.to be_nil }
      end

      context 'without any group' do
        it { is_expected.to be_nil }
      end
    end
  end

  describe '.owners_emails' do
    let_it_be(:organization) { create(:organization) }
    let_it_be(:owner) { create(:user) }
    let_it_be(:blocked_owner) { create(:user, :blocked) }
    let_it_be(:member) { create(:user) }

    before_all do
      create(:organization_owner, organization: organization, user: owner)
      create(:organization_owner, organization: organization, user: blocked_owner)
      create(:organization_user, organization: organization, user: member)
    end

    it 'returns the emails of the active owners only' do
      expect(described_class.owners_emails(organization)).to contain_exactly(owner.email)
    end

    context 'when the organization has no owners' do
      it 'returns no emails' do
        expect(described_class.owners_emails(create(:organization))).to be_empty
      end
    end
  end

  describe '.notification_emails' do
    let_it_be_with_refind(:organization) { create(:organization) }
    let_it_be(:organization_owner) { create(:user) }
    let_it_be(:group_owner) { create(:user) }
    let_it_be_with_refind(:billing_namespace) { create(:group, organization: organization, owners: group_owner) }

    subject(:notification_emails) { described_class.notification_emails(organization, billing_namespace) }

    context 'when the organization has active owners' do
      before_all do
        create(:organization_owner, organization: organization, user: organization_owner)
      end

      it { is_expected.to contain_exactly(organization_owner.email) }
    end

    context 'when the organization has no active owners' do
      it 'returns the emails of the nominated group owners' do
        is_expected.to contain_exactly(group_owner.email)
      end

      context 'when the nominated group has moved to another organization' do
        before do
          billing_namespace.update_columns(organization_id: create(:organization).id)
        end

        it 'returns no emails, so its owners are not told about this organization' do
          is_expected.to be_empty
        end
      end
    end
  end

  describe '.billing_namespace' do
    let_it_be(:link) { create(:organization_gitlab_subscription) }
    let_it_be(:organization) { link.organization }

    subject(:billing_namespace) { described_class.billing_namespace(organization) }

    it { is_expected.to eq(link.gitlab_subscription.namespace) }

    it 'looks up the nominated group once per request', :request_store do
      described_class.billing_namespace(organization)
      other_instance = Organizations::Organization.find(organization.id)

      expect { described_class.billing_namespace(other_instance) }.not_to exceed_query_limit(0)
    end

    context 'when organization_billing is disabled' do
      before do
        stub_feature_flags(organization_billing: false)
      end

      it { is_expected.to be_nil }
    end

    context 'when the organization is the default organization' do
      # rubocop:disable Gitlab/RSpec/AvoidCreateDefaultOrganization -- exercising the default Organization short-circuit
      let_it_be(:default_organization) { create(:organization, :default) }
      # rubocop:enable Gitlab/RSpec/AvoidCreateDefaultOrganization

      it 'returns nil without querying' do
        result = :not_called

        expect { result = described_class.billing_namespace(default_organization) }.not_to exceed_query_limit(0)
        expect(result).to be_nil
      end
    end
  end
end
