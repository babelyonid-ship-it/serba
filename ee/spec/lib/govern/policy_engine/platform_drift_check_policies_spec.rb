# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::PlatformDriftCheckPolicies, feature_category: :security_policy_management do
  include ::Govern::PolicyPlatformHelpers

  let_it_be(:organization) { create(:organization) }
  let_it_be(:group) { create(:group, organization: organization) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:other_group) { create(:group, organization: organization) }

  let(:drift_check_trigger) { described_class::TRIGGER }

  subject(:policies) { described_class.new(organization) }

  before do
    stub_policy_platform
  end

  def create_policy(owner: nil, **attributes)
    policy_platform_client(organization).create_policy(
      { display_name: "Policy #{SecureRandom.hex(4)}", trigger_key: drift_check_trigger,
        owner_namespace_id: owner&.id, **attributes }
    )
  end

  describe '#find' do
    it 'reads the active drift-check policies with the given ids' do
      policy = create_policy(owner: group)
      disabled = create_policy(owner: group, lifecycle_state: 'disabled')
      on_another_trigger = create_policy(owner: group, trigger_key: 'project.after_create')

      expect(policies.find([policy.id, policy.id, disabled.id, on_another_trigger.id, SecureRandom.uuid]))
        .to contain_exactly(have_attributes(name: policy.name))
    end

    it 'finds nothing for the id of a store policy, and does not ask policy-platform', :aggregate_failures do
      client = stub_policy_platform_client_for(organization)
      allow(client).to receive(:find_policy).and_call_original

      expect(policies.find([1, '42'])).to be_empty
      expect(client).not_to have_received(:find_policy)
    end

    it 'propagates a policy-platform failure' do
      client = stub_policy_platform_client_for(organization)
      allow(client).to receive(:find_policy).and_raise(Govern::PolicyPlatform::Unavailable)

      expect { policies.find([SecureRandom.uuid]) }.to raise_error(Govern::PolicyPlatform::Unavailable)
    end
  end

  describe '#all' do
    it 'lists every active drift-check policy of an organization with one tenant' do
      listed = [create_policy, create_policy(owner: group), create_policy(owner: other_group)]
      create_policy(owner: group, lifecycle_state: 'disabled')
      create_policy(owner: group, trigger_key: 'project.after_create')

      expect(policies.all.map(&:name)).to match_array(listed.map(&:name))
    end

    context 'with an organization that tenants share' do
      using RSpec::Parameterized::TableSyntax

      before do
        allow(Govern::PolicyPlatform).to receive(:shared_organization?).with(organization).and_return(true)
        share_policy_platform_organization!(organization)
        ::NamespaceSetting.find_by!(namespace_id: group.id).update!(policy_store_experiment_enabled: true)
      end

      it 'lists the policies in the subtree of each top-level group that opted in' do
        listed = [create_policy(owner: group), create_policy(owner: subgroup)]
        create_policy(owner: other_group)

        expect(policies.all.map(&:name)).to match_array(listed.map(&:name))
      end

      where(:limit, :error) do
        'MAX_OWNER_SLICES' | Govern::PolicyPlatform::Pager::TooManyOwners
        'MAX_PAGES'        | Govern::PolicyPlatform::Pager::TooManyPages
      end

      with_them do
        it 'leaves out a group that is over the limit of one listing and tracks it', :aggregate_failures do
          stub_const("Govern::PolicyPlatform::Pager::#{limit}", 0)
          create_policy(owner: group)

          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(an_instance_of(error), organization_id: organization.id, root_group_id: group.id)
          expect(policies.all).to be_empty
        end
      end
    end
  end
end
