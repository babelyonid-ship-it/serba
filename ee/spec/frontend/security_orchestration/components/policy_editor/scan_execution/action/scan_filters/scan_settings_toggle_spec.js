import { GlToggle } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SectionLayout from 'ee/security_orchestration/components/policy_editor/section_layout.vue';
import ScanSettingsToggle from 'ee/security_orchestration/components/policy_editor/scan_execution/action/scan_filters/scan_settings_toggle.vue';

describe('ScanSettingsToggle', () => {
  let wrapper;

  const createComponent = (propsData = {}) => {
    wrapper = shallowMountExtended(ScanSettingsToggle, {
      propsData,
      stubs: {
        SectionLayout,
      },
    });
  };

  const findToggle = () => wrapper.findComponent(GlToggle);

  it('renders toggle with default value', () => {
    createComponent();
    expect(findToggle().props('value')).toBe(false);
  });

  it('renders toggle with selected value', () => {
    createComponent({ selected: true });
    expect(findToggle().props('value')).toBe(true);
  });

  it('renders correct toggle label and description', () => {
    createComponent();
    expect(findToggle().props('labelPosition')).toBe('hidden');
    expect(wrapper.text()).toContain('Ignore default CI configuration for before/after script');
    expect(wrapper.text()).toContain(
      'Prevents project before script and after script from interfering with scan execution.',
    );
  });

  describe('when toggle is enabled', () => {
    beforeEach(() => {
      createComponent();
    });

    it('emits "input" event', () => {
      expect(wrapper.emitted('input')).toEqual(undefined);
      expect(wrapper.emitted('remove')).toEqual(undefined);

      findToggle().vm.$emit('change', true);

      expect(wrapper.emitted('input')).toEqual([
        [{ scan_settings: { ignore_default_before_after_script: true } }],
      ]);
      expect(wrapper.emitted('remove')).toEqual(undefined);
    });
  });

  describe('when toggle is disabled', () => {
    beforeEach(() => {
      createComponent({ selected: true });
    });

    it('emits "remove" event', () => {
      expect(wrapper.emitted('input')).toEqual(undefined);
      expect(wrapper.emitted('remove')).toEqual(undefined);

      findToggle().vm.$emit('change', false);

      expect(wrapper.emitted('input')).toEqual(undefined);
      expect(wrapper.emitted('remove')).toEqual([[]]);
    });
  });
});
