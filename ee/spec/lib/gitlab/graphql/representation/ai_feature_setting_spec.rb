# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::Representation::AiFeatureSetting, feature_category: :"self-hosted_models" do
  include_context 'with fetch_model_definitions_example'

  let_it_be(:self_hosted_model, freeze: false) do
    create(:ai_self_hosted_model, name: 'GPT Model', model: :gpt)
  end

  let_it_be(:code_completion_feature_setting, freeze: false) do
    create(:ai_feature_setting, { feature: :code_completions,
                                  provider: :self_hosted,
                                  self_hosted_model: self_hosted_model })
  end

  let_it_be(:duo_chat_feature_setting, freeze: false) do
    create(:ai_feature_setting, { feature: :duo_chat, provider: :vendored, self_hosted_model: nil })
  end

  let_it_be(:code_generations_feature_setting, freeze: false) do
    create(:ai_feature_setting, { feature: :code_generations, provider: :vendored, self_hosted_model: nil })
  end

  let_it_be(:feature_settings, freeze: false) do
    [
      code_completion_feature_setting,
      duo_chat_feature_setting,
      code_generations_feature_setting
    ]
  end

  let_it_be(:model_definitions_response, freeze: false) { fetch_model_definitions_example }

  let_it_be(:model_definitions, freeze: false) do
    ::Gitlab::Ai::ModelSelection::ModelDefinitionResponseParser.new(
      model_definitions_response
    )
  end

  let(:with_self_hosted_models) { true }
  let(:with_gitlab_models) { true }

  subject(:decorate) do
    described_class.decorate(
      feature_settings,
      with_self_hosted_models: with_self_hosted_models,
      with_gitlab_models: with_gitlab_models,
      model_definitions: model_definitions
    )
  end

  describe '.decorate' do
    context 'when feature_settings is empty' do
      let(:feature_settings) { [] }

      it { is_expected.to be_empty }
    end

    context 'when feature_settings is nil' do
      let(:feature_settings) { nil }

      it { is_expected.to be_empty }
    end

    context 'when feature_settings is present' do
      context "without self-hosted models" do
        let(:with_self_hosted_models) { false }

        it 'does not include valid_models' do
          decorate.each do |setting|
            expect(setting.valid_models).to be_empty
          end
        end

        it 'includes gitlab models' do
          duo_chat_setting = decorate.find { |s| s.feature == 'duo_chat' }
          expect(duo_chat_setting.default_gitlab_model).to eq({
            name: 'Claude Sonnet',
            ref: 'claude-sonnet',
            model_provider: 'Anthropic',
            model_description: 'Fast, cost-effective responses.',
            cost_indicator: '$$$',
            effort_levels: %w[low medium high],
            requires_paid_credits: false
          })
          expect(duo_chat_setting.valid_gitlab_models).to be_present
        end
      end

      context "without gitlab models" do
        let(:with_gitlab_models) { false }

        before do
          allow(::Ai::TestingTermsAcceptance).to receive(:has_accepted?).and_return(true)
        end

        it 'includes self-hosted models for compatible features' do
          code_completions_setting = decorate.find { |s| s.feature == 'code_completions' }
          expect(code_completions_setting.valid_models).to be_present
        end
      end

      context 'with self-hosted and gitlab models' do
        before do
          allow(::Ai::TestingTermsAcceptance).to receive(:has_accepted?).and_return(true)
        end

        it 'includes valid_models for compatible features' do
          code_completions_setting = decorate.find { |s| s.feature == 'code_completions' }
          expect(code_completions_setting.valid_models).to be_present
        end

        it 'includes valid gitlab models' do
          duo_chat_setting = decorate.find { |s| s.feature == 'duo_chat' }
          expect(duo_chat_setting.valid_gitlab_models).to contain_exactly(
            {
              name: 'Claude Sonnet',
              ref: 'claude-sonnet',
              model_provider: 'Anthropic',
              model_description: 'Fast, cost-effective responses.',
              cost_indicator: '$$$',
              effort_levels: %w[low medium high],
              requires_paid_credits: false
            },
            {
              name: 'GPT-4',
              ref: 'gpt-4',
              model_provider: 'OpenAI',
              model_description: 'For high-volume coding, reasoning, and routine workflows.',
              cost_indicator: '$',
              effort_levels: [],
              requires_paid_credits: false
            }
          )
        end
      end

      context 'with self-hosted feature setting' do
        subject(:decorated_self_hosted_setting) do
          decorate.find { |s| s.feature == 'code_completions' }
        end

        it 'does not include gitlab_model' do
          expect(decorated_self_hosted_setting.gitlab_model).to be_nil
        end

        it 'does not include pinned_gitlab_model' do
          expect(decorated_self_hosted_setting.pinned_gitlab_model).to be_nil
        end

        it 'includes default_gitlab_model' do
          expect(decorated_self_hosted_setting.default_gitlab_model).to eq({
            ref: 'gpt-4',
            name: 'GPT-4',
            model_provider: 'OpenAI',
            model_description: 'For high-volume coding, reasoning, and routine workflows.',
            cost_indicator: '$',
            effort_levels: [],
            requires_paid_credits: false
          })
        end

        it 'includes valid gitlab models' do
          expect(decorated_self_hosted_setting.valid_gitlab_models).to match_array([
            {
              ref: 'gpt-4',
              name: 'GPT-4',
              model_provider: 'OpenAI',
              model_description: 'For high-volume coding, reasoning, and routine workflows.',
              cost_indicator: '$',
              effort_levels: [],
              requires_paid_credits: false
            }
          ])
        end

        it 'fetches the proper feature_setting' do
          expect(decorated_self_hosted_setting.feature_setting).to eq(code_completion_feature_setting)
        end
      end

      context 'with vendored feature setting' do
        let_it_be(:instance_setting, freeze: false) do
          create(:instance_model_selection_feature_setting,
            feature: :duo_chat,
            offered_model_ref: 'claude-sonnet',
            model_definitions: model_definitions_response)
        end

        it 'includes gitlab_model from offered_model_ref' do
          duo_chat_setting = decorate.find { |s| s.feature == 'duo_chat' }
          expect(duo_chat_setting.gitlab_model).to eq({
            name: 'Claude Sonnet',
            ref: 'claude-sonnet',
            model_provider: 'Anthropic',
            model_description: 'Fast, cost-effective responses.',
            cost_indicator: '$$$',
            effort_levels: %w[low medium high],
            requires_paid_credits: false
          })
        end

        it 'includes pinned_gitlab_model from the stored setting' do
          duo_chat_setting = decorate.find { |s| s.feature == 'duo_chat' }
          expect(duo_chat_setting.pinned_gitlab_model).to eq({ ref: 'claude-sonnet', name: 'Claude Sonnet' })
        end

        context 'without gitlab models' do
          let(:with_gitlab_models) { false }

          it 'includes pinned_gitlab_model from the stored setting' do
            duo_chat_setting = decorate.find { |s| s.feature == 'duo_chat' }
            expect(duo_chat_setting.pinned_gitlab_model).to eq({ ref: 'claude-sonnet', name: 'Claude Sonnet' })
          end
        end

        context 'when the pinned model is no longer in the model definitions' do
          before do
            instance_setting.update_columns(offered_model_ref: 'removed-model', offered_model_name: 'Removed Model')
          end

          subject(:duo_chat_setting) { decorate.find { |s| s.feature == 'duo_chat' } }

          it 'does not include gitlab_model' do
            expect(duo_chat_setting.gitlab_model).to be_nil
          end

          it 'includes pinned_gitlab_model from the stored setting' do
            expect(duo_chat_setting.pinned_gitlab_model).to eq({ ref: 'removed-model', name: 'Removed Model' })
          end
        end
      end

      context 'when model definitions for feature does not exist' do
        it 'does not include gitlab data' do
          decorated_setting = decorate.find { |s| s.feature == 'code_generations' }
          expect(decorated_setting.gitlab_model).to be_nil
          expect(decorated_setting.default_gitlab_model).to be_nil
          expect(decorated_setting.valid_gitlab_models).to be_empty
        end
      end

      context 'with model allowlist on a vendored Agentic Chat feature setting' do
        let_it_be(:agentic_chat_definitions) do
          fetch_model_definitions_example.deep_dup.tap do |defs|
            defs['unit_primitives'] << {
              'feature_setting' => 'duo_agent_platform_agentic_chat',
              'default_model' => 'claude-sonnet',
              'selectable_models' => %w[claude-sonnet gpt-4],
              'beta_models' => []
            }
          end
        end

        let_it_be(:agentic_chat_ai_feature_setting) do
          create(:ai_feature_setting,
            feature: :duo_agent_platform_agentic_chat,
            provider: :vendored,
            self_hosted_model: nil)
        end

        let_it_be(:agentic_chat_instance_setting) do
          create(:instance_model_selection_feature_setting,
            feature: :duo_agent_platform_agentic_chat,
            offered_model_ref: 'claude-sonnet',
            model_definitions: agentic_chat_definitions,
            model_allowlist_enabled: true,
            model_allowlist_gitlab_model_refs: %w[gpt-4])
        end

        let_it_be(:feature_settings) { [agentic_chat_ai_feature_setting] }

        let_it_be(:model_definitions, freeze: false) do
          ::Gitlab::Ai::ModelSelection::ModelDefinitionResponseParser.new(agentic_chat_definitions)
        end

        it 'exposes allow_list with allowed flags and the currently chosen ref' do
          agentic_chat_setting = decorate.find { |s| s.feature == 'duo_agent_platform_agentic_chat' }

          expect(agentic_chat_setting.allow_list[:enabled]).to be(true)
          rows_by_ref = agentic_chat_setting.allow_list[:models].index_by { |m| m[:ref] }
          expect(rows_by_ref['claude-sonnet'])
            .to have_attributes(allowed: true, currently_chosen_model_for_feature: true)
          expect(rows_by_ref['gpt-4'])
            .to have_attributes(allowed: true, currently_chosen_model_for_feature: false)
        end
      end

      context 'with restricted Mythos models' do
        let(:mythos_refs) { %w[claude_mythos_5_1 claude_mythos_5_2] }
        let(:saas) { false }
        let(:dedicated) { false }

        let(:mythos_definitions) do
          fetch_model_definitions_example.deep_dup.tap do |defs|
            mythos_refs.each do |ref|
              defs['models'] << { 'name' => "Claude Mythos #{ref[-3..].tr('_', ' ')}", 'identifier' => ref,
                                  'provider' => 'Anthropic' }
            end

            defs['unit_primitives'] << {
              'feature_setting' => 'bl_security',
              'default_model' => 'claude-sonnet',
              'selectable_models' => %w[claude-sonnet] + mythos_refs,
              'beta_models' => []
            }

            defs['unit_primitives'] << {
              'feature_setting' => 'duo_agent_platform_agentic_chat',
              'default_model' => 'claude-sonnet',
              'selectable_models' => %w[claude-sonnet] + mythos_refs,
              'beta_models' => []
            }
          end
        end

        let(:model_definitions) do
          ::Gitlab::Ai::ModelSelection::ModelDefinitionResponseParser.new(mythos_definitions)
        end

        let_it_be(:bl_security_ai_feature_setting) do
          create(:ai_feature_setting, feature: :bl_security, provider: :vendored, self_hosted_model: nil)
        end

        let_it_be(:agentic_chat_ai_feature_setting) do
          create(:ai_feature_setting, feature: :duo_agent_platform_agentic_chat, provider: :vendored,
            self_hosted_model: nil)
        end

        let(:feature_settings) { [bl_security_ai_feature_setting, agentic_chat_ai_feature_setting] }

        let(:bl_security_setting) { decorate.find { |s| s.feature == 'bl_security' } }
        let(:agentic_chat_setting) { decorate.find { |s| s.feature == 'duo_agent_platform_agentic_chat' } }

        before do
          stub_saas_features(gitlab_com_subscriptions: saas)
          allow(::Gitlab::Dedicated).to receive(:feature_available?).and_call_original
          allow(::Gitlab::Dedicated).to receive(:feature_available?)
            .with(:restricted_flow_proof_tokens).and_return(dedicated)

          create(:instance_model_selection_feature_setting,
            feature: :bl_security,
            offered_model_ref: 'claude_mythos_5_1',
            offered_model_name: 'Claude Mythos 5 1',
            model_definitions: mythos_definitions)

          create(:instance_model_selection_feature_setting,
            feature: :duo_agent_platform_agentic_chat,
            offered_model_ref: 'claude-sonnet',
            model_definitions: mythos_definitions,
            model_allowlist_enabled: true)
        end

        context 'on Self-Managed' do
          it 'hides the Mythos models from valid_gitlab_models' do
            expect(bl_security_setting.valid_gitlab_models.pluck(:ref)).to contain_exactly('claude-sonnet')
          end

          it 'keeps rendering a saved Mythos pin', :aggregate_failures do
            expect(bl_security_setting.gitlab_model).to include(ref: 'claude_mythos_5_1')
            expect(bl_security_setting.pinned_gitlab_model).to eq(
              { ref: 'claude_mythos_5_1', name: 'Claude Mythos 5 1' }
            )
          end

          it 'hides the Mythos models on features other than bl_security', :aggregate_failures do
            expect(agentic_chat_setting.valid_gitlab_models.pluck(:ref)).to contain_exactly('claude-sonnet')
            expect(agentic_chat_setting.allow_list[:models].pluck(:ref)).to contain_exactly('claude-sonnet')
          end
        end

        context 'on SaaS' do
          let(:saas) { true }

          it 'includes the Mythos models', :aggregate_failures do
            expect(bl_security_setting.valid_gitlab_models.pluck(:ref))
              .to contain_exactly('claude-sonnet', *mythos_refs)
            expect(agentic_chat_setting.valid_gitlab_models.pluck(:ref))
              .to contain_exactly('claude-sonnet', *mythos_refs)
          end
        end

        context 'on Dedicated' do
          let(:dedicated) { true }

          it 'includes the Mythos models', :aggregate_failures do
            expect(bl_security_setting.valid_gitlab_models.pluck(:ref))
              .to contain_exactly('claude-sonnet', *mythos_refs)
            expect(agentic_chat_setting.valid_gitlab_models.pluck(:ref))
              .to contain_exactly('claude-sonnet', *mythos_refs)
          end
        end

        context 'for the allow_list when the setting is stubbed as allowlist-capable' do
          before do
            allow_next_found_instance_of(::Ai::ModelSelection::InstanceModelSelectionFeatureSetting) do |setting|
              allow(setting).to receive(:model_allowlist_supported?).and_return(true)
            end
          end

          it 'excludes the Mythos models on Self-Managed' do
            expect(bl_security_setting.allow_list[:models].pluck(:ref)).to contain_exactly('claude-sonnet')
          end

          context 'on SaaS' do
            let(:saas) { true }

            it 'includes the Mythos models' do
              expect(bl_security_setting.allow_list[:models].pluck(:ref))
                .to contain_exactly('claude-sonnet', *mythos_refs)
            end
          end

          context 'on Dedicated' do
            let(:dedicated) { true }

            it 'includes the Mythos models' do
              expect(bl_security_setting.allow_list[:models].pluck(:ref))
                .to contain_exactly('claude-sonnet', *mythos_refs)
            end
          end
        end
      end

      context 'when the credit gate applies' do
        let(:gated_definitions) do
          fetch_model_definitions_example.deep_dup.tap do |defs|
            defs['models'].find { |m| m['identifier'] == 'claude-sonnet' }['requires_paid_credits'] = true
            defs['unit_primitives'] << {
              'feature_setting' => 'duo_agent_platform_agentic_chat',
              'default_model' => 'claude-sonnet',
              'selectable_models' => %w[claude-sonnet gpt-4],
              'beta_models' => []
            }
          end
        end

        let(:model_definitions) do
          ::Gitlab::Ai::ModelSelection::ModelDefinitionResponseParser.new(gated_definitions)
        end

        let_it_be(:agentic_chat_ai_feature_setting) do
          create(:ai_feature_setting,
            feature: :duo_agent_platform_agentic_chat,
            provider: :vendored,
            self_hosted_model: nil)
        end

        let(:feature_settings) { [agentic_chat_ai_feature_setting] }

        let(:decorated_setting) do
          decorate.find { |s| s.feature == 'duo_agent_platform_agentic_chat' }
        end

        before do
          create(:instance_model_selection_feature_setting,
            feature: :duo_agent_platform_agentic_chat,
            offered_model_ref: 'gpt-4',
            model_definitions: gated_definitions,
            model_allowlist_enabled: true,
            model_allowlist_gitlab_model_refs: %w[claude-sonnet])

          stub_saas_features(gitlab_com_subscriptions: false)
          allow(License).to receive_messages(current: build(:license, trial: true), billable_license: nil)
        end

        it 'flags only the gated models in valid_gitlab_models' do
          models_by_ref = decorated_setting.valid_gitlab_models.index_by { |m| m[:ref] }

          expect(models_by_ref['claude-sonnet'][:requires_paid_credits]).to be(true)
          expect(models_by_ref['gpt-4'][:requires_paid_credits]).to be(false)
        end

        it 'flags the chosen and default models independently' do
          expect(decorated_setting.gitlab_model[:requires_paid_credits]).to be(false)
          expect(decorated_setting.default_gitlab_model[:requires_paid_credits]).to be(true)
        end

        it 'carries the flag through to the allow_list rows' do
          rows_by_ref = decorated_setting.allow_list[:models].index_by { |m| m[:ref] }

          expect(rows_by_ref['claude-sonnet'][:requires_paid_credits]).to be(true)
          expect(rows_by_ref['gpt-4'][:requires_paid_credits]).to be(false)
        end

        context 'when the instance is not gated' do
          before do
            allow(License).to receive(:billable_license).and_return(build(:license))
          end

          it 'leaves every model unflagged' do
            expect(decorated_setting.valid_gitlab_models.map { |m| m[:requires_paid_credits] }).to all(be(false))
            expect(decorated_setting.allow_list[:models].map { |m| m[:requires_paid_credits] }).to all(be(false))
          end
        end
      end

      context 'with a vendored feature setting that does not support allowlists' do
        let_it_be(:duo_chat_instance_setting) do
          create(:instance_model_selection_feature_setting,
            feature: :duo_chat,
            offered_model_ref: 'claude-sonnet',
            model_definitions: model_definitions_response,
            model_allowlist_enabled: true,
            model_allowlist_gitlab_model_refs: %w[gpt-4])
        end

        it 'leaves allow_list nil because allowlists are Agentic-Chat-only in v1' do
          duo_chat_setting = decorate.find { |s| s.feature == 'duo_chat' }

          expect(duo_chat_setting.allow_list).to be_nil
        end
      end

      context 'with a non-vendored feature setting' do
        it 'leaves allow_list nil' do
          decorated_self_hosted_setting = decorate.find { |s| s.feature == 'code_completions' }

          expect(decorated_self_hosted_setting.allow_list).to be_nil
        end
      end
    end
  end
end
