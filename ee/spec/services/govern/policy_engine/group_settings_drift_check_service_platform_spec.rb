# frozen_string_literal: true

require 'spec_helper'

# Each batch job carries a deduplication lock, which has to be cleared
# between examples.
RSpec.describe Govern::PolicyEngine::GroupSettingsDriftCheckService, :clean_gitlab_redis_queues_metadata,
  feature_category: :security_policy_management do
  include ::Govern::PolicyPlatformHelpers

  let_it_be(:organization) { create(:organization) }
  let_it_be(:group) { create(:group, organization: organization) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:subgroup_project) { create(:project, group: subgroup) }

  let(:drift_check_trigger) { Govern::PolicyPlatform::Vocabulary::Triggers::PROJECT_SETTINGS_DRIFT_CHECKED }
  let(:batch_worker) { Govern::PolicyEngine::ProjectBatchSettingsDriftCheckWorker }

  include_context 'with the policy store experiment active'

  before do
    stub_policy_platform
    opt_root_group_into_policy_store!(group)
  end

  def create_policy(owner:, **attributes)
    policy_platform_client(organization).create_policy(
      { display_name: "Policy #{SecureRandom.hex(4)}", trigger_key: drift_check_trigger,
        owner_namespace_id: owner.id, **attributes }
    )
  end

  def execute(policy_ids)
    described_class.new(organization: organization, policy_ids: policy_ids).execute
  end

  def enqueued_args
    batch_worker.jobs.map { |job| job['args'] }
  end

  it 'enqueues the projects of the given platform policies once', :aggregate_failures do
    policy = create_policy(owner: group)
    other_policy = create_policy(owner: subgroup)

    expect(execute([policy.id, other_policy.id]).payload)
      .to eq(failed_policy_ids: [], attempted_count: 2, last_error: nil)
    expect(enqueued_args).to contain_exactly([organization.id, match_array([project.id, subgroup_project.id]), nil])
  end

  it 'leaves out a policy that is disabled or on another trigger, and an unknown id' do
    disabled = create_policy(owner: group, lifecycle_state: 'disabled')
    on_another_trigger = create_policy(owner: group, trigger_key: 'project.after_create')

    execute([disabled.id, on_another_trigger.id, SecureRandom.uuid])

    expect(enqueued_args).to be_empty
  end

  it 'finds no policy for the ids of store policies, and ends without an error', :aggregate_failures do
    store_policy = create(:govern_policy, namespace: group, organization: organization,
      trigger_type: drift_check_trigger, mode: :enforce)

    expect(execute([store_policy.id]).payload).to eq(failed_policy_ids: [], attempted_count: 0, last_error: nil)
    expect(enqueued_args).to be_empty
  end

  it 'lets a policy-platform failure fail the run, so that the job is tried again' do
    client = stub_policy_platform_client_for(organization)
    allow(client).to receive(:find_policy).and_raise(Govern::PolicyPlatform::Unavailable)

    expect { execute([SecureRandom.uuid]) }.to raise_error(Govern::PolicyPlatform::Unavailable)
  end

  context 'when the store serves the policies' do
    before do
      stub_feature_flags(policy_store_on_policy_platform: false)
    end

    it 'finds no policy for the ids of platform policies, and does not read the store', :aggregate_failures do
      policy = create_policy(owner: group)

      expect(::Gitlab::PolicyStore).not_to receive(:list)
      expect(execute([policy.id, '1-not-a-number']).payload)
        .to eq(failed_policy_ids: [], attempted_count: 0, last_error: nil)
      expect(enqueued_args).to be_empty
    end
  end
end
