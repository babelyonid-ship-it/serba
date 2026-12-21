import { mountExtended } from 'helpers/vue_test_utils_helper';
import FamiliesSettingsSection from 'ee/ai/model_governance/components/families_settings_section.vue';
import RuleCheckbox from 'ee/ai/model_governance/components/rule_checkbox.vue';
import { mockModels } from '../mock_data';

describe('FamiliesSettingsSection', () => {
  let wrapper;

  const createComponent = (models = mockModels) => {
    wrapper = mountExtended(FamiliesSettingsSection, {
      propsData: { models, blockedFamilies: ['GPT'] },
    });
  };

  const options = () =>
    wrapper
      .findAllComponents(RuleCheckbox)
      .wrappers.map((option) => [
        option.props('label'),
        option.props('checked'),
        option.props('help'),
      ]);

  it('lists every family in the roster A to Z with its model count, ticking the allowed ones', () => {
    createComponent([...mockModels, { ...mockModels[0], baseModel: 'claude_x', name: 'Claude X' }]);

    expect(options()).toEqual([
      ['Claude', true, '2 models'],
      ['Codestral', true, '1 model'],
      ['Gemini', true, '1 model'],
      ['GLM', true, '1 model'],
      ['GPT', false, '1 model'],
      ['Kimi', true, '1 model'],
    ]);
  });

  it('leaves out models with no family', () => {
    createComponent([{ ...mockModels[0], family: null }]);

    expect(options()).toEqual([]);
  });

  it('emits the family and whether it is allowed', () => {
    createComponent();
    wrapper.findAllComponents(RuleCheckbox).at(0).vm.$emit('change', false);

    expect(wrapper.emitted('change')).toEqual([['Claude', false]]);
  });
});
