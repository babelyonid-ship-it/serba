# frozen_string_literal: true

RSpec.shared_context 'with a model boundary catalog' do
  let(:model_boundary_catalog) do
    {
      'models' => [
        model_boundary_entry('claude_opus_5', 'Claude Opus 5 - Anthropic', 'Anthropic', 'Claude', 'Anthropic', 'US'),
        model_boundary_entry('claude_opus_5_bedrock', 'Claude Opus 5 - Bedrock', 'Bedrock', 'Claude', 'Anthropic', 'US',
          base_model: 'claude_opus_5'),
        model_boundary_entry('gpt_6_astra', 'GPT 6 Astra - OpenAI', 'OpenAI', 'GPT', 'OpenAI', 'US'),
        model_boundary_entry('kimi_k3_fireworks', 'Kimi K3 - Fireworks', 'Fireworks', 'Kimi', 'Moonshot', 'CN',
          base_model: 'kimi_k3'),
        model_boundary_entry('gemini_x', 'Gemini X - Vertex', 'Gemini Enterprise Agent Platform', 'Gemini', 'Google',
          nil)
      ],
      'unit_primitives' => [
        {
          'feature_setting' => 'duo_agent_platform_agentic_chat',
          'default_model' => 'claude_opus_5',
          'selectable_models' => %w[claude_opus_5 claude_opus_5_bedrock gpt_6_astra kimi_k3_fireworks gemini_x],
          'beta_models' => []
        }
      ]
    }
  end

  def model_boundary_entry(identifier, name, provider, family, developer, country, base_model: identifier)
    {
      'name' => name, 'identifier' => identifier, 'provider' => provider, 'base_model' => base_model,
      'family' => family, 'cost_indicator' => '$$',
      'provenance' => { 'developer' => developer, 'developer_country' => country }.compact
    }
  end

  before do
    allow(::Ai::ModelSelection::ModelDefinitions).to receive(:fetch).and_return(
      ::Ai::ModelSelection::ModelDefinitions.new(ServiceResponse.success(payload: model_boundary_catalog))
    )
  end
end
