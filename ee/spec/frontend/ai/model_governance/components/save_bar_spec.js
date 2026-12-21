import { GlButton } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import SaveBar from 'ee/ai/model_governance/components/save_bar.vue';

describe('SaveBar', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = mountExtended(SaveBar, {
      propsData: {
        dirty: false,
        saving: false,
        afterAllowed: 3,
        nowAllowed: 4,
        total: 6,
        ...props,
      },
    });
  };

  const buttons = () => wrapper.findAllComponents(GlButton);

  describe('when clean', () => {
    it('says everything is saved and disables both buttons', () => {
      createComponent();

      expect(wrapper.findByTestId('save-state').text()).toBe('All changes saved.');
      expect(buttons().wrappers.map((button) => button.props('disabled'))).toEqual([true, true]);
    });
  });

  describe('when dirty', () => {
    it('counts a single model in the singular', () => {
      createComponent({ dirty: true, afterAllowed: 1, nowAllowed: 1, total: 1 });

      expect(wrapper.findByTestId('save-state').text()).toBe(
        'Unsaved changes. After you save: 1 of 1 model allowed (now 1).',
      );
    });

    it('shows the counts before and after', () => {
      createComponent({ dirty: true });

      expect(wrapper.findByTestId('save-state').text()).toBe(
        'Unsaved changes. After you save: 3 of 6 models allowed (now 4).',
      );
      expect(buttons().wrappers.map((button) => button.props('disabled'))).toEqual([false, false]);
    });
  });

  it('keeps the unsaved text and shows the button loading while saving', () => {
    createComponent({ dirty: true, saving: true });

    expect(wrapper.findByTestId('save-state').text()).toContain('Unsaved changes.');
    expect(buttons().at(0).props('loading')).toBe(true);
    expect(buttons().wrappers.map((button) => button.props('disabled'))).toEqual([true, true]);
  });

  it.each(['save', 'cancel'])('emits %s', async (event) => {
    createComponent({ dirty: true });
    await wrapper.findByTestId(`${event}-button`).trigger('click');

    expect(wrapper.emitted(event)).toHaveLength(1);
  });
});
