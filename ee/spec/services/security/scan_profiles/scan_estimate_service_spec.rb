# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::ScanProfiles::ScanEstimateService, feature_category: :security_asset_inventories do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:user) { create(:user) }

  let(:flow_model_ref) { nil }
  let(:flow_metadata) do
    { Gitlab::Llm::AiGateway::AgentPlatform::ModelMetadata::HEADER_KEY =>
      { provider: 'gitlab', feature_setting: 'bl_security', identifier: flow_model_ref }.to_json }
  end

  let(:default_ref) { 'claude_sonnet_5_5_vertex' }
  let(:parser) { instance_double(Gitlab::Ai::ModelSelection::ModelDefinitionResponseParser) }

  subject(:estimate) { described_class.new(project: project, user: user).execute }

  before do
    allow(Ai::ModelSelection::ModelDefinitions).to receive(:fetch)
      .and_return(instance_double(Ai::ModelSelection::ModelDefinitions, parser: parser))
    allow(parser).to receive(:default_model_ref_for_feature).with(:bl_security).and_return(default_ref)
    allow(Ai::DuoWorkflows::DuoAgentPlatformModelMetadataService).to receive(:new)
      .with(feature_name: :bl_security, root_namespace: group, current_user: user, log: false)
      .and_return(instance_double(Ai::DuoWorkflows::DuoAgentPlatformModelMetadataService, execute: flow_metadata))
  end

  context 'when the flow uses the GitLab default model' do
    it 'estimates for the GitLab default model at low effort', :aggregate_failures do
      expect(estimate).to have_attributes(
        project: project, state: :range, min: 10, max: 31, typical: 12, model: default_ref, effort: 'low')
      expect(estimate.label).to include('10-31')
    end

    context 'when the default model has no measurements' do
      let(:default_ref) { 'claude_mythos_5_2' }

      it 'is not measured' do
        expect(estimate).to have_attributes(
          project: project, state: :not_measured, min: nil, max: nil, label: s_('SecurityScanEstimate|Not measured'))
      end
    end

    context 'when definitions are unavailable' do
      let(:parser) { nil }

      it 'is not measured' do
        expect(estimate.state).to eq(:not_measured)
      end
    end

    context 'when the flow metadata has a blank identifier' do
      where(:identifier) { [nil, '', ' '] }

      with_them do
        let(:flow_model_ref) { identifier }

        it 'estimates for the GitLab default model' do
          expect(estimate).to have_attributes(state: :range, model: default_ref)
        end
      end
    end

    context 'when the flow sends no model metadata' do
      let(:flow_metadata) { {} }

      it 'estimates for the GitLab default model' do
        expect(estimate).to have_attributes(state: :range, model: default_ref)
      end
    end
  end

  context 'when the flow uses a Mythos model' do
    let(:flow_model_ref) { 'claude_mythos_5_1' }

    it 'is not measured' do
      expect(estimate).to have_attributes(state: :not_measured, model: 'claude_mythos_5_1')
    end
  end

  context 'when the flow uses a model whose name only starts like a measured one' do
    let(:flow_model_ref) { 'claude_sonnet_5_50' }

    it 'is not measured' do
      expect(estimate).to have_attributes(state: :not_measured, model: 'claude_sonnet_5_50')
    end
  end

  context 'with the bl_security setting disabled on SaaS' do
    before do
      stub_saas_features(gitlab_com_subscriptions: true)
      allow(Ai::FeatureSetting).to receive(:find_by_feature).with(:bl_security)
        .and_return(build(:ai_feature_setting, feature: :bl_security, provider: :disabled))
    end

    it 'still estimates for the default model, as the disabled check applies only on self-managed' do
      expect(estimate).to have_attributes(state: :range, model: default_ref, min: 10, max: 31)
    end
  end

  context 'with the flow lookup on a self-managed instance' do
    before do
      stub_saas_features(gitlab_com_subscriptions: false)
      allow(Ai::DuoWorkflows::DuoAgentPlatformModelMetadataService).to receive(:new).and_call_original
    end

    context 'with a self-hosted model for bl_security' do
      let(:self_hosted_identifier) { 'provider/some-model' }

      before do
        allow(Ai::FeatureSetting).to receive(:find_by_feature).with(:bl_security).and_return(
          build(:ai_feature_setting, feature: :bl_security, provider: :self_hosted,
            self_hosted_model: build(:ai_self_hosted_model, model: :claude_3, identifier: self_hosted_identifier)))
      end

      it 'is not measured and does not expose the self-hosted identifier' do
        expect(estimate).to have_attributes(state: :not_measured, model: 'self_hosted')
      end

      context 'when the self-hosted identifier matches a measured model key' do
        let(:self_hosted_identifier) { 'claude_sonnet_5_5_v1' }

        it 'is still not measured' do
          expect(estimate).to have_attributes(state: :not_measured, model: 'self_hosted')
        end
      end
    end

    context 'with the bl_security setting disabled' do
      before do
        allow(Ai::FeatureSetting).to receive(:find_by_feature).with(:bl_security)
          .and_return(build(:ai_feature_setting, feature: :bl_security, provider: :disabled))
      end

      it 'is not measured and has no model' do
        expect(estimate).to have_attributes(
          state: :not_measured, model: nil, min: nil, max: nil, label: s_('SecurityScanEstimate|Not measured'))
      end
    end

    context 'with a pinned model that AI Gateway does not list' do
      let(:parser) do
        Gitlab::Ai::ModelSelection::ModelDefinitionResponseParser.new(
          'models' => [],
          'unit_primitives' => [{ 'feature_setting' => 'bl_security', 'default_model' => default_ref,
                                  'default_models' => [default_ref], 'selectable_models' => [default_ref] }]
        )
      end

      before do
        allow(Ai::ModelSelection::InstanceModelSelectionFeatureSetting).to receive(:find_or_initialize_by_feature)
          .with(:bl_security).and_return(
            build(:instance_model_selection_feature_setting, feature: :bl_security,
              offered_model_ref: 'claude_sonnet_4_20250514'))
      end

      it 'resolves the default model the flow runs, without writing the unlisted_pinned_model log',
        :aggregate_failures do
        expect(Gitlab::AppLogger).not_to receive(:info).with(hash_including(event: 'unlisted_pinned_model'))

        expect(estimate).to have_attributes(state: :range, model: default_ref, min: 10, max: 31)
      end
    end

    context 'with a credit-gated Mythos pin' do
      before do
        allow(Ai::ModelSelection::InstanceModelSelectionFeatureSetting).to receive(:find_or_initialize_by_feature)
          .with(:bl_security).and_return(
            build(:instance_model_selection_feature_setting, feature: :bl_security,
              offered_model_ref: 'claude_mythos_5_1'))
        allow_next_instance_of(Ai::ModelSelection::CreditGate) do |gate|
          allow(gate).to receive(:gated?).and_return(true)
        end
      end

      it 'estimates for the default model the flow falls back to' do
        expect(estimate).to have_attributes(state: :range, model: default_ref, min: 10, max: 31)
      end
    end
  end

  describe 'effort' do
    where(:value, :state, :effort) do
      nil        | :range        | 'low'
      ''         | :range        | 'low'
      'bogus'    | :range        | 'low'
      ' LOW '    | :range        | 'low'
      'standard' | :not_measured | 'standard'
      'high'     | :not_measured | 'high'
    end

    with_them do
      before do
        create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: value) unless value.nil?
      end

      it 'estimates only low effort' do
        expect(estimate).to have_attributes(state: state, effort: effort)
      end
    end

    it 'does not log an unknown value', :aggregate_failures do
      create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: 'bogus')

      expect(Gitlab::AppJsonLogger).not_to receive(:info)
      expect(estimate.effort).to eq('low')
    end

    it 'ignores variables scoped to an environment' do
      create(:ci_variable, project: project, key: 'BL_SCAN_EFFORT', value: 'high', environment_scope: 'production')

      expect(estimate.effort).to eq('low')
    end

    it 'ignores protected variables' do
      create(:ci_variable, :protected, project: project, key: 'BL_SCAN_EFFORT', value: 'high')

      expect(estimate.effort).to eq('low')
    end
  end
end
