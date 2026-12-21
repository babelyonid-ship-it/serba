import { GlCollapsibleListbox, GlFormGroup } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import PipelineEventsConfiguration from 'ee/ai/duo_agents_platform/pages/flow_triggers/components/event_configurations/pipeline_events_configuration.vue';
import { buildPipelineHooksFilter } from 'ee_jest/ai/duo_agents_platform/mock_data';

describe('PipelineEventsConfiguration', () => {
  let wrapper;

  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findFormGroup = () => wrapper.findComponent(GlFormGroup);

  const filterFor = (value) => buildPipelineHooksFilter({ value });

  const createWrapper = (props = {}) => {
    wrapper = shallowMountExtended(PipelineEventsConfiguration, {
      propsData: { value: {}, ...props },
    });
  };

  describe('rendering', () => {
    it('renders the multi-select listbox with the four pipeline statuses', () => {
      createWrapper();

      expect(findListbox().exists()).toBe(true);
      expect(findListbox().props('multiple')).toBe(true);
      expect(findListbox().props('items')).toEqual([
        { text: 'Running', value: 'running' },
        { text: 'Passed', value: 'success' },
        { text: 'Failed', value: 'failed' },
        { text: 'Canceled', value: 'canceled' },
      ]);
    });

    describe('when no statuses are selected', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('shows placeholder toggle text', () => {
        expect(findListbox().props('toggleText')).toBe('Select pipeline events');
      });
    });

    describe('when statuses are selected', () => {
      beforeEach(() => {
        createWrapper({ value: filterFor(['failed', 'canceled']) });
      });

      it('shows joined status labels as toggle text', () => {
        expect(findListbox().props('toggleText')).toBe('Failed, Canceled');
      });
    });

    it('pre-selects existing statuses from the filter prop', () => {
      createWrapper({ value: filterFor(['running']) });

      expect(findListbox().props('selected')).toEqual(['running']);
    });
  });

  describe('selecting statuses', () => {
    describe('when statuses are selected', () => {
      beforeEach(() => {
        createWrapper();
        findListbox().vm.$emit('select', ['failed', 'success']);
      });

      it('emits an input event with a filter', () => {
        expect(wrapper.emitted('input')).toEqual([[filterFor(['failed', 'success'])]]);
      });
    });

    describe('when all statuses are deselected', () => {
      beforeEach(() => {
        createWrapper({ value: filterFor(['failed']) });
        findListbox().vm.$emit('select', []);
      });

      it('emits a filter without the pipeline_hooks scope', () => {
        expect(wrapper.emitted('input')).toEqual([[{}]]);
      });
    });

    describe('when updating pipeline_hooks', () => {
      const otherScope = { other_hooks: { rules: [] } };

      beforeEach(() => {
        createWrapper({ value: { ...otherScope, ...filterFor(['failed']) } });
        findListbox().vm.$emit('select', ['success']);
      });

      it('preserves other scopes in the filter', () => {
        expect(wrapper.emitted('input')).toEqual([[{ ...otherScope, ...filterFor(['success']) }]]);
      });
    });
  });

  describe('invalidFeedback prop', () => {
    describe('when invalidFeedback is null', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('keeps the form group valid and hides the message', () => {
        expect(findFormGroup().attributes('state')).toBe('true');
        expect(findFormGroup().attributes('invalid-feedback')).toBeUndefined();
        expect(findListbox().props('state')).toBe(true);
      });
    });

    describe('when invalidFeedback is set', () => {
      const message = 'Select at least one pipeline event.';

      beforeEach(() => {
        createWrapper({ invalidFeedback: message });
      });

      it('marks the form group invalid and shows the message', () => {
        expect(findFormGroup().attributes('state')).toBeUndefined();
        expect(findFormGroup().props('invalidFeedback')).toBe(message);
        expect(findListbox().props('state')).toBe(false);
      });
    });
  });
});
