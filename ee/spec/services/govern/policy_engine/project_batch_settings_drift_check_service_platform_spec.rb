# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::ProjectBatchSettingsDriftCheckService,
  feature_category: :security_policy_management do
  include ::Govern::PolicyPlatformHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:other_project) { create(:project, group: group) }

  # A fresh record per example: the organization caches its settings.
  let(:organization) { ::Organizations::Organization.find(project.organization_id) }
  let(:drift_check_trigger) { Govern::PolicyPlatform::Vocabulary::Triggers::PROJECT_SETTINGS_DRIFT_CHECKED }
  let(:project_scope) { { 'projects' => { 'including' => [{ 'id' => project.id }] } } }
  let(:policy_store_unavailable) { Govern::PolicyEngine::EvaluationErrorHandling::PolicyStoreUnavailableError }
  let(:policy) { build_policy(mode: 'enforce') }
  let(:other_policy) { build_policy(mode: 'audit') }
  let(:client) { stub_policy_platform_client_for(organization) }
  let(:matched) { false }
  let(:evaluated) { Hash.new { |ids, project_id| ids[project_id] = [] } }
  let(:dispatched) { [] }

  include_context 'with the policy store experiment active'
  include_context 'with a stand-in policy engine'

  before do
    stub_policy_platform
    opt_organization_into_policy_store!(organization)
    allow(client).to receive(:list_policies)
      .and_return(Govern::PolicyPlatform::Page.new(items: [policy, other_policy], next_page_token: nil))
    allow(engine).to receive(:evaluate) do |args|
      evaluated[args[:resource].split('/').last.to_i].concat(args[:policies].pluck(:policy_id))
      { decisions: args[:policies].map { |handed| engine_decision(handed[:id]) }, undecided_policy_ids: [],
        identifier: SecureRandom.uuid }
    end
    allow(Govern::PolicyEngine::LogAuditTrailExecutor).to receive(:new) do |subject:, policy:, **|
      dispatched << [subject.id, policy.id]
      instance_double(Govern::PolicyEngine::LogAuditTrailExecutor, execute: { outcome: :audit_logged })
    end
  end

  def engine_decision(engine_id)
    actions = matched ? [{ action_type: 'log_audit_trail', message: nil, params: {}, gating: false }] : []

    { policy_id: engine_id, matched: matched, actions: actions, reasons: [], error: nil }
  end

  # @note Built, since the fake client cannot store the policy_rego the engine payload requires.
  def build_policy(**attributes)
    build(:policy_platform_policy, name: Govern::PolicyPlatform.policy_name(organization, SecureRandom.uuid),
      trigger_key: drift_check_trigger, policy_scope: project_scope, policy_rego: 'package governance', **attributes)
  end

  def execute(project_ids, govern_policy_id = nil)
    described_class.new(
      organization: organization, project_ids: project_ids, govern_policy_id: govern_policy_id
    ).execute
  end

  def evaluated_policy_ids(for_project = project)
    evaluated[for_project.id]
  end

  context 'when every policy matches' do
    let(:matched) { true }

    it 'evaluates each project once as the organization admin bot, acting on every drift-check policy',
      :aggregate_failures do
      response = execute([project.id, other_project.id])

      expect(response.payload).to eq(failed_project_ids: [], project_count: 2)
      [project, other_project].each do |evaluated_project|
        expect(engine).to have_received(:evaluate).with(hash_including(
          trigger: drift_check_trigger,
          resource: end_with("/projects/#{evaluated_project.id}"),
          principal: "users/#{Users::Internal.in_organization(organization.id).admin_bot.id}"
        )).once
        expect(evaluated_policy_ids(evaluated_project)).to contain_exactly(policy.id, other_policy.id)
      end
      expect(dispatched).to match_array([project.id, other_project.id].product([policy.id, other_policy.id]))
    end

    it 'acts only for the targeted policy while the engine still evaluates every policy', :aggregate_failures do
      execute([project.id], policy.id)

      expect(evaluated_policy_ids).to contain_exactly(policy.id, other_policy.id)
      expect(dispatched).to contain_exactly([project.id, policy.id])
    end
  end

  it 'reads the active drift-check policies of the projects\' groups once for the batch' do
    execute([project.id, other_project.id])

    expect(client).to have_received(:list_policies).with(
      owner_namespace_ids: [group.id],
      trigger_keys: [drift_check_trigger],
      lifecycle_states: [Govern::PolicyPlatform::Vocabulary::LIFECYCLE_STATE_ACTIVE],
      page_size: Govern::PolicyPlatform::Limits::MAX_PAGE_SIZE,
      page_token: nil
    ).once
  end

  it 'logs the evaluation' do
    expect(Gitlab::AppJsonLogger).to receive(:info).with({
      Labkit::Fields::CLASS_NAME => described_class.name,
      'event' => 'govern_scan_evaluation',
      'feature_category' => :security_policy_management,
      'trigger' => drift_check_trigger,
      'govern_policy_id' => policy.id,
      Labkit::Fields::GL_PROJECT_ID => project.id,
      'verdict' => :allow,
      'decisions_count' => 2
    })

    execute([project.id], policy.id)
  end

  it 'skips a project that no opted-in policy applies to', :aggregate_failures do
    ::Organizations::OrganizationSetting.for(organization.id).update!(policy_store_experiment_enabled: false)

    expect(execute([project.id]).payload).to eq(failed_project_ids: [], project_count: 1)
    expect(engine).not_to have_received(:evaluate)
  end

  describe 'failures' do
    it 'fails once for the batch when policy-platform fails, so the job is retried', :aggregate_failures do
      allow(client).to receive(:list_policies).and_raise(Govern::PolicyPlatform::Unavailable, 'platform down')

      expect(Gitlab::ErrorTracking).to receive(:track_exception)
        .with(an_instance_of(Govern::PolicyPlatform::Unavailable), organization_id: organization.id,
          govern_policy_id: nil)
        .once
      expect { execute([project.id, other_project.id]) }.to raise_error(policy_store_unavailable, 'platform down')
      expect(engine).not_to have_received(:evaluate)
    end

    it 'fails once for the batch when the policy-platform token cannot be minted, so the job is retried',
      :aggregate_failures do
      allow(client).to receive(:list_policies).and_raise(Govern::PolicyPlatform::Token::MintFailed, 'mint failed')

      expect(Gitlab::ErrorTracking).to receive(:track_exception)
        .with(an_instance_of(Govern::PolicyPlatform::Token::MintFailed), organization_id: organization.id,
          govern_policy_id: nil)
        .once
      expect { execute([project.id, other_project.id]) }.to raise_error(policy_store_unavailable, 'mint failed')
      expect(engine).not_to have_received(:evaluate)
    end

    it 'tracks a refused read without asking for a retry, since a retry would fail the same way',
      :aggregate_failures do
      allow(client).to receive(:list_policies).and_raise(Govern::PolicyPlatform::PermissionDenied, 'denied')

      expect(Gitlab::ErrorTracking).to receive(:track_exception)
        .with(an_instance_of(Govern::PolicyPlatform::PermissionDenied), organization_id: organization.id,
          govern_policy_id: nil)
        .once
      expect(execute([project.id, other_project.id]).payload).to eq(failed_project_ids: [], project_count: 2)
      expect(engine).not_to have_received(:evaluate)
    end

    it 'lets a database fault during the read through untracked, so the job is retried', :aggregate_failures do
      allow(client).to receive(:list_policies).and_raise(ActiveRecord::Deadlocked, 'deadlock detected')

      expect(Gitlab::ErrorTracking).not_to receive(:track_exception)
      expect { execute([project.id, other_project.id]) }.to raise_error(ActiveRecord::Deadlocked)
      expect(engine).not_to have_received(:evaluate)
    end

    it 'leaves each project undecided without asking the engine when it has too many policies',
      :aggregate_failures do
      stub_const('Govern::PolicyEngine::PolicySet::EVALUATION_LIMIT', 1)

      expect(Gitlab::AppJsonLogger).to receive(:info)
        .with(hash_including('verdict' => :undecidable, 'decisions_count' => 0)).twice
      expect(execute([project.id, other_project.id]).payload).to eq(failed_project_ids: [], project_count: 2)
      expect(engine).not_to have_received(:evaluate)
    end

    it 'does not ask for a retry when reading the policies hits an unexpected error', :aggregate_failures do
      allow(client).to receive(:list_policies).and_raise(NoMethodError, 'undefined method')

      expect(Gitlab::ErrorTracking).to receive(:track_exception).with(an_instance_of(NoMethodError), anything).once
      expect(Gitlab::AppJsonLogger).to receive(:error).with(hash_including(
        'event' => 'govern_drift_check_batch_not_evaluated', 'project_count' => 1
      ))
      expect(execute([project.id]).payload).to eq(failed_project_ids: [], project_count: 1)
    end
  end
end
