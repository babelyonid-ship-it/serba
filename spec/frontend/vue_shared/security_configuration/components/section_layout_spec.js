import { mount } from '@vue/test-utils';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';
import SectionLayout from '~/vue_shared/security_configuration/components/section_layout.vue';
import SectionLoader from '~/vue_shared/security_configuration/components/section_loader.vue';

describe('Section Layout component', () => {
  let wrapper;

  const createComponent = (
    propsData,
    scopedSlots = {
      description: '<span>foo</span>',
      features: '<span>bar</span>',
    },
  ) => {
    wrapper = extendedWrapper(
      mount(SectionLayout, {
        propsData,
        scopedSlots,
      }),
    );
  };

  const findHeading = () => wrapper.find('h2');
  const findLoader = () => wrapper.findComponent(SectionLoader);

  describe('basic structure', () => {
    beforeEach(() => {
      createComponent({ heading: 'testheading' });
    });

    const slots = {
      description: 'foo',
      features: 'bar',
    };

    it('should render the heading passed in as a prop', () => {
      expect(findHeading().exists()).toBe(true);
      expect(findHeading().text()).toBe('testheading');
    });

    describe('when no heading prop is passed', () => {
      beforeEach(() => {
        createComponent({}, { heading: '<span>custom heading</span>' });
      });

      it('should render slot content', () => {
        expect(findHeading().exists()).toBe(false);
        expect(wrapper.text()).toBe('custom heading');
      });
    });

    Object.keys(slots).forEach((slot) => {
      it('renders the slots', () => {
        const slotContent = slots[slot];
        createComponent({ heading: '' });
        expect(wrapper.text()).toContain(slotContent);
      });
    });
  });

  describe('loading state', () => {
    describe('when loading', () => {
      beforeEach(() => {
        createComponent({ heading: 'testheading', isLoading: true });
      });

      it('should show loaders', () => {
        expect(findLoader().exists()).toBe(true);
      });
    });
  });
});
