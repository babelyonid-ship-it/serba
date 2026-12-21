import { GlCollapsibleListbox, GlListboxItem } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import { POLICY_TYPE_FILTER_OPTIONS } from 'ee/security_orchestration/components/policies/constants';
import TypeFilter from 'ee/security_orchestration/components/policies/filters/type_filter.vue';

describe('TypeFilter component', () => {
  let wrapper;

  const createWrapper = ({ value = '', features = {} } = {}) => {
    wrapper = shallowMount(TypeFilter, {
      propsData: {
        value,
      },
      provide: {
        features,
      },
      stubs: {
        GlCollapsibleListbox,
      },
    });
  };

  const findToggle = () => wrapper.findComponent(GlCollapsibleListbox);

  describe('standard policy type', () => {
    it('passes correct options to listbox without dependency firewall feature flag', () => {
      createWrapper();

      const expectedOptions = Object.values(POLICY_TYPE_FILTER_OPTIONS).filter(
        ({ value }) => value !== POLICY_TYPE_FILTER_OPTIONS.DEPENDENCY_FIREWALL.value,
      );
      expect(findToggle().props('items')).toMatchObject(expectedOptions);
    });

    describe('when feature flag is enabled', () => {
      beforeEach(() => {
        createWrapper({ features: { dependency_firewall_access: true } });
      });

      it('passes all options including dependency firewall', () => {
        expect(findToggle().props('items')).toMatchObject(
          Object.values({ ...POLICY_TYPE_FILTER_OPTIONS }),
        );
      });
    });

    describe.each`
      value                                              | expectedToggleText
      ${POLICY_TYPE_FILTER_OPTIONS.ALL.value}            | ${POLICY_TYPE_FILTER_OPTIONS.ALL.text}
      ${POLICY_TYPE_FILTER_OPTIONS.SCAN_EXECUTION.value} | ${POLICY_TYPE_FILTER_OPTIONS.SCAN_EXECUTION.text}
    `('when value is "$value"', ({ value, expectedToggleText }) => {
      beforeEach(() => {
        createWrapper({ value });
      });

      it('selects the correct option', () => {
        expect(findToggle().props('toggleText')).toBe(expectedToggleText);
        expect(findToggle().attributes('aria-label')).toBe(
          `Select type, currently selected: ${expectedToggleText}`,
        );
      });
    });

    it('displays the "All policies" option first', () => {
      createWrapper();

      expect(wrapper.findAllComponents(GlListboxItem).at(0).text()).toBe(
        POLICY_TYPE_FILTER_OPTIONS.ALL.text,
      );
    });

    describe('when an option is selected', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('emits an event', () => {
        expect(wrapper.emitted('input')).toBeUndefined();

        findToggle().vm.$emit('select', POLICY_TYPE_FILTER_OPTIONS.SCAN_EXECUTION.value);

        expect(wrapper.emitted('input')).toEqual([
          [POLICY_TYPE_FILTER_OPTIONS.SCAN_EXECUTION.value],
        ]);
      });
    });
  });
});
