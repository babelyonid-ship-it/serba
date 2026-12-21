import { shallowMount } from '@vue/test-utils';
import DesignDisclosure from '~/vue_shared/components/design_management/design_disclosure.vue';

describe('Design Disclosure', () => {
  let wrapper;

  const findDisclosure = () => wrapper.find('.design-disclosure');

  function createComponent({ open = true } = {}) {
    wrapper = shallowMount(DesignDisclosure, {
      propsData: {
        open,
      },
    });
  }

  describe('when open prop is true', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the disclosure', () => {
      expect(findDisclosure().exists()).toBe(true);
    });
  });

  describe('when open prop is false', () => {
    beforeEach(() => {
      createComponent({ open: false });
    });

    it('does not render the disclosure', () => {
      expect(findDisclosure().exists()).toBe(false);
    });
  });
});
