import { mountExtended } from 'helpers/vue_test_utils_helper';
import ProvenanceSettingsSection from 'ee/ai/model_governance/components/provenance_settings_section.vue';
import RuleCheckbox from 'ee/ai/model_governance/components/rule_checkbox.vue';
import { mockModels } from '../mock_data';

describe('ProvenanceSettingsSection', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = mountExtended(ProvenanceSettingsSection, {
      propsData: { models: mockModels, excludedCountries: ['CN'], ...props },
    });
  };

  const options = () =>
    wrapper.findAllComponents(RuleCheckbox).wrappers.map((option) => option.props());

  describe('when excluded', () => {
    it('offers China, then United States, checked', () => {
      createComponent();

      expect(options().map(({ label, checked }) => [label, checked])).toEqual([
        ['Exclude models developed in China', true],
        ['Exclude models developed in the United States', false],
      ]);
    });
  });

  describe('when there are three or fewer', () => {
    it('lists the models a country covers', () => {
      createComponent();

      expect(options()[0].help).toBe('Kimi K3, GLM 5.3');
    });
  });

  describe('when there are more than three', () => {
    it('counts the models', () => {
      const models = [1, 2, 3, 4].map((n) => ({
        ...mockModels[0],
        name: `M${n}`,
        baseModel: `m${n}`,
      }));
      createComponent({ models });

      expect(options()[1].help).toBe('4 models');
    });
  });

  it('emits the country and its new state', () => {
    createComponent();
    wrapper.findAllComponents(RuleCheckbox).at(1).vm.$emit('change', true);

    expect(wrapper.emitted('change')).toEqual([['US', true]]);
  });
});
