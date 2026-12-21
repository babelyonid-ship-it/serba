import { mountExtended } from 'helpers/vue_test_utils_helper';
import ProvidersSettingsSection from 'ee/ai/model_governance/components/providers_settings_section.vue';
import RuleCheckbox from 'ee/ai/model_governance/components/rule_checkbox.vue';
import { mockModels } from '../mock_data';

describe('ProvidersSettingsSection', () => {
  let wrapper;

  const createComponent = () => {
    wrapper = mountExtended(ProvidersSettingsSection, {
      propsData: { models: mockModels, blockedProviders: ['Bedrock'] },
    });
  };

  it('lists every provider in the roster A to Z with its model count, ticking the allowed ones', () => {
    createComponent();

    expect(
      wrapper
        .findAllComponents(RuleCheckbox)
        .wrappers.map((option) => [
          option.props('label'),
          option.props('checked'),
          option.props('help'),
        ]),
    ).toEqual([
      ['Anthropic', true, 'Serves 1 model'],
      ['Bedrock', false, 'Serves 1 model'],
      ['Fireworks', true, 'Serves 3 models'],
      ['Gemini Enterprise Agent Platform', true, 'Serves 2 models'],
      ['OpenAI', true, 'Serves 1 model'],
    ]);
  });

  it('emits the provider and whether it is allowed', () => {
    createComponent();
    wrapper.findAllComponents(RuleCheckbox).at(0).vm.$emit('change', false);

    expect(wrapper.emitted('change')).toEqual([['Anthropic', false]]);
  });
});
