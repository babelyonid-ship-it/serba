# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::PolicySet, feature_category: :security_policy_management do
  include ::Govern::PolicyPlatformHelpers

  let_it_be(:organization) { create(:organization) }
  let_it_be(:parent) { create(:group, organization: organization) }
  let_it_be(:group) { create(:group, parent: parent, organization: organization) }
  let_it_be(:project) { create(:project, group: group, organization: organization) }

  let(:trigger) { 'project.after_create' }
  let(:listed) { [] }
  let(:next_page_token) { nil }
  let(:client) do
    stub_policy_platform_client_for(organization) do |client|
      allow(client).to receive(:list_policies)
        .and_return(Govern::PolicyPlatform::Page.new(items: listed, next_page_token: next_page_token))
    end
  end

  before do
    stub_policy_platform
    client
  end

  def platform_policy(**attributes)
    build(:policy_platform_policy,
      name: Govern::PolicyPlatform.policy_name(organization, SecureRandom.uuid), trigger_key: trigger,
      policy_rego: "package governance\n", **attributes)
  end

  subject(:policies) { described_class.for(project: project, trigger: trigger) }

  it 'lists the active policies of the trigger owned by the organization or the project\'s ancestor groups' do
    policies

    expect(client).to have_received(:list_policies).with(
      owner_namespace_ids: [parent.id, group.id],
      trigger_keys: [trigger],
      lifecycle_states: [Govern::PolicyPlatform::Vocabulary::LIFECYCLE_STATE_ACTIVE],
      page_size: Govern::PolicyPlatform::Limits::MAX_PAGE_SIZE,
      page_token: nil
    )
  end

  context 'with a project outside any group' do
    let_it_be(:personal_project) { create(:project, organization: organization) }

    it "sends the user namespace, so policy-platform lists only the organization's own policies" do
      described_class.for(project: personal_project, trigger: trigger)

      expect(client).to have_received(:list_policies)
        .with(hash_including(owner_namespace_ids: [personal_project.namespace.id]))
    end
  end

  context 'when the listed policies span more than one page' do
    let(:first_page) { [platform_policy] }
    let(:second_page) { [platform_policy(owner_namespace_id: group.id)] }

    before do
      allow(client).to receive(:list_policies).and_return(
        Govern::PolicyPlatform::Page.new(items: first_page, next_page_token: 'page-2'),
        Govern::PolicyPlatform::Page.new(items: second_page, next_page_token: nil)
      )
    end

    it 'reads every page and numbers the policies across them', :aggregate_failures do
      expect(policies.pluck(:policy_id)).to eq([first_page.first.id, second_page.first.id])
      expect(policies.pluck(:id)).to eq([1, 2])
    end
  end

  context 'with listed policies' do
    let(:rules) { [{ 'type' => 'custom', 'value' => 'package governance' }] }
    let(:actions) { [{ 'type' => 'block', 'value' => { 'message' => 'Not allowed' } }] }
    let(:violation_details) { [{ 'path' => 'project.settings.request_access_enabled', 'expected' => false }] }
    let(:organization_wide) do
      platform_policy(mode: 'enforce', scope_rego: 'package gitlab.scope', scope_dimensions: ['compliance_frameworks'],
        rules: rules, actions: actions, violation_details: violation_details)
    end

    let(:from_group) { platform_policy(owner_namespace_id: group.id) }
    let(:listed) { [organization_wide, from_group] }

    it 'shapes each policy the way the engine takes it, numbering them and carrying the platform id' do
      expect(policies).to match([
        {
          id: 1,
          policy_id: organization_wide.id,
          name: organization_wide.display_name,
          version: 1,
          trigger_type: trigger,
          organization_id: organization.id,
          namespace_id: nil,
          mode: 'enforce',
          scope_rego: 'package gitlab.scope',
          scope_dimensions: ['compliance_frameworks'],
          policy_rego: "package governance\n",
          rules: rules,
          actions: actions,
          violation_details: violation_details
        },
        hash_including(id: 2, policy_id: from_group.id, namespace_id: group.id)
      ])
    end
  end

  context 'when policy-platform lists a policy owned outside the project\'s ancestors' do
    let(:from_group) { platform_policy(owner_namespace_id: group.id) }
    let(:listed) { [from_group, platform_policy(owner_namespace_id: non_existing_record_id)] }

    it 'drops it' do
      expect(policies.pluck(:policy_id)).to eq([from_group.id])
    end
  end

  context 'when more policies apply than one evaluation covers' do
    let(:listed) { [platform_policy, platform_policy] }

    before do
      stub_const("#{described_class}::EVALUATION_LIMIT", 1)
    end

    it 'fails closed' do
      expect { policies }.to raise_error(described_class::TooManyPolicies, /more than 1 active/)
    end
  end

  context 'with a policy that has no compiled program' do
    let(:uncompiled) { platform_policy(policy_rego: nil) }
    let(:listed) { [uncompiled] }

    it 'raises InvalidPolicy, naming the policy, so the evaluation fails closed instead of allowing' do
      expect { policies }
        .to raise_error(described_class::InvalidPolicy, "policy #{uncompiled.id} has no compiled program")
    end
  end

  context 'with a trigger policy-platform does not know' do
    let(:trigger) { Gitlab::PolicyStore::Triggers::AI_AGENT_TOOL_CALL_REQUESTED }

    it 'hands over no policy without listing', :aggregate_failures do
      expect(policies).to eq([])
      expect(client).not_to have_received(:list_policies)
    end
  end

  describe '.any?' do
    subject(:any) { described_class.any?(project: project, trigger: trigger) }

    context 'with a policy listed' do
      let(:listed) { [platform_policy] }

      it 'answers true after it asks for one policy', :aggregate_failures do
        expect(any).to be(true)
        expect(client).to have_received(:list_policies).once.with(
          owner_namespace_ids: [parent.id, group.id],
          trigger_keys: [trigger],
          lifecycle_states: [Govern::PolicyPlatform::Vocabulary::LIFECYCLE_STATE_ACTIVE],
          page_size: 1
        )
      end
    end

    context 'with no policy listed' do
      it { is_expected.to be(false) }
    end

    context 'with a trigger policy-platform does not know' do
      let(:trigger) { Gitlab::PolicyStore::Triggers::AI_AGENT_TOOL_CALL_REQUESTED }

      it 'answers false without listing', :aggregate_failures do
        expect(any).to be(false)
        expect(client).not_to have_received(:list_policies)
      end
    end
  end

  it 'propagates a policy-platform failure' do
    allow(client).to receive(:list_policies).and_raise(Govern::PolicyPlatform::Unavailable)

    expect { policies }.to raise_error(Govern::PolicyPlatform::Unavailable)
  end
end
