import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import PipelineSourceSelector from 'ee/security_orchestration/components/policy_editor/scan_execution/rule/pipeline_source_selector.vue';
import RuleMultiSelect from 'ee/security_orchestration/components/policy_editor/rule_multi_select.vue';
import {
  PIPELINE_SOURCE_OPTIONS,
  TARGETS_BRANCHES_PIPELINE_SOURCE_OPTIONS,
} from 'ee/security_orchestration/components/policy_editor/scan_execution/constants';

describe('PipelineSourceSelector', () => {
  let wrapper;

  const createComponent = ({ showAllSources = true, pipelineSources = {} } = {}) => {
    wrapper = shallowMountExtended(PipelineSourceSelector, {
      propsData: {
        showAllSources,
        pipelineSources,
      },
    });
  };

  const findListbox = () => wrapper.findComponent(RuleMultiSelect);

  describe('rendering', () => {
    it('renders the dropdown with all sources by default', () => {
      createComponent();

      const listbox = findListbox();
      expect(listbox.props('items')).toEqual(PIPELINE_SOURCE_OPTIONS);
      expect(listbox.props('value')).toEqual([...Object.keys(PIPELINE_SOURCE_OPTIONS)]);
    });

    it('renders the dropdown with limited sources based on `showAllSources` prop', () => {
      createComponent({ showAllSources: false });

      const listbox = findListbox();
      expect(listbox.props('items')).toEqual(TARGETS_BRANCHES_PIPELINE_SOURCE_OPTIONS);
      expect(listbox.props('value')).toEqual([
        ...Object.keys(TARGETS_BRANCHES_PIPELINE_SOURCE_OPTIONS),
      ]);
    });

    describe('when no sources are selected', () => {
      beforeEach(() => {
        createComponent({ pipelineSources: { including: null } });
      });

      it('renders', () => {
        expect(findListbox().props('value')).toEqual([]);
      });
    });

    describe('when some sources are selected', () => {
      const selectedSources = ['web', 'api'];

      beforeEach(() => {
        createComponent({ pipelineSources: { including: selectedSources } });
      });

      it('renders', () => {
        expect(findListbox().props('value')).toEqual(selectedSources);
      });
    });
  });

  describe('user interactions', () => {
    describe('when user selects a source', () => {
      const selectedSources = ['web'];

      beforeEach(() => {
        createComponent();

        findListbox().vm.$emit('input', selectedSources);
      });

      it('emits update event with selected sources', () => {
        expect(wrapper.emitted('select')).toHaveLength(1);
        expect(wrapper.emitted('select')[0][0]).toEqual({
          pipeline_sources: { including: selectedSources },
        });
      });
    });

    it('emits update event with multiple selected sources', () => {
      createComponent({ pipelineSources: { including: ['web'] } });

      const selectedSources = ['web', 'api'];
      findListbox().vm.$emit('input', selectedSources);

      expect(wrapper.emitted('select')).toHaveLength(1);
      expect(wrapper.emitted('select')[0][0]).toEqual({
        pipeline_sources: { including: selectedSources },
      });
    });

    describe('when all sources are deselected', () => {
      beforeEach(() => {
        createComponent({ pipelineSources: { including: ['web', 'api'] } });

        findListbox().vm.$emit('input', []);
      });

      it('emits update event with empty array', () => {
        expect(wrapper.emitted('select')).toHaveLength(1);
        expect(wrapper.emitted('select')[0][0]).toEqual({
          pipeline_sources: { including: null },
        });
      });
    });

    describe('when user selects all sources', () => {
      beforeEach(() => {
        createComponent();
        const allSources = Object.keys(PIPELINE_SOURCE_OPTIONS);

        findListbox().vm.$emit('input', allSources);
      });

      it('emits remove event with all selected sources', () => {
        expect(wrapper.emitted('select')).toBe(undefined);
        expect(wrapper.emitted('remove')).toHaveLength(1);
      });
    });

    describe('when not all sources are shown', () => {
      const selectedOptions = ['push', 'merge_request_event'];

      beforeEach(() => {
        createComponent({ showAllSources: false, pipelineSources: { including: ['push'] } });

        findListbox().vm.$emit('input', selectedOptions);
      });

      it('emits update event if all sources are selected', () => {
        expect(wrapper.emitted('remove')).toBe(undefined);
        expect(wrapper.emitted('select')).toHaveLength(1);
        expect(wrapper.emitted('select')[0][0]).toEqual({
          pipeline_sources: { including: selectedOptions },
        });
      });
    });
  });
});
