# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::PolicySet, feature_category: :security_policy_management do
  before do
    stub_feature_flags(policy_store_on_policy_platform: false)
  end

  let_it_be(:organization) { create(:organization) }
  let_it_be(:parent) { create(:group, organization: organization) }
  let_it_be(:group) { create(:group, parent: parent, organization: organization) }
  let_it_be(:project) { create(:project, group: group, organization: organization) }

  let(:trigger) { 'project.after_create' }
  let(:rules) do
    [{ 'type' => 'custom', 'value' => 'package governance', 'rego' => <<~REGO }]
      package governance

      violation contains msg if {
        input.project.settings.request_access_enabled
        msg := "request access must stay off"
      }
    REGO
  end

  def policy(*traits, **attributes)
    defaults = { organization: organization, trigger_type: trigger, rules: rules }

    create(:govern_policy, *traits, defaults.merge(attributes))
  end

  subject(:policies) { described_class.for(project: project, trigger: trigger) }

  it 'shapes each policy the way the engine takes it, with the merged rule program as policy_rego' do
    record = policy(:without_namespace, mode: :enforce, scope_rego: 'package gitlab.scope',
      scope_dimensions: ['compliance_frameworks'],
      actions: [{ 'type' => 'block', 'value' => { 'message' => 'Not allowed' } }],
      violation_details: [{ 'path' => 'project.settings.request_access_enabled', 'expected' => false }])

    expect(policies).to contain_exactly(
      id: record.id,
      name: record.name,
      version: 1,
      trigger_type: trigger,
      organization_id: organization.id,
      namespace_id: nil,
      mode: 'enforce',
      scope_rego: 'package gitlab.scope',
      scope_dimensions: ['compliance_frameworks'],
      policy_rego: Gitlab::PolicyStore::RuleProgramMerger.new(rules).merge,
      rules: rules,
      actions: [{ 'type' => 'block', 'value' => { 'message' => 'Not allowed' } }],
      violation_details: [{ path: 'project.settings.request_access_enabled', expected: false }]
    )
    expect(policies.first[:policy_rego]).to include('request access must stay off')
  end

  it 'passes an unscoped policy with nil scope fields and empty actions through as they are' do
    policy(:without_namespace, scope_rego: nil, scope_dimensions: nil, actions: [])

    expect(policies.first).to include(scope_rego: nil, scope_dimensions: nil, actions: [])
  end

  it 'returns the organization-wide policies and those of the project\'s ancestor groups' do
    organization_wide = policy(:without_namespace)
    from_parent = policy(namespace: parent)
    from_group = policy(namespace: group)
    policy(namespace: create(:group, organization: organization))

    expect(policies.pluck(:id)).to match_array([organization_wide.id, from_parent.id, from_group.id])
    expect(policies.pluck(:namespace_id)).to match_array([nil, parent.id, group.id])
  end

  context 'with the tool call trigger' do
    let(:trigger) { 'ai_agent.before_tool_call' }

    it 'returns only the policies of the project\'s ancestor groups' do
      from_parent = policy(namespace: parent)
      policy(namespace: create(:group, organization: organization))

      expect(policies.pluck(:id)).to eq([from_parent.id])
    end
  end

  it 'leaves out disabled policies, other triggers and other organizations' do
    active = policy(:without_namespace)
    policy(:without_namespace, lifecycle_state: :disabled)
    policy(:without_namespace, trigger_type: 'project.after_transfer')
    policy(:without_namespace, organization: create(:organization))

    expect(policies.pluck(:id)).to eq([active.id])
  end

  it 'returns no policies for a project outside any group when only group policies exist' do
    policy(namespace: group)
    personal = create(:project, organization: organization)

    expect(described_class.for(project: personal, trigger: trigger)).to be_empty
  end

  it 'fails closed when more policies are active than one evaluation covers' do
    stub_const("#{described_class}::EVALUATION_LIMIT", 1)
    policy(:without_namespace)
    policy(:without_namespace)

    expect { policies }.to raise_error(described_class::TooManyPolicies, /more than 1 active/)
  end

  it 'raises InvalidPolicy, naming the policy, when its rules do not merge into a program' do
    # Validation refuses such rules, so this stands for a row written before it did.
    record = policy(:without_namespace)
    record.update_column(:rules, [{ 'type' => 'custom', 'value' => 'package governance' }])

    expect { policies }
      .to raise_error(described_class::InvalidPolicy, "policy #{record.id}: rule 0 has no compiled rego to merge")
  end

  # The engine refuses a policy without a program as a caller error, so the
  # evaluation fails closed rather than reading the policy as allow.
  it 'hands a policy without rules over with no program' do
    policy(:without_namespace, rules: [])

    expect(policies.first).to include(policy_rego: nil)
  end

  describe '.owner_id' do
    it 'reads the namespace of a store policy and the owner namespace of a platform policy', :aggregate_failures do
      store_policy = Gitlab::PolicyStore::Policy.new(id: 1, organization_id: organization.id, name: 'Store',
        trigger_type: trigger, namespace_id: group.id)
      platform_policy = build(:policy_platform_policy, owner_namespace_id: parent.id)

      expect(described_class.owner_id(store_policy)).to eq(group.id)
      expect(described_class.owner_id(platform_policy)).to eq(parent.id)
    end
  end

  describe '.applies?' do
    it 'applies an organization-wide platform policy and one owned by an ancestor, but not one owned elsewhere',
      :aggregate_failures do
      namespace_ids = described_class.namespace_ids(project)

      expect(described_class.applies?(build(:policy_platform_policy), namespace_ids)).to be(true)
      expect(described_class.applies?(build(:policy_platform_policy, owner_namespace_id: parent.id), namespace_ids))
        .to be(true)
      expect(described_class.applies?(build(:policy_platform_policy, owner_namespace_id: non_existing_record_id),
        namespace_ids)).to be(false)
    end
  end
end
