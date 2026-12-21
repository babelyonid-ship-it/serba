# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::SettingsChangeGate, feature_category: :security_policy_management do
  let_it_be(:group) do
    create(:group).tap { |group| group.namespace_settings.update!(policy_store_experiment_enabled: true) }
  end

  let_it_be(:project) { create(:project, :request_access_disabled, group: group) }
  let_it_be(:actor) { create(:user) }

  let(:organization) { project.organization }
  let(:policy_mode) { 'enforce' }
  let(:policy) { platform_policy(display_name: 'Baseline') }

  let(:params) { { request_access_enabled: '1' } }

  subject(:gate) { described_class.for_project(project: project, actor: actor, params: params) }

  before do
    stub_application_setting(policy_store_experiment_enabled: true)
    stub_licensed_features(security_orchestration_policies: true)
    stub_feature_flags(security_policies_v2: true)
    allow(::Govern::PolicyPlatform).to receive(:enabled?).and_return(true)
  end

  def platform_policy(**attributes)
    build(:policy_platform_policy,
      name: Govern::PolicyPlatform.policy_name(organization, SecureRandom.uuid),
      trigger_key: 'project.before_settings_update', mode: policy_mode, policy_rego: 'package governance',
      rules: [{ 'type' => 'setting_validation',
                'value' => { 'setting' => 'request_access_enabled', 'value' => false } }],
      **attributes)
  end

  # @note Keyed by position, as the evaluation service hands the listed policies over.
  def decided(*platform_policies)
    Govern::PolicyEngine::PolicySet.payloads(platform_policies, organization_id: organization.id)
      .to_h do |source|
        [source[:id], Govern::PolicyEngine::DecidedPolicy.from_decision({}, source: source,
          trigger_type: 'project.before_settings_update')]
      end
  end

  def result_with(decisions:, policies: decided(policy))
    Govern::PolicyEngine::EvaluateService::Result.new(
      verdict: :allow, decisions: decisions, identifier: 'x', error: nil, policies: policies)
  end

  def violating_decision(position: 1, reasons: nil, message: nil)
    details = { 'path' => 'project.settings.request_access_enabled', 'expected' => false, 'actual' => true }

    {
      policy_id: position,
      matched: true,
      error: nil,
      actions: [{ action_type: 'block', message: message, params: {}, gating: false }],
      reasons: reasons || [{ message: 'violation', details: details }]
    }
  end

  def stub_evaluation(result, subject: project)
    service = instance_double(Govern::PolicyEngine::EvaluateService, execute: result)
    allow(Govern::PolicyEngine::EvaluateService).to receive(:new)
      .with(hash_including(subject: subject, trigger: 'project.before_settings_update'))
      .and_return(service)
  end

  it 'refuses a write, naming the platform policy by its UUID and display name', :aggregate_failures do
    stub_evaluation(result_with(decisions: [violating_decision]))

    verdict = gate.execute

    expect(verdict.refusals.sole).to include(
      policy: have_attributes(id: policy.id), settings: ['request_access_enabled'], authored_message: nil)
    expect(verdict.refusal_message).to eq("The setting request_access_enabled is locked by the policy 'Baseline'.")
  end

  it 'attributes each decision to the policy at its position' do
    other = platform_policy(display_name: 'Second')
    stub_evaluation(result_with(
      decisions: [violating_decision(position: 2), violating_decision(position: 1)],
      policies: decided(policy, other)))

    expect(gate.execute.refusals.map { |refusal| refusal[:policy].id }).to eq([other.id, policy.id])
  end

  it 'ignores a decision naming a position the result does not carry', :aggregate_failures do
    stub_evaluation(result_with(decisions: [violating_decision(position: 2)]))

    verdict = gate.execute

    expect(verdict.refusals).to be_empty
    expect(verdict.warnings).to be_empty
  end

  context 'with a warn-mode policy' do
    let(:policy_mode) { 'warn' }

    it 'passes the write through, naming the platform policy', :aggregate_failures do
      stub_evaluation(result_with(decisions: [violating_decision]))

      verdict = gate.execute

      expect(verdict.refusals).to be_empty
      expect(verdict.warnings.sole).to include(policy: have_attributes(id: policy.id), would_block: true)
    end
  end

  context 'when a reason names no path and policy-platform derived no violation details for the policy' do
    let(:params) { { request_access_enabled: '1', only_allow_merge_if_pipeline_succeeds: '1' } }

    it 'refuses the whole write and logs the policy by its UUID', :aggregate_failures do
      allow(Gitlab::AppJsonLogger).to receive(:info)
      stub_evaluation(result_with(decisions: [
        violating_decision(reasons: [{ message: 'custom rule violated', details: nil }])
      ]))

      verdict = gate.execute

      expect(verdict.refusals.sole[:settings])
        .to match_array(%w[request_access_enabled only_allow_merge_if_pipeline_succeeds])
      expect(Gitlab::AppJsonLogger).to have_received(:info).with(a_hash_including(
        event: 'govern_gate_refused', policies: [policy.id], unknown_violation_details: [policy.id]))
    end
  end

  context 'when the policy constrains no project setting' do
    let(:policy) do
      platform_policy(display_name: 'Baseline',
        violation_details: [{ 'path' => 'project.archived', 'expected' => false }])
    end

    it 'logs the dropped decision under the policy UUID' do
      allow(Gitlab::AppJsonLogger).to receive(:info)
      stub_evaluation(result_with(decisions: [
        violating_decision(reasons: [{ message: 'custom rule violated', details: nil }])
      ]))

      gate.execute

      expect(Gitlab::AppJsonLogger).to have_received(:info)
        .with(a_hash_including(event: 'govern_gate_unattributed', policy_id: policy.id))
    end
  end
end
