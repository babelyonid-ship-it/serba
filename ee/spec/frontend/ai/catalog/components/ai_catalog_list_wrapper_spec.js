import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import FilteredSearchBar from '~/vue_shared/components/filtered_search_bar/filtered_search_bar_root.vue';
import AiCatalogListWrapper from 'ee/ai/catalog/components/ai_catalog_list_wrapper.vue';
import AiCatalogList from 'ee/ai/catalog/components/ai_catalog_list.vue';
import { SORT_OPTIONS } from 'ee/ai/catalog/constants';
import { mockAgents, mockPageInfo } from '../mock_data';

describe('AiCatalogListWrapper', () => {
  let wrapper;

  const mockItems = mockAgents;
  const mockEmptyStateTitle = 'Get started with AI';
  const mockEmptyStateDescription = 'Build agents and flows';
  const mockEmptyStateButtonHref = '/explore/ai-catalog';
  const mockEmptyStateButtonText = 'Explore AI Catalog';

  const createComponent = ({ props = {}, provide = {} } = {}) => {
    wrapper = shallowMountExtended(AiCatalogListWrapper, {
      provide: {
        isGroupNamespace: false,
        ...provide,
      },
      propsData: {
        items: mockItems,
        isLoading: false,
        pageInfo: mockPageInfo,
        emptyState: {
          title: mockEmptyStateTitle,
          description: mockEmptyStateDescription,
          buttonHref: mockEmptyStateButtonHref,
          buttonText: mockEmptyStateButtonText,
        },
        initialSortBy: '',
        ...props,
      },
    });
  };

  const findFilteredSearchBar = () => wrapper.findComponent(FilteredSearchBar);
  const findAiCatalogList = () => wrapper.findComponent(AiCatalogList);

  describe('component rendering', () => {
    beforeEach(() => {
      createComponent();
    });

    describe('when items are present', () => {
      it('renders FilteredSearchBar component', () => {
        expect(findFilteredSearchBar().exists()).toBe(true);
      });
    });

    describe('when there are no items and no search term', () => {
      beforeEach(() => {
        createComponent({ props: { items: [], searchTerm: '' } });
      });

      it('hides FilteredSearchBar', () => {
        expect(findFilteredSearchBar().exists()).toBe(false);
      });
    });

    describe('when there are no items but a search term is active', () => {
      beforeEach(() => {
        createComponent({ props: { items: [], searchTerm: 'foo' } });
      });

      it('shows FilteredSearchBar', () => {
        expect(findFilteredSearchBar().exists()).toBe(true);
      });
    });

    it('shows FilteredSearchBar while loading even with no items', () => {
      createComponent({ props: { items: [], isLoading: true } });

      expect(findFilteredSearchBar().exists()).toBe(true);
    });

    it('renders AiCatalogList component', () => {
      expect(findAiCatalogList().exists()).toBe(true);
    });

    it('passes correct props to AiCatalogList', () => {
      const catalogList = findAiCatalogList();

      expect(catalogList.props()).toMatchObject({
        items: mockItems,
        isLoading: false,
        emptyState: {
          title: mockEmptyStateTitle,
          description: mockEmptyStateDescription,
          buttonHref: mockEmptyStateButtonHref,
          buttonText: mockEmptyStateButtonText,
        },
      });
    });

    it('initializes with empty search term', () => {
      expect(findAiCatalogList().props('search')).toBe('');
    });
  });

  describe('search and filter functionality', () => {
    beforeEach(() => {
      createComponent();
    });

    describe('when FilteredSearchBar emits on-filter', () => {
      beforeEach(() => {
        findFilteredSearchBar().vm.$emit('on-filter', []);
      });

      it('emits filter event', () => {
        expect(wrapper.emitted('filter')).toHaveLength(1);
      });
    });

    it('passes the search scope placeholder to FilteredSearchBar', () => {
      expect(findFilteredSearchBar().props('searchInputPlaceholder')).toBe(
        'Search by name or description',
      );
    });

    it('does not pass the enablement token outside a group', () => {
      expect(findFilteredSearchBar().props('tokens')).toEqual([]);
    });
  });

  describe('recent searches storage key', () => {
    it.each`
      context             | provide                                                   | expectedKey
      ${'the AI Catalog'} | ${{ isGroupNamespace: false, isProjectNamespace: false }} | ${'ai-catalog'}
      ${'a group'}        | ${{ isGroupNamespace: true, isProjectNamespace: false }}  | ${'ai-catalog-group'}
      ${'a project'}      | ${{ isGroupNamespace: false, isProjectNamespace: true }}  | ${'ai-catalog-project'}
    `('uses $expectedKey in $context', ({ provide, expectedKey }) => {
      createComponent({ provide });

      expect(findFilteredSearchBar().props('recentSearchesStorageKey')).toBe(expectedKey);
    });
  });

  describe('enablement filter in a group', () => {
    beforeEach(() => {
      createComponent({ provide: { isGroupNamespace: true } });
    });

    it('passes the enablement token to FilteredSearchBar', () => {
      expect(findFilteredSearchBar().props('tokens')).toEqual([
        expect.objectContaining({
          type: 'enabled-by',
          operators: [
            { value: '=', description: 'is' },
            { value: '||', description: 'is one of' },
          ],
          multiSelect: true,
        }),
      ]);
    });

    it('emits the selected enablement values with the filter event', () => {
      findFilteredSearchBar().vm.$emit('on-filter', [
        { type: 'enabled-by', value: { data: 'INHERITANCE', operator: '=' } },
        'foo',
      ]);

      expect(wrapper.emitted('filter')).toEqual([
        [{ 'enabled-by': ['INHERITANCE'], search: 'foo' }],
      ]);
    });

    it('emits all values selected with the OR operator', () => {
      findFilteredSearchBar().vm.$emit('on-filter', [
        { type: 'enabled-by', value: { data: ['INHERITANCE', 'NONE'], operator: '||' } },
      ]);

      expect(wrapper.emitted('filter')).toEqual([[{ 'enabled-by': ['INHERITANCE', 'NONE'] }]]);
    });

    it.each`
      operator | data
      ${'='}   | ${'PROJECT_DIRECT'}
      ${'||'}  | ${['NONE']}
      ${'||'}  | ${['INHERITANCE', 'NONE']}
    `(
      'restores the submitted enablement token with operator $operator',
      async ({ operator, data }) => {
        const token = { type: 'enabled-by', value: { data, operator } };
        findFilteredSearchBar().vm.$emit('on-filter', [token]);
        await wrapper.setProps({ enabledBy: [data].flat(), searchTerm: 'foo' });

        expect(findFilteredSearchBar().props('initialFilterValue')).toEqual([
          token,
          { type: 'filtered-search-term', value: { data: 'foo' } },
        ]);
      },
    );

    describe('when there are no items but an enablement filter is active', () => {
      beforeEach(() => {
        createComponent({
          provide: { isGroupNamespace: true },
          props: { items: [], enabledBy: ['INHERITANCE'] },
        });
      });

      it('shows FilteredSearchBar', () => {
        expect(findFilteredSearchBar().exists()).toBe(true);
      });
    });

    describe('when an enablement filter is active', () => {
      beforeEach(() => {
        createComponent({
          provide: { isGroupNamespace: true },
          props: { items: [], enabledBy: ['INHERITANCE'] },
        });
      });

      it('marks the list as filtered', () => {
        expect(findAiCatalogList().props('hasFilters')).toBe(true);
      });
    });

    it('does not mark the list as filtered without an enablement filter', () => {
      createComponent({
        provide: { isGroupNamespace: true },
        props: { items: [], enabledBy: [] },
      });

      expect(findAiCatalogList().props('hasFilters')).toBe(false);
    });
  });

  describe('sort functionality', () => {
    beforeEach(() => {
      createComponent();
    });

    describe('when FilteredSearchBar emits on-sort', () => {
      beforeEach(() => {
        findFilteredSearchBar().vm.$emit('on-sort', 'STAR_COUNT_DESC');
      });

      it('emits sort event', () => {
        expect(wrapper.emitted('sort')).toHaveLength(1);
        expect(wrapper.emitted('sort')[0]).toEqual(['STAR_COUNT_DESC']);
      });
    });

    it('passes sortOptions prop to FilteredSearchBar', () => {
      expect(findFilteredSearchBar().props('sortOptions')).toEqual(SORT_OPTIONS);
    });

    it('passes empty initialSortBy for directionless default sort', () => {
      createComponent({ props: { initialSortBy: '' } });

      expect(findFilteredSearchBar().props('initialSortBy')).toBe('');
    });

    it('passes sortDirectionToggleClass to suppress direction button for default sort', () => {
      createComponent({ props: { initialSortBy: '' } });

      expect(findFilteredSearchBar().props('sortDirectionToggleClass')).toBe(
        'gl-pointer-events-none gl-opacity-50',
      );
    });

    it('does not suppress direction button for directional sorts', () => {
      createComponent({ props: { initialSortBy: 'STAR_COUNT_DESC' } });

      expect(findFilteredSearchBar().props('sortDirectionToggleClass')).toBe('');
    });
  });

  describe('pagination', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('passes pageInfo to AiCatalogList', () => {
      expect(findAiCatalogList().props('pageInfo')).toMatchObject(mockPageInfo);
    });

    describe('when AiCatalogList emits next-page', () => {
      beforeEach(() => {
        findAiCatalogList().vm.$emit('next-page');
      });

      it('emits next-page event', () => {
        expect(wrapper.emitted('next-page')).toHaveLength(1);
      });
    });

    describe('when AiCatalogList emits prev-page', () => {
      beforeEach(() => {
        findAiCatalogList().vm.$emit('prev-page');
      });

      it('emits prev-page event', () => {
        expect(wrapper.emitted('prev-page')).toHaveLength(1);
      });
    });
  });

  describe('loading state', () => {
    it('passes loading state to AiCatalogList', () => {
      createComponent({ props: { isLoading: true } });

      expect(findAiCatalogList().props('isLoading')).toBe(true);
    });

    it('passes false loading state to AiCatalogList', () => {
      createComponent({ props: { isLoading: false } });

      expect(findAiCatalogList().props('isLoading')).toBe(false);
    });
  });

  describe('empty state props', () => {
    it('passes all empty state props to AiCatalogList', () => {
      createComponent();
      const catalogList = findAiCatalogList();

      expect(catalogList.props()).toMatchObject({
        emptyState: {
          title: mockEmptyStateTitle,
          description: mockEmptyStateDescription,
          buttonHref: mockEmptyStateButtonHref,
          buttonText: mockEmptyStateButtonText,
        },
      });
    });

    describe('when no empty state props are passed', () => {
      let catalogList;

      beforeEach(() => {
        createComponent({
          props: { emptyState: undefined },
        });
        catalogList = findAiCatalogList();
      });

      it('uses fallback text', () => {
        expect(catalogList.props('emptyState')).toEqual({
          title: 'Get started with the AI Catalog',
          description: 'Build agents and flows to automate tasks and solve complex problems.',
        });
      });
    });

    describe('when the empty state only sets some fields', () => {
      beforeEach(() => {
        createComponent({
          props: { emptyState: { title: undefined, buttonText: mockEmptyStateButtonText } },
        });
      });

      it('falls back per field', () => {
        expect(findAiCatalogList().props('emptyState')).toEqual({
          title: 'Get started with the AI Catalog',
          description: 'Build agents and flows to automate tasks and solve complex problems.',
          buttonText: mockEmptyStateButtonText,
        });
      });
    });
  });
});
