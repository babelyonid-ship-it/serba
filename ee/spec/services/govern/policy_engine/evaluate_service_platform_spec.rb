# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::EvaluateService, feature_category: :security_policy_management do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:actor) { create(:user) }

  let(:organization) { project.organization }
  let(:policy) { platform_policy }
  let(:policies) { [policy] }

  let(:engine) { instance_double(Gitlab::Glaz::GovernPolicyEngine) }
  let(:client) { instance_double(Govern::PolicyPlatform::Client) }
  let(:identifier) { SecureRandom.uuid }
  let(:trigger) { 'project.after_create' }
  let(:response) { response_with(decisions: []) }

  subject(:service) { described_class.new(subject: project, actor: actor, trigger: trigger) }

  before do
    allow(Gitlab::Glaz).to receive(:govern_policy_engine).and_return(engine)
    allow(engine).to receive(:evaluate).and_return(response)
    allow(Govern::PolicyPlatform).to receive(:client).and_return(client)
    allow(client).to receive(:list_policies)
      .and_return(Govern::PolicyPlatform::Page.new(items: policies, next_page_token: nil))
  end

  def stub_converge(outcome)
    executor = instance_double(Govern::PolicyEngine::ConvergeProjectSettingExecutor,
      execute: { outcome: outcome, note: 'done' })
    allow(Govern::PolicyEngine::ConvergeProjectSettingExecutor).to receive(:new).and_return(executor)
    executor
  end

  def platform_policy(**attributes)
    build(:policy_platform_policy,
      name: Govern::PolicyPlatform.policy_name(organization, SecureRandom.uuid),
      trigger_key: trigger, mode: 'enforce', policy_rego: 'package governance', **attributes)
  end

  # @note The engine answers with the policy's position in the set it was handed.
  def engine_id(platform_policy)
    policies.index(platform_policy) + 1
  end

  def decision(overrides = {})
    {
      policy_id: engine_id(policy),
      matched: true,
      actions: [{ action_type: 'set_setting', message: nil, params: { 'notify_owner' => false }, gating: false }],
      reasons: [{ message: 'drift', details: { 'path' => 'project.settings.request_access_enabled',
                                               'expected' => false,
                                               'actual' => true } }],
      error: nil,
      mode: policy.mode,
      violation_details: [{ path: 'project.settings.request_access_enabled', expected: false }]
    }.merge(overrides)
  end

  def response_with(decisions:, undecided: [])
    { decisions: decisions, undecided_policy_ids: undecided, identifier: identifier }
  end

  describe 'records' do
    let(:response) { response_with(decisions: [decision(actions: [])]) }

    it 'writes no evaluation or enforcement record, which reference a store policy', :aggregate_failures do
      expect(Gitlab::PolicyStore).not_to receive(:record_evaluation)
      expect(Govern::PolicyEnforcement).not_to receive(:upsert)

      result = service.execute

      expect(result.decisions).to contain_exactly(a_hash_including(matched: true))
      expect(result.policies.keys).to eq([engine_id(policy)])
    end
  end

  it 'refuses the AI agent trigger, which policy-platform does not list' do
    expect { described_class.new(subject: project, actor: actor, trigger: 'ai_agent.before_tool_call') }
      .to raise_error(ArgumentError, /unknown trigger/)
  end

  describe 'the policy read' do
    context 'when a policy has no compiled program to hand over' do
      let(:policy) { platform_policy(policy_rego: nil) }

      it 'fails closed rather than evaluating the rest', :aggregate_failures do
        expect(::Gitlab::ErrorTracking).to receive(:track_exception)
          .with(an_instance_of(Govern::PolicyEngine::PolicySet::InvalidPolicy), anything)

        result = service.execute

        expect(result.verdict).to eq(:undecidable)
        expect(result.error).to include('no compiled program')
        expect(result.error_kind).to eq(:invalid_input)
        expect(engine).not_to have_received(:evaluate)
      end
    end

    context 'when policy-platform cannot be reached or the token for it cannot be minted' do
      where(:error_class) do
        [
          Govern::PolicyPlatform::Unavailable,
          Govern::PolicyPlatform::Token::MintFailed
        ]
      end

      with_them do
        before do
          allow(client).to receive(:list_policies).and_raise(error_class, 'store unreachable')
        end

        it 'fails closed as a policy store error, apart from invalid input', :aggregate_failures do
          expect(::Gitlab::ErrorTracking).to receive(:track_exception)
            .with(an_instance_of(error_class), a_hash_including(subject_id: project.id))

          result = service.execute

          expect(result.verdict).to eq(:undecidable)
          expect(result.error).to eq('store unreachable')
          expect(result.error_kind).to eq(:policy_store_error)
          expect(engine).not_to have_received(:evaluate)
        end
      end
    end

    context 'when policy-platform refuses the read' do
      before do
        allow(client).to receive(:list_policies)
          .and_raise(Govern::PolicyPlatform::PermissionDenied, 'permission denied')
      end

      it 'fails closed as invalid input, which a retry would not fix', :aggregate_failures do
        expect(::Gitlab::ErrorTracking).to receive(:track_exception)
          .with(an_instance_of(Govern::PolicyPlatform::PermissionDenied), a_hash_including(subject_id: project.id))

        result = service.execute

        expect(result.verdict).to eq(:undecidable)
        expect(result.error_kind).to eq(:invalid_input)
        expect(engine).not_to have_received(:evaluate)
      end
    end

    context 'when policy-platform fails in a way a retry would not fix' do
      where(:error_class) do
        [
          Govern::PolicyPlatform::ValidationError,
          Govern::PolicyPlatform::NotConfigured,
          Govern::PolicyPlatform::EngineError,
          Govern::PolicyPlatform::Token::Refused
        ]
      end

      with_them do
        before do
          allow(client).to receive(:list_policies).and_raise(error_class, 'refused')
        end

        it 'fails closed as invalid input without a decision', :aggregate_failures do
          result = service.execute

          expect(result.verdict).to eq(:undecidable)
          expect(result.error).to eq('refused')
          expect(result.error_kind).to eq(:invalid_input)
          expect(result.decisions).to be_empty
          expect(engine).not_to have_received(:evaluate)
        end
      end
    end
  end

  context 'when a policy matches in enforce mode' do
    let(:response) { response_with(decisions: [decision]) }

    it 'keys the policy by its position and logs the dispatch under its UUID', :aggregate_failures do
      allow(Gitlab::AppJsonLogger).to receive(:info)
      stub_converge(:converged)

      result = service.execute

      expect(result.policies.keys).to eq([engine_id(policy)])
      expect(result.policies[engine_id(policy)]).to have_attributes(id: policy.id, name: policy.display_name)
      expect(Gitlab::AppJsonLogger).to have_received(:info).with(a_hash_including(
        event: 'govern_action_dispatched', policy_id: policy.id, outcome: :converged
      ))
    end
  end

  context 'when a decision names a position outside the evaluated set' do
    let(:response) { response_with(decisions: [decision(policy_id: policies.size + 1), decision]) }

    it 'reports it and still enforces the known one', :aggregate_failures do
      allow(Gitlab::AppJsonLogger).to receive(:info)
      executor = stub_converge(:converged)

      result = service.execute

      expect(executor).to have_received(:execute).once
      expect(result.policies.keys).to eq([engine_id(policy)])
      expect(Gitlab::AppJsonLogger).to have_received(:info)
        .with(a_hash_including(event: 'govern_unknown_policy', engine_policy_position: policies.size + 1))
    end
  end

  context 'when the policies come from the set handed to the engine' do
    let(:policy) { platform_policy(version: 4, owner_namespace_id: group.id) }
    let(:response) { response_with(decisions: [decision]) }

    it 'lists the policies once and takes the version and namespace from that read', :aggregate_failures do
      result = service.execute

      expect(client).to have_received(:list_policies).once
      expect(result.policies[engine_id(policy)]).to have_attributes(version: 4, namespace_id: group.id)
    end
  end

  context 'when two enforce policies demand different values for one setting' do
    def details_for(expected)
      [{ 'path' => 'project.settings.request_access_enabled', 'expected' => expected }]
    end

    let(:policy) { platform_policy(actions: [{ 'type' => 'set_setting' }], violation_details: details_for(false)) }
    let(:other_policy) { platform_policy(actions: [{ 'type' => 'set_setting' }], violation_details: details_for(true)) }
    let(:policies) { [policy, other_policy] }

    let(:response) do
      response_with(decisions: [
        decision,
        decision(policy_id: engine_id(other_policy), matched: false, actions: [], reasons: [],
          violation_details: details_for(true).map(&:symbolize_keys))
      ])
    end

    it 'names each conflicting policy by its UUID in the log and the audits', :aggregate_failures do
      allow(Gitlab::AppJsonLogger).to receive(:info)
      allow(Govern::PolicyEngine::ConvergeProjectSettingExecutor).to receive(:new).and_call_original
      audited = []
      allow(::Gitlab::Audit::Auditor).to receive(:audit) do |context|
        next unless context[:name] == Govern::PolicyEngine::ConflictAuditService::EVENT_NAME

        audited << context[:additional_details][:govern_policy_id]
      end

      service.execute

      expect(Gitlab::AppJsonLogger).to have_received(:info).with(a_hash_including(
        event: 'govern_policy_conflict',
        conflicts: match_array([
          { setting: 'request_access_enabled', policy_id: policy.id, expected: 'false' },
          { setting: 'request_access_enabled', policy_id: other_policy.id, expected: 'true' }
        ])
      ))
      expect(audited).to contain_exactly(policy.id, other_policy.id)
    end
  end
end
