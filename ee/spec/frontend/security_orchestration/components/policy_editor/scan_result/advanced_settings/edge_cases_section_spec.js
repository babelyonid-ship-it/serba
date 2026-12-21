import { nextTick } from 'vue';
import { shallowMount } from '@vue/test-utils';
import { GlFormCheckbox, GlPopover, GlFormInput, GlFormGroup } from '@gitlab/ui';
import EdgeCasesSection from 'ee/security_orchestration/components/policy_editor/scan_result/advanced_settings/edge_cases_section.vue';

describe('EdgeCasesSection', () => {
  let wrapper;

  const createComponent = (propsData = {}) => {
    wrapper = shallowMount(EdgeCasesSection, {
      propsData: { policyTuning: { unblock_rules_using_execution_policies: false }, ...propsData },
    });
  };

  const findUnblockRulesCheckbox = () => wrapper.findAllComponents(GlFormCheckbox).at(0);
  const findTimeWindowCheckbox = () => wrapper.findAllComponents(GlFormCheckbox).at(1);
  const findPopover = () => wrapper.findComponent(GlPopover);

  const findTimeWindowInput = () => wrapper.findComponent(GlFormInput);
  const findTimeWindowGroup = () => wrapper.findComponent(GlFormGroup);

  describe('default state when edge cases setting is not selected', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the unblock rules checkbox', () => {
      expect(findUnblockRulesCheckbox().text()).toContain(
        'Make approval rules optional using execution policies',
      );
      expect(findUnblockRulesCheckbox().attributes('checked')).toBeUndefined();
    });

    it('renders the popover', () => {
      expect(findPopover().exists()).toBe(true);
    });

    describe('when unblock rules checkbox is clicked', () => {
      beforeEach(() => {
        findUnblockRulesCheckbox().vm.$emit('change', true);
      });

      it('emits', () => {
        expect(wrapper.emitted('changed')).toEqual([
          ['policy_tuning', { unblock_rules_using_execution_policies: true }],
        ]);
      });
    });
  });

  describe('when edge cases setting is selected', () => {
    describe('when YAML value is enabled', () => {
      beforeEach(() => {
        createComponent({ policyTuning: { unblock_rules_using_execution_policies: true } });
      });

      it('renders the selected unblock rules checkbox', () => {
        expect(findUnblockRulesCheckbox().attributes('checked')).toBe('true');
      });
    });
  });

  describe('time window feature', () => {
    describe('with the default policy tuning', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders time window checkbox', () => {
        expect(findTimeWindowCheckbox().exists()).toBe(true);
        expect(findTimeWindowCheckbox().text()).toContain(
          'Use time window for target pipeline comparison',
        );
      });
    });

    describe('when time window is enabled', () => {
      beforeEach(() => {
        createComponent({ policyTuning: { security_report_time_window: 60 } });
      });

      it('renders time window input', () => {
        expect(findTimeWindowInput().exists()).toBe(true);
        expect(findTimeWindowGroup().exists()).toBe(true);
        expect(findTimeWindowInput().attributes('value')).toBe('60');
      });
    });

    describe('when time window is not enabled', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render time window input', () => {
        expect(findTimeWindowInput().exists()).toBe(false);
        expect(findTimeWindowGroup().exists()).toBe(false);
      });
    });

    describe('when checkbox is checked', () => {
      beforeEach(async () => {
        createComponent();
        findTimeWindowCheckbox().vm.$emit('change', true);
        await nextTick();
      });

      it('enables time window', () => {
        expect(findTimeWindowInput().exists()).toBe(true);
        expect(wrapper.emitted('changed')).toEqual([
          [
            'policy_tuning',
            { unblock_rules_using_execution_policies: false, security_report_time_window: 1 },
          ],
        ]);
      });
    });

    describe('when checkbox is unchecked', () => {
      beforeEach(async () => {
        createComponent({ policyTuning: { security_report_time_window: 60 } });
        findTimeWindowCheckbox().vm.$emit('change', false);
        await nextTick();
      });

      it('disables time window', () => {
        expect(findTimeWindowInput().exists()).toBe(false);
        expect(wrapper.emitted('changed')).toEqual([
          ['policy_tuning', { security_report_time_window: undefined }],
        ]);
      });
    });

    describe('when time window input value changes', () => {
      beforeEach(() => {
        createComponent({ policyTuning: { security_report_time_window: 60 } });
        findTimeWindowInput().vm.$emit('input', '120');
      });

      it('emits', () => {
        expect(wrapper.emitted('changed')).toEqual([
          ['policy_tuning', { security_report_time_window: 120 }],
        ]);
      });
    });

    it('validates time window input range', () => {
      createComponent({ policyTuning: { security_report_time_window: 60 } });
      findTimeWindowInput().vm.$emit('input', '0');
      expect(wrapper.emitted('changed')).toBeUndefined();

      findTimeWindowInput().vm.$emit('input', '10081');
      expect(wrapper.emitted('changed')).toBeUndefined();
    });
  });
});
