import { mountExtended } from 'helpers/vue_test_utils_helper';
import StepNav from '~/pipeline_wizard/components/step_nav.vue';

describe('Pipeline Wizard - Step Navigation Component', () => {
  const defaultProps = { showBackButton: true, showNextButton: true };

  let wrapper;
  let prevButton;
  let nextButton;

  const createComponent = (props = {}) => {
    wrapper = mountExtended(StepNav, {
      propsData: {
        ...defaultProps,
        ...props,
      },
    });
    prevButton = wrapper.findByTestId('back-button');
    nextButton = wrapper.findByTestId('next-button');
  };

  it.each`
    scenario                       | showBackButton | showNextButton
    ${'does not show prev button'} | ${false}       | ${false}
    ${'has prev, but not next'}    | ${true}        | ${false}
    ${'has next, but not prev'}    | ${false}       | ${true}
    ${'has both next and prev'}    | ${true}        | ${true}
  `('$scenario', ({ showBackButton, showNextButton }) => {
    createComponent({ showBackButton, showNextButton });

    expect(prevButton.exists()).toBe(showBackButton);
    expect(nextButton.exists()).toBe(showNextButton);
  });

  it('shows the expected button text', () => {
    createComponent();

    expect(prevButton.text()).toBe('Back');
    expect(nextButton.text()).toBe('Next');
  });

  describe('when clicking prev button', () => {
    beforeEach(async () => {
      createComponent();
      await prevButton.trigger('click');
    });

    it('emits "back" events', () => {
      expect(wrapper.emitted().back).toHaveLength(1);
    });
  });

  describe('when clicking next button', () => {
    beforeEach(async () => {
      createComponent();
      await nextButton.trigger('click');
    });

    it('emits "next" events', () => {
      expect(wrapper.emitted().next).toHaveLength(1);
    });
  });

  it('enables the next button if nextButtonEnabled ist set to true', () => {
    createComponent({ nextButtonEnabled: true });

    expect(nextButton.attributes('aria-disabled')).toBeUndefined();
  });

  it('disables the next button if nextButtonEnabled ist set to false', () => {
    createComponent({ nextButtonEnabled: false });

    expect(nextButton.attributes('aria-disabled')).toBe('true');
  });

  describe('when nextButtonEnabled is false', () => {
    beforeEach(() => {
      createComponent({ nextButtonEnabled: false });
    });

    it('does not emit "next" after clicking the next button', async () => {
      await nextButton.trigger('click');

      expect(wrapper.emitted().next).toBe(undefined);
    });
  });
});
