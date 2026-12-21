import { nextTick } from 'vue';
import { GlCollapse } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SastScanner from 'ee/security_orchestration/components/policy_editor/scan_result/rule/scanners/sast_scanner.vue';
import ScannerHeader from 'ee/security_orchestration/components/policy_editor/scan_result/rule/scanners/scanner_header.vue';
import SeverityFilter from 'ee/security_orchestration/components/policy_editor/scan_result/rule/scan_filters/severity_filter.vue';
import StatusFilters from 'ee/security_orchestration/components/policy_editor/scan_result/rule/scan_filters/status_filters.vue';
import AttributeFilter from 'ee/security_orchestration/components/policy_editor/scan_result/rule/scan_filters/attribute_filter.vue';
import ScanFilterSelector from 'ee/security_orchestration/components/policy_editor/scan_filter_selector.vue';
import VulnerabilitiesAllowedSection from 'ee/security_orchestration/components/policy_editor/scan_result/rule/scanners/vulnerabilities_allowed_section.vue';
import {
  FALSE_POSITIVE,
  STATUS,
  NEWLY_DETECTED,
  PREVIOUSLY_EXISTING,
} from 'ee/security_orchestration/components/policy_editor/scan_result/rule/scan_filters/constants';

describe('SastScanner', () => {
  let wrapper;

  const defaultRule = {
    type: 'scan_finding',
    branches: [],
    scanners: ['sast'],
    vulnerabilities_allowed: 0,
    severity_levels: [],
    vulnerability_states: [],
  };

  const createComponent = (scanner = defaultRule, options = {}) => {
    wrapper = shallowMountExtended(SastScanner, {
      propsData: {
        scanner,
        ...options,
      },
    });
  };

  const findCollapse = () => wrapper.findComponent(GlCollapse);
  const findScannerHeader = () => wrapper.findComponent(ScannerHeader);
  const findSeverityFilter = () => wrapper.findComponent(SeverityFilter);
  const findStatusFilters = () => wrapper.findComponent(StatusFilters);
  const findAttributeFilter = () => wrapper.findComponent(AttributeFilter);
  const findFilterSelector = () => wrapper.findComponent(ScanFilterSelector);
  const findVulnerabilitiesAllowedSection = () =>
    wrapper.findComponent(VulnerabilitiesAllowedSection);

  describe('rendering', () => {
    it('renders all components correctly', () => {
      createComponent();

      expect(findCollapse().exists()).toBe(true);
      expect(findScannerHeader().exists()).toBe(true);
      expect(findSeverityFilter().exists()).toBe(true);
      expect(findAttributeFilter().exists()).toBe(true);
      expect(findAttributeFilter().props('attribute')).toBe(FALSE_POSITIVE);
      expect(findAttributeFilter().props('operatorValue')).toBe(false);
      expect(findAttributeFilter().props('disabled')).toBe(true);
      expect(findAttributeFilter().props('showRemoveButton')).toBe(false);
      expect(findFilterSelector().exists()).toBe(true);
    });
  });

  describe('existing rule', () => {
    const ruleWithValues = {
      ...defaultRule,
      vulnerabilities_allowed: 5,
      severity_levels: ['high', 'critical'],
      branch_exceptions: ['main'],
      vulnerability_states: ['detected', 'confirmed'],
      vulnerability_attributes: {
        [FALSE_POSITIVE]: true,
      },
    };

    beforeEach(() => {
      createComponent(ruleWithValues);
    });

    it('passes severity levels to severity filter', () => {
      expect(findSeverityFilter().props('selected')).toEqual(['high', 'critical']);
    });

    describe('when vulnerability states are present', () => {
      it('renders status filters', () => {
        expect(findStatusFilters().exists()).toBe(true);
      });
    });

    it('renders attribute filter with false_positive attribute', () => {
      expect(findAttributeFilter().exists()).toBe(true);
      expect(findAttributeFilter().props('attribute')).toBe(FALSE_POSITIVE);
      expect(findAttributeFilter().props('operatorValue')).toBe(true);
    });
  });

  describe('events', () => {
    beforeEach(() => {
      createComponent();
    });

    describe('when severity levels change', () => {
      it('emits changed event', () => {
        const severityLevels = ['critical'];

        findSeverityFilter().vm.$emit('input', severityLevels);

        expect(wrapper.emitted('changed')).toHaveLength(1);
        expect(wrapper.emitted('changed')[0][0]).toMatchObject({
          severity_levels: severityLevels,
        });
      });
    });

    describe('status filters', () => {
      beforeEach(() => {
        createComponent({
          ...defaultRule,
          vulnerability_states: ['detected'],
        });
      });

      describe('when status filters change', () => {
        it('emits changed event', () => {
          const payload = { [NEWLY_DETECTED]: ['new_needs_triage'] };

          findStatusFilters().vm.$emit('input', payload);

          expect(wrapper.emitted('changed')).toHaveLength(1);
          expect(wrapper.emitted('changed')[0][0]).toHaveProperty('vulnerability_states');
        });
      });

      describe('when status group changes', () => {
        it('emits changed event', () => {
          const payload = {
            [NEWLY_DETECTED]: ['new_needs_triage'],
            [PREVIOUSLY_EXISTING]: null,
          };

          findStatusFilters().vm.$emit('change-status-group', payload);

          expect(wrapper.emitted('changed')).toHaveLength(1);
          expect(wrapper.emitted('changed')[0][0]).toHaveProperty('vulnerability_states');
        });
      });

      describe('when remove is triggered', () => {
        it('removes status filter', () => {
          findStatusFilters().vm.$emit('remove', NEWLY_DETECTED);

          expect(wrapper.emitted('changed')).toHaveLength(1);
        });
      });
    });

    describe('attribute filter', () => {
      beforeEach(() => {
        createComponent({
          ...defaultRule,
          vulnerability_attributes: {
            [FALSE_POSITIVE]: true,
          },
        });
      });

      describe('when attribute filter value changes', () => {
        it('emits changed event', () => {
          findAttributeFilter().vm.$emit('input', false);

          expect(wrapper.emitted('changed')).toHaveLength(1);
          expect(wrapper.emitted('changed')[0][0]).toMatchObject({
            vulnerability_attributes: {
              [FALSE_POSITIVE]: false,
            },
          });
        });
      });
    });
  });

  describe('selecting filter', () => {
    beforeEach(() => {
      createComponent();
    });

    describe('when selected', () => {
      it('adds new status filter', async () => {
        expect(findFilterSelector().props('selected')[NEWLY_DETECTED]).toBe(true);

        findFilterSelector().vm.$emit('select', STATUS);
        await nextTick();

        expect(findFilterSelector().props('selected')[PREVIOUSLY_EXISTING]).toBe(true);
      });
    });
  });

  describe('filter selector disabled state', () => {
    describe('when no filters are selected', () => {
      beforeEach(() => {
        createComponent();
      });

      it('is not disabled', () => {
        expect(findFilterSelector().props('shouldDisableFilter')(STATUS)).toBe(false);
      });
    });

    describe('when one status is selected', () => {
      beforeEach(() => {
        createComponent({
          ...defaultRule,
          vulnerability_states: ['detected'],
        });
      });

      it('status is not disabled', () => {
        expect(findFilterSelector().props('shouldDisableFilter')(STATUS)).toBe(false);
      });
    });

    describe('when both statuses are selected', () => {
      beforeEach(() => {
        createComponent({
          ...defaultRule,
          vulnerability_states: ['new_needs_triage', 'detected'],
        });
      });

      it('status is disabled', () => {
        expect(findFilterSelector().props('shouldDisableFilter')(STATUS)).toBe(true);
      });
    });
  });

  describe('scan filter selector', () => {
    describe('when no filters are selected', () => {
      beforeEach(() => {
        createComponent();
      });

      it('passes correct filter state', () => {
        expect(findFilterSelector().props('selected')).toMatchObject({
          [STATUS]: false,
        });
      });
    });

    describe('when status filter is selected', () => {
      beforeEach(() => {
        createComponent({
          ...defaultRule,
          vulnerability_states: ['new_needs_triage', 'detected'],
        });
      });

      it('passes correct filter state', () => {
        expect(findFilterSelector().props('selected')[STATUS]).toBe(true);
      });
    });

    it('only shows STATUS filter option', () => {
      createComponent();

      expect(findFilterSelector().props('filters')).toHaveLength(1);
      expect(findFilterSelector().props('filters')[0].value).toBe(STATUS);
    });
  });

  describe('vulnerabilities allowed section', () => {
    it('renders VulnerabilitiesAllowedSection component', () => {
      createComponent();

      expect(findVulnerabilitiesAllowedSection().exists()).toBe(true);
    });

    it('passes correct vulnerabilitiesAllowed value from scanner prop', () => {
      createComponent({ ...defaultRule, vulnerabilities_allowed: 5 });

      expect(findVulnerabilitiesAllowedSection().props('vulnerabilitiesAllowed')).toBe(5);
    });

    describe('when input changes', () => {
      beforeEach(() => {
        createComponent();
      });

      it('emits changed with updated vulnerabilities_allowed', () => {
        findVulnerabilitiesAllowedSection().vm.$emit('input', 3);

        expect(wrapper.emitted('changed')).toHaveLength(1);
        expect(wrapper.emitted('changed')[0][0]).toMatchObject({
          vulnerabilities_allowed: 3,
        });
      });
    });
  });

  describe('collapse behavior', () => {
    describe('when header emits toggle', () => {
      beforeEach(() => {
        createComponent();
      });

      it('toggles collapse', async () => {
        expect(findCollapse().props('visible')).toBe(true);

        findScannerHeader().vm.$emit('toggle');
        await nextTick();

        expect(findCollapse().props('visible')).toBe(false);
      });
    });
  });

  describe('remove scanner', () => {
    it('passes showRemoveButton prop to scanner header', () => {
      createComponent();

      expect(findScannerHeader().props('showRemoveButton')).toBe(true);
    });

    describe('when scanner header emits remove', () => {
      beforeEach(() => {
        createComponent();
      });

      it('emits remove event', () => {
        findScannerHeader().vm.$emit('remove');

        expect(wrapper.emitted('remove')).toHaveLength(1);
      });
    });
  });

  describe('default configuration badge', () => {
    describe('when provided', () => {
      beforeEach(() => {
        createComponent(defaultRule, { isDefaultConfiguration: true });
      });

      it('passes isDefaultConfiguration to scanner header', () => {
        expect(findScannerHeader().props('isDefaultConfiguration')).toBe(true);
      });
    });

    it('passes false isDefaultConfiguration by default', () => {
      createComponent();

      expect(findScannerHeader().props('isDefaultConfiguration')).toBe(false);
    });

    describe('when showDefaultRuleBadge is provided', () => {
      beforeEach(() => {
        createComponent(defaultRule, { showDefaultRuleBadge: true });
      });

      it('passes showDefaultRuleBadge to scanner header', () => {
        expect(findScannerHeader().props('showDefaultRuleBadge')).toBe(true);
      });
    });

    it('does not show default rule badge by default', () => {
      createComponent();

      expect(findScannerHeader().props('showDefaultRuleBadge')).toBe(false);
    });

    describe('when scanner header emits reset', () => {
      beforeEach(() => {
        createComponent(defaultRule, { isDefaultConfiguration: false });
      });

      it('emits reset event', () => {
        findScannerHeader().vm.$emit('reset');

        expect(wrapper.emitted('reset')).toHaveLength(1);
      });
    });
  });
});
