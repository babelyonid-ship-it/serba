import { mountExtended } from 'helpers/vue_test_utils_helper';
import RuleCheckbox from 'ee/ai/model_governance/components/rule_checkbox.vue';

describe('RuleCheckbox', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = mountExtended(RuleCheckbox, {
      propsData: { label: 'OpenAI', help: 'Serves 2 models', checked: true, ...props },
    });
  };

  const findInput = () => wrapper.find('input[type="checkbox"]');

  it('names the checkbox with the label only and ties the help text to it', () => {
    createComponent();

    const help = wrapper.find('p');
    expect(wrapper.find('label').text()).toBe('OpenAI');
    expect(help.text()).toBe('Serves 2 models');
    expect(findInput().attributes('aria-describedby')).toBe(help.attributes('id'));
  });

  it('has no description without help text', () => {
    createComponent({ help: '' });

    expect(wrapper.find('p').exists()).toBe(false);
    expect(findInput().attributes('aria-describedby')).toBeUndefined();
  });

  it('emits the new state', async () => {
    createComponent();
    await findInput().setChecked(false);

    expect(wrapper.emitted('change')).toEqual([[false]]);
  });
});
