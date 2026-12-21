import { GlDisclosureDropdown, GlDisclosureDropdownItem } from '@gitlab/ui';
import { nextTick } from 'vue';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import DuoCodeReviewLevelDropdown from '~/sidebar/components/reviewers/duo_code_review_level_dropdown.vue';

describe('DuoCodeReviewLevelDropdown', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = mountExtended(DuoCodeReviewLevelDropdown, {
      propsData: { defaultLevel: 'LITE', ...props },
      attachTo: document.body,
    });
  };

  const findDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findItems = () => wrapper.findAllComponents(GlDisclosureDropdownItem);

  it.each`
    lastLevel     | toggleText
    ${'STANDARD'} | ${'Standard'}
    ${null}       | ${'Lite'}
  `('shows $toggleText for a last level of $lastLevel', ({ lastLevel, toggleText }) => {
    createComponent({ lastLevel });

    expect(findDropdown().props()).toMatchObject({
      toggleText,
      toggleAriaLabel: `Review level: ${toggleText}`,
    });
  });

  it('marks the last and default levels', () => {
    createComponent({ lastLevel: 'STANDARD' });

    expect(findItems().wrappers.map((item) => item.text().replace(/\s+/g, ' '))).toEqual([
      'Lite Default Fast review for routine changes',
      'Standard Beta Last run Thorough review for complex changes, including more of the codebase',
    ]);
  });

  it('emits the selected level', () => {
    createComponent();

    findDropdown().props('items')[0].action();

    expect(wrapper.emitted('select')).toEqual([['LITE']]);
  });

  it('disables the dropdown', () => {
    createComponent({ disabled: true });

    expect(findDropdown().props('disabled')).toBe(true);
  });

  describe('when the menu opens', () => {
    beforeEach(() => {
      createComponent();
      findDropdown().vm.$emit('shown');
    });

    it('emits shown', () => {
      expect(wrapper.emitted('shown')).toHaveLength(1);
    });
  });

  describe('Standard review hotspot', () => {
    const findHotspot = () => wrapper.findByTestId('duo-standard-review-hotspot');
    const findToggle = () => wrapper.find('button');

    it('is hidden by default', async () => {
      createComponent();
      await nextTick();

      expect(findHotspot().exists()).toBe(false);
      expect(findToggle().attributes('aria-describedby')).toBeUndefined();
    });

    describe('when shown', () => {
      beforeEach(async () => {
        createComponent({ showStandardPromo: true });
        await nextTick();
      });

      it('shows the hotspot', () => {
        expect(findHotspot().exists()).toBe(true);
      });

      it('describes the toggle for screen readers', () => {
        const descriptionId = findToggle().attributes('aria-describedby');

        expect(wrapper.find(`#${descriptionId}`).text()).toBe(
          'New: Standard reviews are available in beta.',
        );
      });

      describe('when hidden again', () => {
        beforeEach(async () => {
          await wrapper.setProps({ showStandardPromo: false });
          await nextTick();
        });

        it('removes the hotspot and its description', () => {
          expect(findHotspot().exists()).toBe(false);
          expect(findToggle().attributes('aria-describedby')).toBeUndefined();
        });
      });
    });
  });
});
