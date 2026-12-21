# frozen_string_literal: true

require 'spec_helper'

# Each group and batch job carries a deduplication lock, which has to be
# cleared between examples.
RSpec.describe Govern::PolicyEngine::OrganizationSettingsDriftCheckService, :clean_gitlab_redis_queues_metadata,
  feature_category: :security_policy_management do
  include ::Govern::PolicyPlatformHelpers

  let_it_be(:group) { create(:group, organization: create(:organization)) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:other_group) { create(:group, organization: group.organization) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:other_project) { create(:project, group: other_group) }

  # A fresh record per example: the organization caches its settings.
  let(:organization) { ::Organizations::Organization.find(group.organization_id) }
  let(:drift_check_trigger) { Govern::PolicyPlatform::Vocabulary::Triggers::PROJECT_SETTINGS_DRIFT_CHECKED }
  let(:group_worker) { Govern::PolicyEngine::GroupSettingsDriftCheckWorker }
  let(:batch_worker) { Govern::PolicyEngine::ProjectBatchSettingsDriftCheckWorker }
  let(:govern_policy_id) { nil }

  include_context 'with the policy store experiment active'

  before do
    stub_feature_flags(security_policies_v2: true)
    stub_policy_platform
    opt_root_group_into_policy_store!(group)
  end

  def create_policy(owner: nil, **attributes)
    policy_platform_client(organization).create_policy(
      { display_name: "Policy #{SecureRandom.hex(4)}", trigger_key: drift_check_trigger,
        owner_namespace_id: owner&.id, **attributes }
    )
  end

  def create_store_policy(namespace:)
    create(:govern_policy, namespace: namespace, organization: organization, trigger_type: drift_check_trigger,
      mode: :enforce)
  end

  def execute
    described_class.new(organization: organization, govern_policy_id: govern_policy_id).execute
  end

  def enqueued_args(worker)
    worker.jobs.map { |job| job['args'] }
  end

  it 'enqueues one group job per top-level group whose tree holds a platform policy', :aggregate_failures do
    group_policy = create_policy(owner: group)
    subgroup_policy = create_policy(owner: subgroup)
    other_policy = create_policy(owner: other_group)

    expect(execute).to be_success
    expect(enqueued_args(group_worker)).to contain_exactly(
      [organization.id, group.id, match_array([group_policy.id, subgroup_policy.id]), nil],
      [organization.id, other_group.id, [other_policy.id], nil]
    )
    expect(enqueued_args(batch_worker)).to be_empty
  end

  it 'collects a group across policy batches' do
    stub_const("#{described_class}::POLICY_BATCH", 1)
    policies = [create_policy(owner: group), create_policy(owner: group)]

    execute

    expect(enqueued_args(group_worker))
      .to contain_exactly([organization.id, group.id, match_array(policies.map(&:id)), nil])
  end

  it 'starts no job for a policy that only the store holds' do
    create_store_policy(namespace: group)

    execute

    expect(enqueued_args(group_worker)).to be_empty
  end

  it 'skips disabled policies and policies on other triggers' do
    create_policy(owner: group, lifecycle_state: 'disabled')
    create_policy(owner: group, trigger_key: 'project.after_create')

    execute

    expect(enqueued_args(group_worker)).to be_empty
  end

  it 'lets a policy-platform failure fail the run, so that the job is tried again' do
    client = stub_policy_platform_client_for(organization)
    allow(client).to receive(:list_policies).and_raise(Govern::PolicyPlatform::Unavailable)

    expect { execute }.to raise_error(Govern::PolicyPlatform::Unavailable)
  end

  context 'with an organization-wide policy' do
    before do
      opt_organization_into_policy_store!(organization)
    end

    it 'enqueues the project batches itself, each project once, and no group job', :aggregate_failures do
      create_policy(owner: group)
      create_policy

      expect(execute).to be_success
      expect(enqueued_args(batch_worker))
        .to contain_exactly([organization.id, match_array([project.id, other_project.id]), nil])
      expect(enqueued_args(group_worker)).to be_empty
    end
  end

  context 'when the organization opted in without an organization-wide policy' do
    before do
      opt_organization_into_policy_store!(organization)
    end

    it 'enqueues one group job per top-level group and no batch job', :aggregate_failures do
      policy = create_policy(owner: group)

      expect(execute).to be_success
      expect(enqueued_args(group_worker)).to contain_exactly([organization.id, group.id, [policy.id], nil])
      expect(enqueued_args(batch_worker)).to be_empty
    end
  end

  describe 'the targeted check of one policy' do
    let!(:policy) { create_policy(owner: group) }
    let(:govern_policy_id) { policy.id }

    it 'enqueues only that policy, to its own group' do
      create_policy(owner: group)
      create_policy(owner: other_group)

      execute

      expect(enqueued_args(group_worker)).to contain_exactly([organization.id, group.id, [policy.id], policy.id])
    end

    context 'with the id of a store policy' do
      let(:govern_policy_id) { create_store_policy(namespace: group).id }

      it 'finds no policy and ends without an error', :aggregate_failures do
        expect(execute.payload).to eq(failed_policy_ids: [])
        expect(enqueued_args(group_worker)).to be_empty
      end
    end

    context 'when the store serves the policies' do
      before do
        stub_feature_flags(policy_store_on_policy_platform: false)
      end

      it 'finds no policy for a platform id, and does not read the store', :aggregate_failures do
        expect(::Gitlab::PolicyStore).not_to receive(:list)
        expect(execute.payload).to eq(failed_policy_ids: [])
        expect(enqueued_args(group_worker)).to be_empty
      end
    end
  end
end
