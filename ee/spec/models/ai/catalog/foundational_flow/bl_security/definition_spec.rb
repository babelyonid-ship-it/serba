# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::FoundationalFlow::BlSecurity::Definition, feature_category: :duo_agent_platform do
  include ProjectForksHelper
  using RSpec::Parameterized::TableSyntax

  subject(:flow) { Ai::Catalog::FoundationalFlow.bl_security_experimental }

  it_behaves_like 'flow with additional context resolver',
    resolver: Ai::Catalog::FoundationalFlow::BlSecurity::Context

  it 'is a beta feature' do
    expect(flow.feature_maturity).to eq('beta')
  end

  it 'is gated by the bl_security_analyzer feature flag' do
    expect(flow.feature_flag).to eq('bl_security_analyzer')
  end

  it 'runs only on GitLab-hosted runners' do
    expect(flow.gitlab_hosted_runner_only).to be(true)
  end

  it 'posts its findings as internal notes' do
    expect(flow.force_internal_findings).to be(true)
  end

  it 'uses the bl_security AI feature' do
    expect(flow.ai_feature).to eq('bl_security')
  end

  it 'is available on GitLab.com, Self-Managed, and Dedicated' do
    expect(flow.available_on).to eq(%i[gitlab_com self_managed dedicated])
  end

  describe 'availability for a group' do
    let(:group) { build_stubbed(:group) }

    before do
      allow(group).to receive(:licensed_feature_available?).with(:ai_features).and_return(true)
    end

    context 'on GitLab.com', :saas_gitlab_com_subscriptions do
      before do
        allow(group).to receive(:experiment_features_enabled).and_return(true)
      end

      it 'is available with the bl_security_analyzer flag on' do
        stub_feature_flags(bl_security_analyzer: true)

        expect(flow.available_for?(group)).to be(true)
      end

      it 'is not available with the bl_security_analyzer flag off, even with the instance beta setting on' do
        stub_feature_flags(bl_security_analyzer: false)
        stub_application_setting(instance_level_ai_beta_features_enabled: true)

        expect(flow.available_for?(group)).to be(false)
      end
    end

    context 'on GitLab Dedicated', :dedicated do
      before do
        stub_saas_features(gitlab_com_subscriptions: false)
      end

      it 'is available with the bl_security_analyzer flag on, without asking GitLab to enable the instance' do
        stub_feature_flags(bl_security_analyzer: true)
        stub_application_setting(instance_level_ai_beta_features_enabled: true)
        expect(Ai::Catalog::FoundationalFlows::EnabledFlowsClient).not_to receive(:enabled?)

        expect(flow.available_for?(group)).to be(true)
      end

      it 'is not available with the instance beta setting off, even with the bl_security_analyzer flag on' do
        stub_feature_flags(bl_security_analyzer: true)
        stub_application_setting(instance_level_ai_beta_features_enabled: false)

        expect(flow.available_for?(group)).to be(false)
      end

      it 'is not available with the bl_security_analyzer flag off' do
        stub_feature_flags(bl_security_analyzer: false)
        stub_application_setting(instance_level_ai_beta_features_enabled: true)

        expect(flow.available_for?(group)).to be(false)
      end
    end

    context 'on Self-Managed' do
      before do
        stub_saas_features(gitlab_com_subscriptions: false)
      end

      it 'is available with the bl_security_analyzer flag on, without asking GitLab to enable the instance' do
        stub_feature_flags(bl_security_analyzer: true)
        stub_application_setting(instance_level_ai_beta_features_enabled: true)
        expect(Ai::Catalog::FoundationalFlows::EnabledFlowsClient).not_to receive(:enabled?)

        expect(flow.available_for?(group)).to be(true)
      end

      it 'is not available with the bl_security_analyzer flag off' do
        stub_feature_flags(bl_security_analyzer: false)
        stub_application_setting(instance_level_ai_beta_features_enabled: true)

        expect(flow.available_for?(group)).to be(false)
      end
    end
  end

  describe '.scan_profiles_enabled_for?', :saas_gitlab_com_subscriptions do
    let(:group) { build_stubbed(:group) }

    where(:beta, :flag, :experiment_features, :expected) do
      false | true  | false | true
      false | false | true  | false
      true  | true  | false | false
      true  | true  | true  | true
      true  | false | true  | false
    end

    with_them do
      it 'needs the flow on and, while it is beta, the Experiment and beta features setting' do
        allow(flow).to receive(:beta?).and_return(beta)
        stub_feature_flags(bl_security_analyzer: flag)
        allow(group).to receive(:experiment_features_enabled).and_return(experiment_features)

        expect(described_class.scan_profiles_enabled_for?(group)).to be(expected)
      end
    end
  end

  describe '.model_selection_available_for?' do
    let(:group) { build_stubbed(:group) }

    before do
      allow(::Ai::AmazonQ).to receive(:connected?).and_return(false)
    end

    where(:duo_features, :experiment_features, :flag, :expected) do
      true  | false | true  | false
      true  | true  | false | false
      false | true  | true  | false
      true  | true  | true  | true
    end

    with_them do
      it 'needs Duo features, beta features and the bl_security_analyzer flag' do
        allow(group).to receive_messages(
          namespace_settings: instance_double(NamespaceSetting, duo_features_enabled?: duo_features),
          experiment_features_enabled: experiment_features
        )
        stub_feature_flags(bl_security_analyzer: flag)

        expect(described_class.model_selection_available_for?(group)).to be(expected)
      end
    end

    it 'is not available when the group has no namespace settings' do
      allow(group).to receive(:namespace_settings).and_return(nil)

      expect(described_class.model_selection_available_for?(group)).to be(false)
    end

    it 'is not available while Amazon Q is connected' do
      allow(::Ai::AmazonQ).to receive(:connected?).and_return(true)
      allow(group).to receive_messages(
        namespace_settings: instance_double(NamespaceSetting, duo_features_enabled?: true),
        experiment_features_enabled: true
      )
      stub_feature_flags(bl_security_analyzer: true)

      expect(described_class.model_selection_available_for?(group)).to be(false)
    end
  end

  describe '.model_selection_path_for' do
    let(:group) { build_stubbed(:group) }

    it 'returns the Model selection page of the group when it is available' do
      allow(described_class).to receive(:model_selection_available_for?).with(group).and_return(true)

      expect(described_class.model_selection_path_for(group))
        .to eq(::Gitlab::Routing.url_helpers.group_settings_gitlab_duo_model_selection_index_path(group))
    end

    it 'returns nil when it is not available' do
      allow(described_class).to receive(:model_selection_available_for?).with(group).and_return(false)

      expect(described_class.model_selection_path_for(group)).to be_nil
    end
  end

  describe '.spotlight_eligible_for?' do
    let_it_be(:group) { create(:group) }

    before do
      allow(Gitlab::Saas).to receive(:feature_available?).and_call_original
      stub_saas_features(gitlab_com_subscriptions: true)
      stub_licensed_features(ai_features: true)
      allow(flow).to receive(:available_on_current_deployment?).and_return(true)
    end

    def select_model(namespace, model_ref)
      # The targeting only reads offered_model_ref, so skip the model-definition validation.
      build(:ai_namespace_feature_setting, namespace: namespace, feature: :bl_security,
        offered_model_ref: model_ref).save!(validate: false)
    end

    it 'is eligible when the group has no BLSA model setting' do
      expect(described_class.spotlight_eligible_for?(group)).to be(true)
    end

    it 'is eligible when another model is selected' do
      select_model(group, 'claude_sonnet_5_5')

      expect(described_class.spotlight_eligible_for?(group)).to be(true)
    end

    it 'is not eligible once Claude Fable 5.2 is selected' do
      select_model(group, described_class::FABLE_MODEL_REF)

      expect(described_class.spotlight_eligible_for?(group)).to be(false)
    end

    it 'is eligible whether or not BLSA is already enabled', :aggregate_failures do
      [true, false].each do |enabled|
        allow(flow).to receive(:enabled_for?).with(group).and_return(enabled)

        expect(described_class.spotlight_eligible_for?(group)).to be(true)
      end
    end

    it 'reads the model selection from the root ancestor when given a subgroup' do
      subgroup = create(:group, parent: group)
      select_model(group, described_class::FABLE_MODEL_REF)

      expect(described_class.spotlight_eligible_for?(subgroup)).to be(false)
    end

    it 'is not eligible without an Ultimate license' do
      stub_licensed_features(ai_features: false)

      expect(described_class.spotlight_eligible_for?(group)).to be(false)
    end

    it 'is not eligible on a deployment BLSA is not offered on' do
      allow(flow).to receive(:available_on_current_deployment?).and_return(false)

      expect(described_class.spotlight_eligible_for?(group)).to be(false)
    end

    it 'is not eligible off GitLab.com (Self-Managed, Dedicated), even though BLSA can otherwise run there' do
      stub_saas_features(gitlab_com_subscriptions: false)

      expect(described_class.spotlight_eligible_for?(group)).to be(false)
    end
  end

  describe '.gitlab_com?' do
    where(:saas, :expected) do
      true  | true
      false | false
    end

    with_them do
      it 'is true on GitLab.com, false on Self-Managed and Dedicated' do
        allow(::Gitlab::Saas).to receive(:feature_available?).with(:gitlab_com_subscriptions).and_return(saas)

        expect(described_class.gitlab_com?).to be(expected)
      end
    end
  end

  it 'keeps only session metadata' do
    expect(flow.content_retention).to eq('metadata')
  end

  it 'creates only a pipeline_hooks trigger, and also supports a security_policy one' do
    expect(flow.triggers).to eq([::Ai::FlowTrigger::EVENT_TYPES[:pipeline_hooks]])
    expect(flow.supported_events).to eq(
      [::Ai::FlowTrigger::EVENT_TYPES[:pipeline_hooks], ::Ai::FlowTrigger::EVENT_TYPES[:security_policy]]
    )
  end

  it 'runs automatically on merge request and non-default branch pipelines' do
    expect(flow.precondition).to eq({
      'match' => 'all',
      'rules' => [
        { 'field' => 'object_attributes.source', 'operator' => 'in', 'value' => %w[merge_request_event push] },
        { 'field' => 'object_attributes.default_branch', 'operator' => 'eq', 'value' => false }
      ]
    })
  end

  describe 'which pipelines fire the flow' do
    # The auto-created trigger carries the default trigger filter, and the real
    # Ai::FlowTriggers::FilterEvaluator ANDs it with the flow's precondition.
    let(:flow_trigger) do
      build(:ai_flow_trigger, filter: flow.default_trigger_filter).tap do |trigger|
        allow(trigger).to receive(:foundational_flow).and_return(flow)
      end
    end

    where(:source, :default_branch, :status, :fires) do
      'merge_request_event' | false | 'success' | true
      'merge_request_event' | false | 'failed'  | false
      'merge_request_event' | false | 'running' | false
      'push'                | true  | 'success' | false
      'push'                | false | 'success' | true
      'push'                | false | 'failed'  | false
      'schedule'            | true  | 'success' | false
      'parent_pipeline'     | false | 'success' | false
      'parent_pipeline'     | true  | 'success' | false
    end

    with_them do
      let(:data) do
        { object_attributes: { source: source, default_branch: default_branch, status: status } }
      end

      it 'matches the expected pipelines' do
        evaluator = ::Ai::FlowTriggers::FilterEvaluator.new(
          flow_trigger: flow_trigger, hook_scope: :pipeline_hooks, data: data
        )

        expect(evaluator.allowed?).to be(fires)
      end
    end
  end

  describe 'goal validation' do
    let_it_be(:project) { create(:project, :repository) }
    let_it_be(:merge_request, refind: true) { create(:merge_request, source_project: project) }

    subject(:result) { flow.validate_start_request(container: project, goal: goal) }

    include_context 'with bl_security enabled for the instance'

    context 'when the goal is a merge request that only deletes files' do
      let(:goal) { merge_request.iid.to_s }

      before do
        MergeRequestDiffFile.where(merge_request_diff_id: merge_request.merge_request_diff.id)
          .update_all(deleted_file: true)
      end

      it 'refuses the run and logs why' do
        allow(::Gitlab::AppJsonLogger).to receive(:info)
        expect(::Gitlab::AppJsonLogger).to receive(:info).with(
          hash_including(project_id: project.id, goal: goal)
        )

        expect(result).to be_error
        expect(result.reason).to eq(:no_files_to_scan)
      end

      context 'when the bl_security_analyzer feature flag is disabled' do
        before do
          stub_feature_flags(bl_security_analyzer: false)
        end

        it { is_expected.to be_nil }
      end
    end

    context 'when the goal is a merge request IID' do
      let(:goal) { merge_request.iid.to_s }

      it { is_expected.to be_nil }
    end

    context 'when the goal is an IID that matches no merge request' do
      let(:goal) { non_existing_record_iid.to_s }

      it 'refuses the run and logs why' do
        expect(::Gitlab::AppJsonLogger).to receive(:info).with(
          hash_including(message: 'Business logic security scan not started: merge request not found', goal: goal)
        )

        expect(result).to be_error
        expect(result.reason).to eq(:invalid_goal)
      end
    end

    context 'when the goal is the IID of a merge request that is not open' do
      where(state: %i[closed merged])

      with_them do
        let(:goal) { create(:merge_request, state, source_project: project).iid.to_s }

        it 'refuses the run and logs why' do
          expect(::Gitlab::AppJsonLogger).to receive(:info).with(
            hash_including(message: 'Business logic security scan not started: the merge request is not open')
          )

          expect(result).to be_error
          expect(result.message).to eq('The merge request is not open')
          expect(result.reason).to eq(:invalid_goal)
        end
      end
    end

    context 'when the goal is a resource URL' do
      let(:goal) { 'http://example.com/pipelines/1' }

      it { is_expected.to be_nil }
    end

    context 'when the goal is a branch pipeline' do
      let_it_be(:branch_pipeline) do
        create(:ci_pipeline, source: :push, project: project, ref: merge_request.source_branch,
          sha: merge_request.diff_head_sha)
      end

      let(:goal) do
        ::Ai::Catalog::GoalTemplates::BlSecurity.resolve(event_type: :pipeline_hooks, resource: branch_pipeline)
      end

      shared_examples 'refuses the branch pipeline' do
        it 'refuses the run and logs why' do
          allow(::Gitlab::AppJsonLogger).to receive(:info)
          expect(::Gitlab::AppJsonLogger).to receive(:info).with(
            hash_including(
              message: 'Business logic security scan not started: ' \
                'pipeline is not the head pipeline of an open merge request'
            )
          )

          expect(result).to be_error
          expect(result.reason).to eq(:no_merge_request)
        end
      end

      context 'when it is the head pipeline of an open merge request' do
        before do
          merge_request.update!(head_pipeline: branch_pipeline)
        end

        it 'passes with the merge request goal' do
          expect(goal).to eq(merge_request.iid.to_s)
          expect(result).to be_nil
        end

        context 'when the merge request is closed' do
          before do
            merge_request.close!
          end

          it_behaves_like 'refuses the branch pipeline'
        end
      end

      context 'when no merge request has it as head pipeline' do
        it_behaves_like 'refuses the branch pipeline'
      end

      # The MR pipeline is the head pipeline, so the branch pipeline is refused.
      context 'when the merge request head pipeline is its merge request pipeline' do
        before do
          merge_request.update!(
            head_pipeline: create(:ci_pipeline, :detached_merge_request_pipeline, merge_request: merge_request)
          )
        end

        it_behaves_like 'refuses the branch pipeline'
      end
    end

    context 'when the merge request is from a fork' do
      let_it_be(:fork) { fork_project(project, nil, repository: true) }
      let_it_be(:fork_merge_request) do
        create(:merge_request, source_project: fork, target_project: project, source_branch: 'feature')
      end

      shared_examples 'refuses the fork merge request' do
        it 'refuses the run and logs why' do
          allow(::Gitlab::AppJsonLogger).to receive(:info)
          expect(::Gitlab::AppJsonLogger).to receive(:info).with(
            hash_including(
              message: 'Business logic security scan not started: merge request is from a fork',
              merge_request_id: fork_merge_request.id
            )
          )

          expect(result).to be_error
          expect(result.reason).to eq(:fork_merge_request)
        end
      end

      context 'when its pipeline runs in the fork' do
        subject(:result) { flow.validate_start_request(container: fork, goal: goal) }

        let(:goal) do
          pipeline = create(:ci_pipeline, :detached_merge_request_pipeline, merge_request: fork_merge_request)
          ::Ai::Catalog::GoalTemplates::BlSecurity.resolve(event_type: :pipeline_hooks, resource: pipeline)
        end

        it_behaves_like 'refuses the fork merge request'
      end

      context 'when its pipeline runs in the target project' do
        let(:goal) do
          pipeline = create(:ci_pipeline, :detached_merge_request_pipeline,
            merge_request: fork_merge_request, project: project)
          ::Ai::Catalog::GoalTemplates::BlSecurity.resolve(event_type: :pipeline_hooks, resource: pipeline)
        end

        it_behaves_like 'refuses the fork merge request'
      end

      context 'when the goal is its IID' do
        let(:goal) { fork_merge_request.iid.to_s }

        it_behaves_like 'refuses the fork merge request'
      end
    end

    context 'when the container is a group' do
      subject(:result) { flow.validate_start_request(container: create(:group), goal: '1') }

      it { is_expected.to be_nil }
    end
  end

  describe 'source branch resolution' do
    let_it_be(:project) { create(:project, :repository) }
    let_it_be(:merge_request) { create(:merge_request, :simple, source_project: project) }

    subject(:source_branch) { flow.resolve_source_branch_for(project: project, goal: goal) }

    context 'when the goal is a merge request IID' do
      let(:goal) { merge_request.iid.to_s }

      it { is_expected.to eq('feature') }
    end

    context 'when the goal is a fork merge request IID' do
      let_it_be(:fork) { fork_project(project, nil, repository: true) }
      let_it_be(:fork_merge_request) do
        create(:merge_request, source_project: fork, target_project: project, source_branch: 'feature')
      end

      let(:goal) { fork_merge_request.iid.to_s }

      it { is_expected.to be_nil }
    end

    context 'when the goal is not a merge request IID' do
      let(:goal) { "http://example.com/pipelines/#{merge_request.iid}" }

      it { is_expected.to be_nil }
    end

    context 'when no merge request matches the IID' do
      let(:goal) { non_existing_record_iid.to_s }

      it { is_expected.to be_nil }
    end

    context 'when the merge request is not open' do
      let(:goal) { create(:merge_request, :closed, source_project: project).iid.to_s }

      it { is_expected.to be_nil }
    end
  end

  it 'reacts to a dropped session with the session failed hook' do
    expect(flow.on_session_failed).to eq(Ai::Catalog::FoundationalFlow::BlSecurity::SessionFailedHook)
  end

  it 'records the scan with the session recorded hook' do
    expect(flow.on_session_recorded).to eq(Ai::Catalog::FoundationalFlow::BlSecurity::ScanTracking)
  end

  it 'declares the SAST report artifact' do
    expect(flow.report_artifacts.stringify_keys).to eq('sast' => ['gl-sast-report.json'])
  end
end
