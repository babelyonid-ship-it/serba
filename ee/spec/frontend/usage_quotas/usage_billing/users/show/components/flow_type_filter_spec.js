import { GlCollapsibleListbox } from '@gitlab/ui';
import { nextTick } from 'vue';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import FlowTypeFilter from 'ee/usage_quotas/usage_billing/users/show/components/flow_type_filter.vue';

describe('FlowTypeFilter', () => {
  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;

  const mockFlowTypes = [
    { value: 'ai_catalog_agent', text: 'AI Catalog based Agent or Flow' },
    { value: 'other_ai_usage', text: 'Other AI Usage' },
    { value: 'analytics_agent', text: 'Analytics Agent' },
    { value: 'chat', text: 'Agentic Chat' },
    { value: 'code_review', text: 'Code Review Flow' },
    { value: 'code_suggestions', text: 'Code Suggestions' },
    { value: 'software_development', text: 'Software Development Flow' },
  ];

  const createComponent = (props = {}) => {
    wrapper = mountExtended(FlowTypeFilter, {
      propsData: {
        flowTypes: mockFlowTypes,
        appliedFlowTypes: [],
        ...props,
      },
    });
  };

  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);

  describe('rendering', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the collapsible listbox', () => {
      expect(findListbox().exists()).toBe(true);
    });

    it('passes flow types to listbox', () => {
      expect(findListbox().props('items')).toEqual(mockFlowTypes);
    });

    it('is not loading by default', () => {
      expect(findListbox().props('loading')).toBe(false);
    });
  });

  describe('when loading', () => {
    beforeEach(() => {
      createComponent({ loading: true });
    });

    it('sets the listbox to loading', () => {
      expect(findListbox().props('loading')).toBe(true);
    });
  });

  describe('toggle text', () => {
    describe('when no flow types are selected', () => {
      beforeEach(() => {
        createComponent();
      });

      it('shows "Any type"', () => {
        expect(findListbox().props('toggleText')).toBe('Any type');
      });
    });

    describe('when all flow types are selected', () => {
      beforeEach(() => {
        const appliedFlowTypes = mockFlowTypes.map((flowType) => flowType.value);
        createComponent({ appliedFlowTypes });
      });

      it('shows "All types"', () => {
        expect(findListbox().props('toggleText')).toBe('All types');
      });
    });

    describe('when exactly one is selected', () => {
      beforeEach(() => {
        createComponent({
          appliedFlowTypes: ['software_development'],
        });
      });

      it('shows the flow type name', () => {
        expect(findListbox().props('toggleText')).toBe('Software Development Flow');
      });
    });

    describe('when multiple flow types are selected', () => {
      beforeEach(() => {
        createComponent({
          appliedFlowTypes: ['software_development', 'code_review'],
        });
      });

      it('shows count', () => {
        expect(findListbox().props('toggleText')).toBe('2 flow types selected');
      });
    });

    describe('when selected type is not found', () => {
      beforeEach(() => {
        createComponent({
          appliedFlowTypes: ['unknown_type'],
        });
      });

      it('shows fallback text', () => {
        expect(findListbox().props('toggleText')).toBe('1 flow type selected');
      });
    });
  });

  describe('search functionality', () => {
    beforeEach(() => {
      createComponent();
    });

    it('filters flow types based on search query', async () => {
      await findListbox().vm.$emit('search', 'code');
      expect(findListbox().props('items')).toEqual([
        { value: 'code_review', text: 'Code Review Flow' },
        { value: 'code_suggestions', text: 'Code Suggestions' },
      ]);
    });

    describe('when search is empty', () => {
      beforeEach(async () => {
        await findListbox().vm.$emit('search', 'code');
        await findListbox().vm.$emit('search', '');
      });

      it('returns all flow types', () => {
        expect(findListbox().props('items')).toEqual(mockFlowTypes);
      });
    });

    it('is case insensitive', async () => {
      await findListbox().vm.$emit('search', 'SOFTWARE');
      expect(findListbox().props('items')).toEqual([
        { value: 'software_development', text: 'Software Development Flow' },
      ]);
    });

    describe('when no matches found', () => {
      beforeEach(async () => {
        await findListbox().vm.$emit('search', 'nonexistent');
      });

      it('returns empty array', () => {
        expect(findListbox().props('items')).toEqual([]);
      });
    });
  });

  describe('selection', () => {
    beforeEach(() => {
      createComponent();
    });

    it('initializes with applied flow types', () => {
      createComponent({
        appliedFlowTypes: ['software_development', 'code_review'],
      });
      expect(findListbox().props('selected')).toEqual(['software_development', 'code_review']);
    });

    describe('when appliedFlowTypes prop changes', () => {
      beforeEach(async () => {
        createComponent({
          appliedFlowTypes: ['software_development'],
        });
        await wrapper.setProps({
          appliedFlowTypes: ['code_review', 'chat'],
        });
      });

      it('syncs selected flow types', () => {
        expect(findListbox().props('selected')).toEqual(['code_review', 'chat']);
      });
    });
  });

  describe('select all functionality', () => {
    beforeEach(() => {
      createComponent();
    });

    describe('when select all is triggered', () => {
      beforeEach(async () => {
        await findListbox().vm.$emit('select-all');
      });

      it('selects all flow types', () => {
        expect(findListbox().props('selected')).toEqual(mockFlowTypes.map((ft) => ft.value));
      });
    });

    it('updates toggle text to "All types" after select all', async () => {
      await findListbox().vm.$emit('select-all');
      expect(findListbox().props('toggleText')).toBe('All types');
    });
  });

  describe('reset functionality', () => {
    beforeEach(() => {
      createComponent({
        appliedFlowTypes: ['software_development', 'code_review'],
      });
    });

    describe('when reset is triggered', () => {
      it('clears selected flow types', async () => {
        await findListbox().vm.$emit('reset');
        expect(findListbox().props('selected')).toEqual([]);
      });

      it('clears search', async () => {
        await findListbox().vm.$emit('search', 'code');
        await findListbox().vm.$emit('reset');
        expect(findListbox().props('items')).toEqual(mockFlowTypes);
      });
    });

    it('updates toggle text to "Any type" after reset', async () => {
      await findListbox().vm.$emit('reset');
      expect(findListbox().props('toggleText')).toBe('Any type');
    });
  });

  describe('apply filter', () => {
    beforeEach(() => {
      createComponent({
        appliedFlowTypes: ['software_development'],
      });
    });

    it('will apply filter on close', async () => {
      await findListbox().vm.$emit('hidden');

      expect(wrapper.emitted('apply')).toHaveLength(1);
      expect(wrapper.emitted('apply')[0]).toEqual([['software_development']]);
    });

    it('emits selected flow types', async () => {
      wrapper.vm.selectedFlowTypes = ['code_review', 'chat'];
      await nextTick();
      await findListbox().vm.$emit('hidden');

      expect(wrapper.emitted('apply')).toHaveLength(1);
      expect(wrapper.emitted('apply')[0]).toEqual([['code_review', 'chat']]);
    });
  });
});
