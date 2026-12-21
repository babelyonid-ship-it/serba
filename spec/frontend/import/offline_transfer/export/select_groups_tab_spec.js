import { GlLoadingIcon, GlKeysetPagination, GlSearchBoxByType } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SelectGroupsTab from '~/import/offline_transfer/export/select_groups_tab.vue';
import GroupRow from '~/import/offline_transfer/components/group_row.vue';
import { mockGroups } from '../mock_data';

describe('SelectGroupsTab', () => {
  let wrapper;

  const defaultProps = {
    currentPageGroups: mockGroups,
    showSelectError: false,
    hasFetchError: false,
  };

  const createComponent = (propsData = {}) => {
    wrapper = shallowMountExtended(SelectGroupsTab, {
      propsData: { ...defaultProps, ...propsData },
    });
  };

  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findList = () => wrapper.find('ul');
  const findAllRows = () => wrapper.findAllComponents(GroupRow);
  const findCount = () => wrapper.findByTestId('selected-count');
  const findSelectCurrentPage = () => wrapper.findComponentByTestId('select-current-page');
  const findDeselectAll = () => wrapper.findComponentByTestId('deselect-all');
  const findNoGroupsEmptyState = () => wrapper.findComponentByTestId('no-groups-empty-state');
  const findNoGroupsSelectedError = () => wrapper.findByTestId('no-group-selected-error');
  const findGroupsFetchError = () => wrapper.findComponentByTestId('groups-fetch-error');
  const findRetryButton = () => wrapper.findComponentByTestId('retry-button');
  const findPagination = () => wrapper.findComponent(GlKeysetPagination);
  const findSearchBox = () => wrapper.findComponent(GlSearchBoxByType);
  const findResults = () => wrapper.findByTestId('groups-results');

  describe('group list', () => {
    describe('when not loading and there are no groups', () => {
      beforeEach(() => {
        createComponent({ currentPageGroups: [] });
      });

      it('displays empty state', () => {
        expect(findNoGroupsEmptyState().exists()).toBe(true);
      });
    });

    it('renders one GroupRow per group', () => {
      createComponent();

      expect(findAllRows()).toHaveLength(mockGroups.length);
      expect(findNoGroupsEmptyState().exists()).toBe(false);
    });

    it('passes correct props to each row', () => {
      createComponent();
      const firstRow = findAllRows().at(0);

      expect(firstRow.props()).toMatchObject({
        name: 'Flight',
        description: 'Flight',
        avatarUrl: null,
        selectable: true,
      });
    });

    describe('when a group id is in selectedIds', () => {
      beforeEach(() => {
        createComponent({ selectedIds: ['gid://glab/Group/1'] });
      });

      it('marks a row checked', () => {
        expect(findAllRows().at(0).props('checked')).toBe(true);
        expect(findAllRows().at(1).props('checked')).toBe(false);
      });
    });
  });

  describe('loading state', () => {
    it('shows the loading spinner only on initial load', () => {
      createComponent({ initialLoading: true, currentPageGroups: [] });

      expect(findLoadingIcon().exists()).toBe(true);
      expect(findList().exists()).toBe(false);
      expect(findNoGroupsEmptyState().exists()).toBe(false);
    });

    it('does not show the loading spinner once data has loaded', () => {
      createComponent({ initialLoading: false });

      expect(findLoadingIcon().exists()).toBe(false);
    });

    it('keeps the list mounted but dimmed while a refetch is loading', () => {
      createComponent({ loading: true });
      expect(findLoadingIcon().exists()).toBe(false);
      expect(findList().exists()).toBe(true);
      expect(findResults().classes()).toContain('gl-opacity-5');
    });

    it('does not dim the list once the refetch settles', () => {
      createComponent({ loading: false });

      expect(findResults().classes()).not.toContain('gl-opacity-5');
    });

    it('shows a loading indicator inside the search box while loading', () => {
      createComponent({ loading: true });

      expect(findSearchBox().props('isLoading')).toBe(true);
    });

    it('does not flash the empty state while a search is loading', () => {
      createComponent({ loading: true, currentPageGroups: [], searchTerm: 'no match' });
      expect(findNoGroupsEmptyState().exists()).toBe(false);
    });
  });

  describe('selection', () => {
    it('count matches the total groups selected', () => {
      createComponent({ selectedIds: ['gid://glab/Group/1'] });

      expect(findCount().text()).toBe('1 group selected');
    });

    describe('when a row is selected', () => {
      beforeEach(() => {
        createComponent();
        findAllRows().at(1).vm.$emit('toggle');
      });

      it('emits toggle with the group', () => {
        expect(wrapper.emitted('toggle')).toEqual([[mockGroups[1]]]);
      });
    });

    describe('when Select all is clicked', () => {
      beforeEach(() => {
        createComponent();
        findSelectCurrentPage().vm.$emit('click');
      });

      it('emits select-current-page', () => {
        expect(wrapper.emitted('select-current-page')).toHaveLength(1);
      });
    });

    describe('when Deselect all is clicked', () => {
      beforeEach(() => {
        createComponent({ selectedIds: ['gid://glab/Group/1'] });
        findDeselectAll().vm.$emit('click');
      });

      it('emits deselect-all', () => {
        expect(wrapper.emitted('deselect-all')).toHaveLength(1);
      });
    });

    describe('when every group is already selected', () => {
      beforeEach(() => {
        createComponent({ selectedIds: mockGroups.map((group) => group.id) });
      });

      it('disables Select all', () => {
        expect(findSelectCurrentPage().props('disabled')).toBe(true);
      });
    });

    describe('when nothing is selected', () => {
      beforeEach(() => {
        createComponent();
      });

      it('disables Deselect all', () => {
        expect(findDeselectAll().props('disabled')).toBe(true);
        expect(findNoGroupsSelectedError().exists()).toBe(false);
      });
    });

    describe('when nothing is selected and showSelectError is passed as true', () => {
      beforeEach(() => {
        createComponent({ selectedIds: [], showSelectError: true });
      });

      it('error is shown', () => {
        expect(findNoGroupsSelectedError().text()).toBe('Select at least one group to continue');
      });
    });

    describe('when a group becomes selected even if showSelectError is true', () => {
      beforeEach(() => {
        createComponent({ selectedIds: ['gid://glab/Group/1'], showSelectError: true });
      });

      it('hides error', () => {
        expect(findNoGroupsSelectedError().exists()).toBe(false);
        expect(findCount().exists()).toBe(true);
      });
    });
  });

  describe('pagination', () => {
    describe('when there is just one page', () => {
      beforeEach(() => {
        createComponent({ pageInfo: { hasNextPage: false, hasPreviousPage: false } });
      });

      it('is not rendered', () => {
        expect(findPagination().exists()).toBe(false);
      });
    });

    describe('when there is a next page', () => {
      beforeEach(() => {
        createComponent({ pageInfo: { hasNextPage: true, hasPreviousPage: false } });
      });

      it('renders', () => {
        expect(findPagination().exists()).toBe(true);
      });
    });

    describe('when there is a previous page', () => {
      beforeEach(() => {
        createComponent({ pageInfo: { hasNextPage: false, hasPreviousPage: true } });
      });

      it('renders', () => {
        expect(findPagination().exists()).toBe(true);
      });
    });

    it('disables pagination while a refetch is loading', () => {
      createComponent({ loading: true, pageInfo: { hasNextPage: true, hasPreviousPage: true } });

      expect(findPagination().props('disabled')).toBe(true);
    });

    it('correctly emits `next` with the cursor', () => {
      createComponent({ pageInfo: { hasNextPage: true, hasPreviousPage: false } });

      findPagination().vm.$emit('next', 'cursor123');

      expect(wrapper.emitted('next')).toEqual([['cursor123']]);
    });

    it('correctly emits `prev` with the cursor', () => {
      createComponent({ pageInfo: { hasNextPage: false, hasPreviousPage: true } });

      findPagination().vm.$emit('prev', 'cursor456');

      expect(wrapper.emitted('prev')).toEqual([['cursor456']]);
    });
  });

  describe('search', () => {
    describe('when there are no groups and no active search is passed', () => {
      beforeEach(() => {
        createComponent({ currentPageGroups: [], searchTerm: '' });
      });

      it('is unavailable', () => {
        expect(findSearchBox().exists()).toBe(false);
      });
    });

    describe('when there are groups available', () => {
      beforeEach(() => {
        createComponent({ currentPageGroups: mockGroups, searchTerm: '' });
      });

      it('is available', () => {
        expect(findSearchBox().exists()).toBe(true);
      });
    });

    it('term is correctly passed to input search box', () => {
      createComponent({ searchTerm: 'flight' });
      expect(findSearchBox().props('value')).toBe('flight');
    });

    describe('when the search input changes', () => {
      beforeEach(() => {
        createComponent();
        findSearchBox().vm.$emit('input', 'flight');
      });

      it('term is emitted', () => {
        expect(wrapper.emitted('search')).toEqual([['flight']]);
      });
    });

    describe('when a search returns no matches', () => {
      beforeEach(() => {
        createComponent({ currentPageGroups: [], searchTerm: 'no match' });
      });

      it('stays shown, so it can be cleared', () => {
        expect(findSearchBox().exists()).toBe(true);
      });
    });
  });

  describe('empty state', () => {
    describe('when user owns no groups', () => {
      beforeEach(() => {
        createComponent({ currentPageGroups: [] });
      });

      it('informs the user that there are no groups', () => {
        expect(findNoGroupsEmptyState().props('title')).toBe(
          'You have no groups available to export',
        );
      });
    });

    describe('when search does not return a match', () => {
      beforeEach(() => {
        createComponent({ currentPageGroups: [], searchTerm: 'no match' });
      });

      it('informs the user there is no match', () => {
        expect(findSearchBox().exists()).toBe(true);
        expect(findNoGroupsEmptyState().props('title')).toBe('No groups match your search');
      });
    });
  });

  describe('groups fetch error', () => {
    it('hides the searchbox', () => {
      createComponent({ currentPageGroups: mockGroups, hasFetchError: true });

      expect(findSearchBox().exists()).toBe(false);
    });

    describe('when hasFetchError is false', () => {
      beforeEach(() => {
        createComponent();
      });

      it('is not shown', () => {
        expect(findGroupsFetchError().exists()).toBe(false);
      });
    });

    describe('when hasFetchError is true', () => {
      beforeEach(() => {
        createComponent({ currentPageGroups: [], hasFetchError: true });
      });

      it('is shown', () => {
        expect(findResults().exists()).toBe(false);
        expect(findNoGroupsEmptyState().exists()).toBe(false);
        expect(findGroupsFetchError().props()).toMatchObject({
          title: 'Something went wrong retrieving your groups',
          description: 'Try again, or refresh the page.',
        });
      });
    });

    it('takes precedence over the SelectGroupsTab validation error', () => {
      createComponent({ currentPageGroups: [], hasFetchError: true, showSelectError: true });

      expect(findResults().exists()).toBe(false);
      expect(findNoGroupsSelectedError().exists()).toBe(false);
    });

    describe('when the retry button is clicked', () => {
      beforeEach(() => {
        createComponent({ currentPageGroups: [], hasFetchError: true });

        findRetryButton().vm.$emit('click');
      });

      it('emits retry-fetch', () => {
        expect(wrapper.emitted('retry-fetch')).toHaveLength(1);
      });
    });
  });
});
