import { GlAlert, GlLoadingIcon } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';

import FormStatus from 'ee/groups/settings/compliance_frameworks/components/form_status.vue';

describe('FormStatus', () => {
  let wrapper;

  const findAlert = () => wrapper.findComponent(GlAlert);
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findDefaultSlot = () => wrapper.find('[data-testid="default-slot"]');

  function createComponent(props = {}) {
    return shallowMount(FormStatus, {
      propsData: {
        ...props,
      },
      slots: {
        default: '<span data-testid="default-slot">Form</span>',
      },
      stubs: {
        GlLoadingIcon,
      },
    });
  }

  describe('Error alert', () => {
    describe('when an error is passed in', () => {
      const error = 'Bad things happened';

      beforeEach(() => {
        wrapper = createComponent({ error });
      });

      it('shows the alert', () => {
        expect(findAlert().text()).toBe(error);
        expect(findDefaultSlot().exists()).toBe(true);
      });
    });
  });

  describe('Loading', () => {
    describe('when loading is passed in', () => {
      beforeEach(() => {
        wrapper = createComponent({ loading: true });
      });

      it('shows the loading icon', () => {
        expect(findLoadingIcon().exists()).toBe(true);
        expect(findDefaultSlot().exists()).toBe(false);
      });
    });
  });

  describe('Default slot', () => {
    it('shows by default', () => {
      wrapper = createComponent();

      expect(findDefaultSlot().exists()).toBe(true);
    });
  });
});
