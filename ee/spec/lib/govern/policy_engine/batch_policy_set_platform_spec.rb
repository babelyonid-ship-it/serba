# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::BatchPolicySet, feature_category: :security_policy_management do
  include ::Govern::PolicyPlatformHelpers

  let_it_be(:group_organization) { create(:organization) }
  let_it_be(:parent) { create(:group, organization: group_organization) }
  let_it_be(:group) { create(:group, parent: parent, organization: group_organization) }
  let_it_be(:other_group) { create(:group, organization: group_organization) }
  let_it_be(:project) { create(:project, group: group, organization: group_organization) }
  let_it_be(:other_project) { create(:project, group: other_group, organization: group_organization) }

  # A fresh record per example: the organization caches its settings.
  let(:organization) { ::Organizations::Organization.find(group_organization.id) }
  let(:trigger) { 'project.scheduled_settings_drift_check' }

  subject(:policy_set) { described_class.new(organization: organization, projects: [project, other_project]) }

  include_context 'with the policy store experiment active'

  before do
    stub_policy_platform
    opt_organization_into_policy_store!(organization)
    opt_root_group_into_policy_store!(parent)
    opt_root_group_into_policy_store!(other_group)
  end

  # @note The fake client compiles nothing, so the program is set on the stored message.
  def policy(owner: nil, compiled: true, **attributes)
    created = policy_platform_client(organization).create_policy(
      { display_name: SecureRandom.hex(8), trigger_key: trigger, owner_namespace_id: owner&.id }.merge(attributes))
    policy_platform_store.policies[created.name].policy_rego = "package governance\n" if compiled

    created
  end

  def ids_for(subject_project)
    policy_set.for(project: subject_project, trigger: trigger).pluck(:policy_id)
  end

  def position_of(platform_policy, subject_project)
    policy_set.for(project: subject_project, trigger: trigger)
      .find { |payload| payload[:policy_id] == platform_policy.id }[:id]
  end

  it 'gives each project the same set PolicySet reads for it, reading policy-platform once', :aggregate_failures do
    policy
    policy(owner: parent)
    policy(owner: group)
    policy(owner: other_group)
    policy(owner: create(:group, organization: organization))
    policy(lifecycle_state: 'disabled')
    policy(trigger_key: 'project.after_transfer')

    expected = [project, other_project].index_with do |subject_project|
      Govern::PolicyEngine::PolicySet.for(project: subject_project, trigger: trigger)
    end

    client = stub_policy_platform_client_for(organization)
    expect(client).to receive(:list_policies).once.and_call_original

    expected.each do |subject_project, policies|
      expect(policy_set.for(project: subject_project, trigger: trigger)).to match_array(policies)
    end
  end

  it "numbers a shared policy by its position in each project's own set", :aggregate_failures do
    policy(owner: group)
    shared = policy

    client = stub_policy_platform_client_for(organization)
    allow(client).to receive(:list_policies).and_call_original

    expect(position_of(shared, project)).to eq(2)
    expect(position_of(shared, other_project)).to eq(1)
    expect(client).to have_received(:list_policies)
      .with(hash_including(owner_namespace_ids: match_array([parent.id, group.id, other_group.id]))).once
  end

  it 'leaves out the policies of a container that has not opted in', :aggregate_failures do
    ::Organizations::OrganizationSetting.for(organization.id).update!(policy_store_experiment_enabled: false)
    ::NamespaceSetting.find_by!(namespace_id: other_group.id).update!(policy_store_experiment_enabled: false)
    policy
    policy(owner: other_group)
    from_subgroup = policy(owner: group)

    expect(ids_for(project)).to eq([from_subgroup.id])
    expect(ids_for(other_project)).to be_empty
    expect(policy_set.applies_to?(project: project, trigger: trigger)).to be(true)
    expect(policy_set.applies_to?(project: other_project, trigger: trigger)).to be(false)
  end

  it 'reads every page, and fails closed only for the project over the evaluation limit', :aggregate_failures do
    stub_const('Govern::PolicyPlatform::Limits::MAX_PAGE_SIZE', 1)
    stub_const('Govern::PolicyEngine::PolicySet::EVALUATION_LIMIT', 1)
    policy(owner: group)
    policy(owner: parent)
    from_other_group = policy(owner: other_group)

    expect { ids_for(project) }
      .to raise_error(Govern::PolicyEngine::PolicySet::TooManyPolicies, /more than 1 active/)
    expect(ids_for(other_project)).to eq([from_other_group.id])
  end

  it 'reads the owners in slices and keeps a policy every slice lists once', :aggregate_failures do
    stub_const('Govern::PolicyPlatform::Limits::MAX_OWNER_NAMESPACE_IDS', 1)
    organization_wide = policy
    from_group = policy(owner: group)

    client = stub_policy_platform_client_for(organization)
    expect(client).to receive(:list_policies).exactly(3).times.and_call_original

    expect(ids_for(project)).to contain_exactly(organization_wide.id, from_group.id)
    expect(ids_for(other_project)).to eq([organization_wide.id])
  end

  it 'raises for a policy that has no compiled program only for the projects it applies to', :aggregate_failures do
    policy(owner: group, compiled: false)
    from_other_group = policy(owner: other_group)

    expect { ids_for(project) }
      .to raise_error(Govern::PolicyEngine::PolicySet::InvalidPolicy, /no compiled program/)
    expect(ids_for(other_project)).to eq([from_other_group.id])
  end

  it 'keeps policy-platform as the source when the flag changes after the set is built' do
    from_group = policy(owner: group)
    policy_set
    stub_feature_flags(policy_store_on_policy_platform: false)

    expect(ids_for(project)).to eq([from_group.id])
  end

  context 'when policy-platform fails' do
    before do
      stub_policy_platform_client_for(organization) do |client|
        allow(client).to receive(:list_policies).and_raise(Govern::PolicyPlatform::Unavailable)
      end
    end

    it 'raises on load, and counts every project as applying so its evaluation reports it', :aggregate_failures do
      expect { policy_set.load_policies(trigger) }.to raise_error(Govern::PolicyPlatform::Unavailable)
      expect(policy_set.applies_to?(project: other_project, trigger: trigger)).to be(true)
    end
  end
end
