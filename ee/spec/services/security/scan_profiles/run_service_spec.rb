# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::ScanProfiles::RunService, feature_category: :security_testing_configuration do
  using RSpec::Parameterized::TableSyntax

  include ExclusiveLeaseHelpers
  include_context 'with bl_security enabled for the instance'

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, :repository, group: group) }
  let_it_be(:user) { create(:user, maintainer_of: project) }

  let(:definition) { ::Ai::Catalog::FoundationalFlow::BlSecurity::Definition }
  let(:flow) { ::Ai::Catalog::FoundationalFlow.bl_security_experimental }
  let(:workflow) { build_stubbed(:duo_workflows_workflow) }
  let(:start_result) { ServiceResponse.success(payload: { workflow: workflow, workload_id: 1 }) }
  let(:start_service) { instance_double(::Ai::DuoWorkflows::CreateAndStartWorkflowService, execute: start_result) }
  let(:real_estimate) { false }

  subject(:result) { described_class.execute(project: project, current_user: user) }

  def stub_estimate
    allow_next_instance_of(Security::ScanProfiles::ScanEstimateService) do |service|
      allow(service).to receive(:execute).and_return(
        Security::ScanProfiles::ScanEstimateService::Estimate.new(
          state: :range, min: 160, max: 370, typical: 290, model: 'claude_sonnet_5_5_vertex', effort: 'low',
          label: 'About 160-370 credits'))
    end
  end

  before do
    stub_licensed_features(security_scan_profiles: true)
    stub_feature_flags(security_scan_profile_run: group)
    allow(definition).to receive(:scan_profiles_enabled_for?).with(project.root_ancestor).and_return(true)
    allow(::Ai::DuoWorkflows::CreateAndStartWorkflowService).to receive(:new).and_return(start_service)
    stub_estimate unless real_estimate
    # A started scan keeps the lease, so a real one would leak from one example into the next.
    stub_exclusive_lease("security_scan_profile_run:#{project.id}", timeout: described_class::LEASE_TTL.to_i)
  end

  context 'when a Business Logic profile is applied' do
    let_it_be(:profile) { create(:security_scan_profile, namespace: group, scan_type: :business_logic) }

    before do
      create(:security_scan_profile_project, project: project, scan_profile: profile)
    end

    it 'starts the flow on the default branch and returns the workflow' do
      expect(result).to be_success
      expect(result.payload[:workflow]).to eq(workflow)
      expect(::Ai::DuoWorkflows::CreateAndStartWorkflowService).to have_received(:new).with(
        container: project,
        current_user: user,
        goal: described_class::GOAL,
        source_branch: project.default_branch,
        workflow_definition: flow
      )
    end

    it 'returns the error of the workflow start' do
      allow(start_service).to receive(:execute)
        .and_return(ServiceResponse.error(message: 'Can not execute workflow', reason: :feature_unavailable))

      expect(::Gitlab::Audit::Auditor).not_to receive(:audit)
      expect(result).to be_error
      expect(result.message).to eq('Can not execute workflow')
    end

    describe 'when the start is refused' do
      where(:reason, :backend_message, :expected) do
        :usage_quota_exceeded | 'Usage quota exceeded' | /no GitLab Credits left.*Add credits/
        :usage_billing_forbidden | 'Usage billing is not available' | /billing is not available.*group owner/
        :concurrent_scan_limit | 'This group already has 20 scans' | /maximum number of Business Logic scans/
        :flow_not_enabled | 'Workflow not enabled for this project' | /Enable the Business Logic Security flow/
        :cannot_create_workflow_pipeline | 'forbidden to access duo workflow' | /Developer role or higher.*Duo/
      end

      with_them do
        it 'says why in plain words and keeps the reason' do
          allow(start_service).to receive(:execute)
            .and_return(ServiceResponse.error(message: backend_message, reason: reason))

          expect(result).to be_error
          expect(result.reason).to eq(reason)
          expect(result.message).to match(expected)
          expect(result.message).not_to eq(backend_message)
        end
      end
    end

    describe 'audit event' do
      subject(:result) { described_class.execute(project: project, current_user: user, estimate: estimate) }

      let(:estimate) { nil }

      before do
        allow(::Gitlab::Audit::Auditor).to receive(:audit)
      end

      it 'records who started which workflow, with the estimated model and effort' do
        result

        expect(::Gitlab::Audit::Auditor).to have_received(:audit).with(
          hash_including(
            name: 'security_scan_profile_run',
            author: user,
            scope: group,
            message: "Started a Business Logic security scan of #{project.full_path} from the scan profile",
            target: workflow,
            additional_details: {
              workflow_id: workflow.id, model: 'claude_sonnet_5_5_vertex', scan_effort: 'low',
              estimate: { state: 'range', min: 160, max: 370, model: 'claude_sonnet_5_5_vertex', effort: 'low' }
            }
          )
        )
      end

      it 'records the event with the fallback model and no estimate when the estimate lookup raises',
        :aggregate_failures do
        allow_next_instance_of(Security::ScanProfiles::ScanEstimateService) do |service|
          allow(service).to receive(:execute).and_raise(StandardError)
        end

        expect(::Gitlab::ErrorTracking).to receive(:track_exception)
          .with(an_instance_of(StandardError), project_id: project.id)

        expect(result).to be_success

        expect(::Gitlab::Audit::Auditor).to have_received(:audit) do |args|
          expect(args[:additional_details]).to include(model: described_class::DEFAULT_MODEL)
          expect(args[:additional_details]).not_to have_key(:estimate)
        end
      end

      it 'records the model from RunService#model and keeps the estimate when the estimate has no model' do
        allow_next_instance_of(Security::ScanProfiles::ScanEstimateService) do |service|
          allow(service).to receive(:execute).and_return(
            Security::ScanProfiles::ScanEstimateService::Estimate.new(
              state: :not_measured, model: nil, effort: 'low', label: 'Not measured'))
        end

        result

        expect(::Gitlab::Audit::Auditor).to have_received(:audit) do |args|
          expect(args[:additional_details]).to include(
            model: described_class::DEFAULT_MODEL, estimate: { state: 'not_measured', effort: 'low' })
        end
      end

      it 'records it on the project when the project has no group' do
        allow(project).to receive(:group).and_return(nil)

        result

        expect(::Gitlab::Audit::Auditor).to have_received(:audit).with(hash_including(scope: project))
      end

      context 'with an estimate and a project effort tier' do
        let(:estimate) { { cost: 12 } }

        before do
          create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: 'high')
        end

        it 'records them' do
          result

          expect(::Gitlab::Audit::Auditor).to have_received(:audit).with(
            hash_including(additional_details: hash_including(estimate: { cost: 12 }, scan_effort: 'high'))
          )
        end
      end

      it 'leaves the effort out when bl_security_experimental is off for the project' do
        stub_feature_flags(bl_security_analyzer: false)

        result

        expect(::Gitlab::Audit::Auditor).to have_received(:audit).with(
          hash_including(additional_details: hash_excluding(:scan_effort))
        )
      end

      it 'reports the error without a workflow id when the started scan has no workflow' do
        allow(start_service).to receive(:execute).and_return(ServiceResponse.success(payload: {}))

        expect(::Gitlab::ErrorTracking).to receive(:track_exception)
          .with(an_instance_of(NoMethodError), project_id: project.id, workflow_id: nil)

        expect(result).to be_success
      end

      it 'still returns the started workflow, and reports the error, when auditing fails' do
        allow(::Gitlab::Audit::Auditor).to receive(:audit).and_raise(StandardError)

        expect(::Gitlab::ErrorTracking).to receive(:track_exception)
          .with(an_instance_of(StandardError), project_id: project.id, workflow_id: workflow.id)

        expect(result).to be_success
        expect(result.payload[:workflow]).to eq(workflow)
      end

      context 'with the real estimate service' do
        let(:real_estimate) { true }
        let(:parser) { instance_double(Gitlab::Ai::ModelSelection::ModelDefinitionResponseParser) }

        before do
          allow(Ai::ModelSelection::ModelDefinitions).to receive(:fetch)
            .and_return(instance_double(Ai::ModelSelection::ModelDefinitions, parser: parser))
          allow(parser).to receive(:default_model_ref_for_feature).with(:bl_security)
            .and_return('claude_sonnet_5_5_vertex')
        end

        it 'records the measured range with the model it was computed for' do
          result

          expect(::Gitlab::Audit::Auditor).to have_received(:audit).with(
            hash_including(additional_details: hash_including(
              model: 'claude_sonnet_5_5_vertex',
              estimate: hash_including(state: 'range', min: 10, max: 31, model: 'claude_sonnet_5_5_vertex',
                effort: 'low')
            ))
          )
        end

        it 'records an unmeasured effort without a range' do
          create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: 'high')

          result

          expect(::Gitlab::Audit::Auditor).to have_received(:audit).with(
            hash_including(additional_details: hash_including(
              estimate: { state: 'not_measured', model: 'claude_sonnet_5_5_vertex', effort: 'high' }
            ))
          )
        end
      end

      context 'when the group pins a model for the flow' do
        let(:real_estimate) { true }

        before do
          stub_saas_features(gitlab_com_subscriptions: true)
          allow(Ai::ModelSelection::ModelDefinitions).to receive(:fetch)
            .and_return(instance_double(Ai::ModelSelection::ModelDefinitions, parser: nil))
          create(:ai_namespace_feature_setting, namespace: group, feature: :bl_security,
            offered_model_ref: 'claude_sonnet_4_20250514', model_definitions: {
              'models' => [{ 'name' => 'Claude Sonnet 4.0', 'identifier' => 'claude_sonnet_4_20250514' }],
              'unit_primitives' => [{
                'feature_setting' => 'bl_security', 'default_model' => 'claude_sonnet_4_20250514',
                'selectable_models' => %w[claude_sonnet_4_20250514], 'beta_models' => [], 'unit_primitives' => []
              }]
            })
        end

        it 'records the pinned model' do
          result

          expect(::Gitlab::Audit::Auditor).to have_received(:audit).with(
            hash_including(additional_details: hash_including(
              model: 'claude_sonnet_4_20250514',
              estimate: hash_including(state: 'not_measured', model: 'claude_sonnet_4_20250514')
            ))
          )
        end
      end
    end

    describe 'audit event persistence' do
      let(:workflow) { create(:duo_workflows_workflow, project: project, user: user) }

      it 'stores one audit event in the top-level group audit log' do
        expect { result }.to change { AuditEvents::GroupAuditEvent.by_group(group.id).count }.by(1)
          .and not_change { AuditEvents::ProjectAuditEvent.by_project(project.id).count }
      end
    end

    describe 'lease', :clean_gitlab_redis_shared_state do
      let(:lease_key) { "security_scan_profile_run:#{project.id}" }

      before do
        # The shared stub stands in for a lease that never blocks; these examples need the real one.
        allow(::Gitlab::ExclusiveLease).to receive(:new).and_call_original
      end

      it 'lets a retry through after a failed start' do
        allow(start_service).to receive(:execute)
          .and_return(ServiceResponse.error(message: 'Can not execute workflow', reason: :feature_unavailable))

        expect(described_class.execute(project: project, current_user: user).reason).to eq(:feature_unavailable)

        allow(start_service).to receive(:execute).and_return(start_result)
        expect(described_class.execute(project: project, current_user: user)).to be_success
      end

      it 'raises without releasing a lease it never obtained' do
        allow(definition).to receive(:scan_profiles_enabled_for?).with(project.root_ancestor).and_raise(StandardError)

        expect(::Gitlab::ExclusiveLease).not_to receive(:cancel)
        expect { result }.to raise_error(StandardError)
      end

      it 'releases the lease when the start raises' do
        allow(start_service).to receive(:execute).and_raise(StandardError)

        expect { result }.to raise_error(StandardError)
        expect(::Gitlab::ExclusiveLease.new(lease_key, timeout: 1).try_obtain).to be_truthy
      end

      it 'holds the lease after a started scan' do
        expect(result).to be_success

        expect(described_class.execute(project: project, current_user: user).reason).to eq(:already_running)
      end
    end

    it 'refuses a second start while the lease is held' do
      stub_exclusive_lease_taken("security_scan_profile_run:#{project.id}")

      expect(result).to be_error
      expect(result.reason).to eq(:already_running)
      expect(start_service).not_to have_received(:execute)
    end

    it 'refuses when the feature flag is off' do
      stub_feature_flags(security_scan_profile_run: false)

      expect(result.reason).to eq(:feature_disabled)
      expect(start_service).not_to have_received(:execute)
    end

    it 'refuses when the flow is not enabled for the project' do
      allow(definition).to receive(:scan_profiles_enabled_for?).with(project.root_ancestor).and_return(false)

      expect(result.reason).to eq(:flow_not_enabled)
      expect(start_service).not_to have_received(:execute)
    end

    context 'when the project has no default branch' do
      let_it_be(:empty_project) { create(:project, group: group) }

      subject(:result) { described_class.execute(project: empty_project, current_user: user) }

      before do
        allow(definition).to receive(:scan_profiles_enabled_for?).with(empty_project.root_ancestor).and_return(true)
        create(:security_scan_profile_project, project: empty_project, scan_profile: profile)
      end

      it 'refuses to start' do
        expect(result.reason).to eq(:no_default_branch)
        expect(start_service).not_to have_received(:execute)
      end
    end
  end

  context 'when no Business Logic profile is applied' do
    it 'refuses to start' do
      expect(result).to be_error
      expect(result.reason).to eq(:no_profile)
      expect(start_service).not_to have_received(:execute)
    end
  end
end
