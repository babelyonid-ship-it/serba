# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ModelBoundary::RosterService, :enable_admin_mode, feature_category: :ai_abstraction_layer do
  include_context 'with a model boundary catalog'

  let_it_be(:group) { create(:group) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:user) { create(:admin) }

  let(:blocks) { {} }
  let(:chain) { Ai::ModelBoundary::Chain.for(group) }
  let(:roster) { described_class.new(chain, user).execute.payload.index_by(&:base_model) }

  before do
    create(:ai_model_boundary, namespace: group, **blocks) if blocks.present?
  end

  it 'lists each GitLab-hosted base model once with its providers and display name' do
    expect(roster.keys).to contain_exactly('claude_opus_5', 'gpt_6_astra', 'kimi_k3', 'gemini_x')
    expect(roster['claude_opus_5']).to have_attributes(
      name: 'Claude Opus 5', family: 'Claude', developer: 'Anthropic', developer_country: 'US',
      providers: %w[Anthropic Bedrock], cost: '$$')
  end

  it 'uses a catalog the caller has already fetched' do
    parser = Gitlab::Ai::ModelSelection::ModelDefinitionResponseParser.new(model_boundary_catalog)
    expect(Ai::ModelSelection::ModelDefinitions).not_to receive(:fetch)

    expect(described_class.new(chain, user, parser: parser).execute.payload.map(&:base_model))
      .to contain_exactly('claude_opus_5', 'gpt_6_astra', 'kimi_k3', 'gemini_x')
  end

  it 'allows every model of an empty boundary' do
    expect(roster.values).to all(have_attributes(status: 'allowed', rule: nil, set_by: nil))
  end

  context 'when the catalog has no GitLab-hosted models with a base model' do
    before do
      allow(Ai::ModelSelection::ModelDefinitions).to receive(:fetch).and_return(
        Ai::ModelSelection::ModelDefinitions.new(ServiceResponse.success(
          payload: { 'models' => [{ 'name' => 'Local', 'identifier' => 'local' }], 'unit_primitives' => [] })))
    end

    it 'returns an empty roster' do
      expect(roster).to be_empty
    end
  end

  context 'when the catalog cannot be fetched' do
    before do
      allow(Ai::ModelSelection::ModelDefinitions).to receive(:fetch).and_return(
        Ai::ModelSelection::ModelDefinitions.new(ServiceResponse.error(message: 'down')))
    end

    it 'returns an error instead of an empty roster' do
      result = described_class.new(chain, user).execute

      expect(result).to be_error
      expect(result.message).to eq('The model catalog is unavailable.')
    end
  end

  context 'with blocks' do
    let(:blocks) do
      { blocked_families: ['GPT'], excluded_developer_countries: ['CN'], blocked_providers: ['Bedrock'],
        blocked_models: [{ 'base_model' => 'claude_opus_5', 'reason' => 'cost' }] }
    end

    it 'names the first rule that blocks each model and who set it' do
      expect(roster.transform_values { |entry| [entry.status, entry.rule, entry.set_by] }).to eq(
        'claude_opus_5' => ['blocked', 'boundary.model', group.full_path],
        'gpt_6_astra' => ['blocked', 'boundary.family', group.full_path],
        'kimi_k3' => ['blocked', 'boundary.provenance', group.full_path],
        'gemini_x' => ['blocked', 'boundary.provenance', group.full_path]
      )
    end
  end

  context 'with only a provider blocked' do
    let(:blocks) { { blocked_providers: ['Bedrock'] } }

    it 'keeps a model allowed while another provider still serves it' do
      expect(roster['claude_opus_5']).to have_attributes(status: 'allowed')
      expect(roster['kimi_k3']).to have_attributes(status: 'allowed')
    end

    it 'blocks a model once every provider that serves it is blocked' do
      Ai::ModelBoundary.for_level(group).update!(blocked_providers: %w[Bedrock Anthropic])

      expect(roster['claude_opus_5']).to have_attributes(status: 'blocked', rule: 'boundary.provider')
    end
  end

  context 'with a load-balanced default model in the catalog' do
    let(:model_boundary_catalog) do
      super().tap do |catalog|
        catalog['models'] << model_boundary_entry('__default__claude_opus_5', 'Claude Opus 5 - Multiple providers',
          'Multiple providers', 'Claude', 'Anthropic', 'US', base_model: 'claude_opus_5')
      end
    end

    let(:blocks) { { blocked_providers: %w[Anthropic Bedrock] } }

    it 'lists only the real providers, and blocks the model once they are all blocked' do
      expect(roster['claude_opus_5']).to have_attributes(
        providers: %w[Anthropic Bedrock], status: 'blocked', rule: 'boundary.provider')
      expect(roster.values.flat_map(&:providers)).not_to include('Multiple providers')
    end
  end

  context 'with blocks at a parent and at the level' do
    let(:blocks) { { excluded_developer_countries: ['CN'], blocked_providers: ['Anthropic'] } }
    let(:chain) { Ai::ModelBoundary::Chain.for(subgroup) }

    before do
      create(:ai_model_boundary, namespace: subgroup, blocked_providers: ['Bedrock'],
        blocked_models: [{ 'base_model' => 'gpt_6_astra', 'reason' => 'no_zdr' }])
    end

    it 'names, for each blocked model, the level whose rule blocks it' do
      expect(roster.transform_values { |entry| [entry.status, entry.rule, entry.set_by] }).to eq(
        'claude_opus_5' => ['blocked', 'boundary.provider', subgroup.full_path],
        'gpt_6_astra' => ['blocked', 'boundary.model', subgroup.full_path],
        'kimi_k3' => ['blocked', 'boundary.provenance', group.full_path],
        'gemini_x' => ['blocked', 'boundary.provenance', group.full_path]
      )
    end
  end

  it 'refuses a user who may not read the level' do
    result = described_class.new(chain, create(:user, developer_of: group)).execute

    expect(result).to be_error
    expect(result.reason).to eq(:forbidden)
  end
end
