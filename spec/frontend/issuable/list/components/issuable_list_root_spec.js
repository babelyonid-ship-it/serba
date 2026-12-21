import { GlAlert, GlKeysetPagination, GlPagination } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import { nextTick } from 'vue';
import VueDraggable from '~/lib/utils/vue3compat/draggable_compat.vue';
import { TEST_HOST } from 'helpers/test_constants';
import { DRAG_DELAY } from '~/sortable/constants';
import EmptyResult from '~/vue_shared/components/empty_result.vue';
import FilteredSearchBar from '~/vue_shared/components/filtered_search_bar/filtered_search_bar_root.vue';
import PageSizeSelector from '~/vue_shared/components/page_size_selector.vue';
import IssuableBulkEditSidebar from '~/issuable/list/components/issuable_bulk_edit_sidebar.vue';
import IssuableItem from '~/issuable/list/components/issuable_item.vue';
import IssuableListRoot from '~/issuable/list/components/issuable_list_root.vue';
import IssuableTabs from '~/issuable/list/components/issuable_tabs.vue';
import ResourceListsLoadingStateList from '~/vue_shared/components/resource_lists/loading_state_list.vue';
import { mockIssuableListProps } from '../mock_data';

describe('IssuableListRoot component', () => {
  /** @type {import('@vue/test-utils').Wrapper} */
  let wrapper;

  const findAlert = () => wrapper.findComponent(GlAlert);
  const findAllIssuableItems = () => wrapper.findAllComponents(IssuableItem);
  const findFilteredSearchBar = () => wrapper.findComponent(FilteredSearchBar);
  const findGlKeysetPagination = () => wrapper.findComponent(GlKeysetPagination);
  const findGlPagination = () => wrapper.findComponent(GlPagination);
  const findIssuableItem = () => wrapper.findComponent(IssuableItem);
  const findIssuableTabs = () => wrapper.findComponent(IssuableTabs);
  const findPageSizeSelector = () => wrapper.findComponent(PageSizeSelector);
  const findVueDraggable = () => wrapper.findComponent(VueDraggable);
  const findResourceListsLoadingStateList = () =>
    wrapper.findComponent(ResourceListsLoadingStateList);

  const createComponent = (props = {}) => {
    wrapper = shallowMount(IssuableListRoot, {
      propsData: {
        ...mockIssuableListProps,
        ...props,
      },
      slots: {
        'nav-actions': `<button class="js-new-issuable">New issuable</button>`,
        'empty-state': `<p class="js-issuable-empty-state">Issuable empty state</p>`,
      },
    });
  };

  describe('IssuableTabs component', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders', () => {
      expect(findIssuableTabs().props()).toEqual({
        tabs: mockIssuableListProps.tabs,
        maxCount: null,
        tabCounts: mockIssuableListProps.tabCounts,
        currentTab: mockIssuableListProps.currentTab,
        truncateCounts: false,
      });
    });

    it('emits "click-tab" event on "click-tab" event', () => {
      findIssuableTabs().vm.$emit('click');

      expect(wrapper.emitted('click-tab')).toEqual([[]]);
    });

    it('renders contents for slot "nav-actions" within IssuableTab component', () => {
      expect(findIssuableTabs().find('.js-new-issuable').text()).toBe('New issuable');
    });
  });

  describe('FilteredSearchBar component', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders', () => {
      expect(findFilteredSearchBar().props()).toMatchObject({
        namespace: 'gitlab-org/gitlab-test',
        recentSearchesStorageKey: 'issues',
        searchInputPlaceholder: 'Search issues',
        sortOptions: mockIssuableListProps.sortOptions,
        initialFilterValue: [],
        initialSortBy: 'created_desc',
        syncFilterAndSort: false,
        showCheckbox: false,
        checkboxChecked: false,
        showFriendlyText: false,
        termsAsTokens: true,
        searchTextOptionLabel: 'Search for this text',
      });
    });

    it('passes a custom free text option label', () => {
      createComponent({ searchTextOptionLabel: 'Not supported' });

      expect(findFilteredSearchBar().props('searchTextOptionLabel')).toBe('Not supported');
    });

    describe('when "checked-input" event is emitted', () => {
      it('sets all issuables to checked', async () => {
        findFilteredSearchBar().vm.$emit('checked-input', true);
        await nextTick();

        expect(findFilteredSearchBar().props('checkboxChecked')).toBe(true);
        expect(
          findAllIssuableItems().filter((component) => component.props('checked') === true),
        ).toHaveLength(5);
      });

      it('emits "update-legacy-bulk-edit" event', () => {
        findFilteredSearchBar().vm.$emit('checked-input', true);

        expect(wrapper.emitted('update-legacy-bulk-edit')).toEqual([[]]);
      });
    });

    describe('when "on-filter" event is emitted', () => {
      beforeEach(() => {
        findFilteredSearchBar().vm.$emit('on-filter');
      });

      it('emits "filter" event', () => {
        expect(wrapper.emitted('filter')).toEqual([[]]);
      });
    });

    describe('when "on-sort" event is emitted', () => {
      beforeEach(() => {
        findFilteredSearchBar().vm.$emit('on-sort');
      });

      it('emits "sort" event', () => {
        expect(wrapper.emitted('sort')).toEqual([[]]);
      });
    });
  });

  describe('alert', () => {
    const error = 'oopsie!';

    describe('when there is an error', () => {
      beforeEach(() => {
        createComponent({ error });
      });

      it('shows an alert', () => {
        expect(findAlert().text()).toBe(error);
      });
    });

    describe('when there is no error', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render', () => {
        expect(findAlert().exists()).toBe(false);
      });
    });

    describe('when dismissed', () => {
      beforeEach(() => {
        createComponent({ error });
        findAlert().vm.$emit('dismiss');
      });

      it('emits "dismiss-alert" event', () => {
        expect(wrapper.emitted('dismiss-alert')).toEqual([[]]);
      });
    });
  });

  it('renders IssuableBulkEditSidebar component', () => {
    createComponent();

    expect(wrapper.findComponent(IssuableBulkEditSidebar).exists()).toBe(true);
  });

  describe('when in loading state', () => {
    beforeEach(() => {
      createComponent({ issuablesLoading: true });
    });

    it('renders loading state component', () => {
      expect(findResourceListsLoadingStateList().exists()).toBe(true);
      expect(findResourceListsLoadingStateList().props('listLength')).toBe(10);
    });
  });

  describe('manual ordering', () => {
    describe('when enabled', () => {
      beforeEach(() => {
        createComponent({ isManualOrdering: true });
      });

      it('renders VueDraggable component', () => {
        expect(findVueDraggable().exists()).toBe(true);
      });

      it('IssuableItem has grab cursor', () => {
        expect(findIssuableItem().classes()).toContain('gl-cursor-grab');
      });

      it('sets delay and delayOnTouchOnly attributes on list', () => {
        expect(findVueDraggable().vm.$attrs.delay).toBe(DRAG_DELAY);
        expect(findVueDraggable().vm.$attrs.delayOnTouchOnly).toBe(true);
      });

      describe('when user updates the issue order', () => {
        let oldIndex;
        let newIndex;

        beforeEach(() => {
          oldIndex = 4;
          newIndex = 6;
          findVueDraggable().vm.$emit('update', { oldIndex, newIndex });
        });

        it('emits a "reorder" event', () => {
          expect(wrapper.emitted('reorder')).toEqual([[{ oldIndex, newIndex }]]);
        });
      });
    });

    describe('when disabled', () => {
      it('does not render VueDraggable component', () => {
        createComponent();

        expect(findVueDraggable().exists()).toBe(false);
      });
    });
  });

  describe('IssuableItem component', () => {
    it('renders for each issuable', () => {
      createComponent();
      const issuableItems = findAllIssuableItems();

      expect(issuableItems).toHaveLength(mockIssuableListProps.issuables.length);
      expect(issuableItems.at(0).props()).toEqual({
        hasScopedLabelsFeature: false,
        issuableSymbol: '#',
        issuable: mockIssuableListProps.issuables[0],
        labelFilterParam: 'label_name',
        showCheckbox: false,
        checked: false,
        showWorkItemTypeIcon: false,
        preventRedirect: false,
        isActive: false,
        fullPath: null,
        detailLoading: false,
        hiddenMetadataKeys: [],
      });
    });

    describe('isActive prop', () => {
      it('is false if there is no active issuable', () => {
        createComponent();

        expect(findIssuableItem().props('isActive')).toBe(false);
      });

      it('is true if active issuable matches issuable item', () => {
        createComponent({ activeIssuable: mockIssuableListProps.issuables[0] });

        expect(findIssuableItem().props('isActive')).toBe(true);
      });
    });

    describe('when "checked-input" event is emitted', () => {
      beforeEach(() => {
        createComponent();
        findIssuableItem().vm.$emit('checked-input');
      });

      it('emits "update-legacy-bulk-edit" event', () => {
        expect(wrapper.emitted('update-legacy-bulk-edit')).toEqual([[]]);
      });
    });

    describe('when "select-issuable" event is emitted', () => {
      let issuable;

      beforeEach(() => {
        [issuable] = mockIssuableListProps.issuables;
        createComponent();
        findIssuableItem().vm.$emit('select-issuable', issuable);
      });

      it('emits "select-issuable" event', () => {
        expect(wrapper.emitted('select-issuable')).toEqual([[issuable]]);
      });
    });
  });

  describe('when there are no issuables', () => {
    beforeEach(() => {
      createComponent({ issuables: [] });
    });

    it('renders contents for slot "empty-state"', () => {
      expect(wrapper.find('p.js-issuable-empty-state').text()).toBe('Issuable empty state');
    });
  });

  describe('when there are no search results', () => {
    beforeEach(() => {
      createComponent({ issuables: [], initialFilterValue: ['test'] });
    });

    it('renders EmptyResult', () => {
      expect(wrapper.findComponent(EmptyResult).exists()).toBe(true);
    });
  });

  describe('pagination', () => {
    describe('GlKeysetPagination component', () => {
      describe('when "showPaginationControls" and "useKeysetPagination" props are true', () => {
        beforeEach(() => {
          createComponent({
            hasNextPage: true,
            hasPreviousPage: true,
            showPaginationControls: true,
            useKeysetPagination: true,
          });
        });

        it('renders', () => {
          expect(findGlPagination().exists()).toBe(false);
          expect(findGlKeysetPagination().props()).toMatchObject({
            hasNextPage: true,
            hasPreviousPage: true,
          });
        });
      });

      describe.each`
        event              | glKeysetPaginationEvent
        ${'next-page'}     | ${'next'}
        ${'previous-page'} | ${'prev'}
      `(
        'when "$glKeysetPaginationEvent" event is emitted',
        ({ event, glKeysetPaginationEvent }) => {
          beforeEach(() => {
            createComponent({ showPaginationControls: true, useKeysetPagination: true });

            findGlKeysetPagination().vm.$emit(glKeysetPaginationEvent);
          });

          it('emits the matching event', () => {
            expect(wrapper.emitted(event)).toEqual([[]]);
          });
        },
      );
    });

    describe('GlPagination component', () => {
      describe('when "showPaginationControls" prop is true', () => {
        beforeEach(() => {
          createComponent({
            showPaginationControls: true,
            totalItems: 10,
          });
        });

        it('renders', () => {
          expect(findGlKeysetPagination().exists()).toBe(false);
          expect(findPageSizeSelector().exists()).toBe(false);
          expect(findGlPagination().props()).toMatchObject({
            perPage: 20,
            value: 1,
            prevPage: 0,
            nextPage: 2,
            totalItems: 10,
            align: 'center',
          });
        });
      });

      describe('when "input" event is emitted', () => {
        beforeEach(() => {
          createComponent({ showPaginationControls: true });
          findGlPagination().vm.$emit('input');
        });

        it('emits "page-change" event', () => {
          expect(wrapper.emitted('page-change')).toEqual([[]]);
        });
      });
    });
  });

  describe('PageSizeSelector component', () => {
    beforeEach(() => {
      createComponent({ showPageSizeSelector: true });
    });

    it('renders', () => {
      expect(findPageSizeSelector().exists()).toBe(true);
    });

    describe('when "input" event is emitted', () => {
      let pageSize;

      beforeEach(() => {
        pageSize = 123;
        findPageSizeSelector().vm.$emit('input', pageSize);
      });

      it('emits "page-size-change" event', () => {
        expect(wrapper.emitted('page-size-change')).toEqual([[pageSize]]);
      });
    });
  });

  describe('watchers', () => {
    describe('urlParams', () => {
      beforeEach(() => {
        createComponent();
      });

      describe('when "urlParams" prop updates', () => {
        let urlParams;

        beforeEach(async () => {
          urlParams = {
            state: 'closed',
            sort: 'updated_asc',
            page: 1,
            search: 'foo',
          };
          await wrapper.setProps({ urlParams });
        });

        it('updates URL', () => {
          expect(global.window.location.href).toBe(
            `${TEST_HOST}/?state=${urlParams.state}&sort=${urlParams.sort}&page=${urlParams.page}&search=${urlParams.search}`,
          );
        });
      });
    });
  });
});
