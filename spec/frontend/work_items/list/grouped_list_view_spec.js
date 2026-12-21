import { GlLoadingIcon } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import gql from 'graphql-tag';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import setWindowLocation from 'helpers/set_window_location_helper';
import { stubComponent } from 'helpers/stub_component';
import { updateHistory } from '~/lib/utils/url_utility';
import * as grouping from '~/work_items/board/grouping';
import BoardColumnCount from '~/work_items/board/components/board_column_count.vue';
import IssuableBulkEditSidebar from '~/issuable/list/components/issuable_bulk_edit_sidebar.vue';
import WorkItemBulkEditSidebar from '~/work_items/list/components/work_item_bulk_edit_sidebar.vue';
import GroupedListView from '~/work_items/list/grouped_list_view.vue';
import WorkItemListGroup from '~/work_items/list/components/work_item_list_group.vue';

jest.mock('~/sentry/sentry_browser_wrapper');
jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  updateHistory: jest.fn(),
}));

Vue.use(VueApollo);

describe('GroupedListView', () => {
  let wrapper;

  const valuesQuery = gql`
    query groupValues($fullPath: ID!) {
      values(fullPath: $fullPath) {
        id
        name
      }
    }
  `;
  const values = [
    { id: 'gid://gitlab/Value/1', name: 'First' },
    { id: 'gid://gitlab/Value/2', name: 'Second' },
    { id: 'gid://gitlab/Value/3', name: 'Third' },
  ];
  // A generic strategy, so this spec doesn't depend on what the list is grouped by.
  const strategy = {
    property: 'thing',
    valuesQuery,
    extractValues: (data) => data?.values ?? [],
    groupFilter: ({ name }) => ({ thing: name }),
    itemValueId: (item) => item.thingId ?? null,
    headerDecoration: () => ({ type: 'none' }),
  };
  const groupId = (value) => `thing:${value.id}`;
  const queryVariables = { fullPath: 'full/path', sort: 'CREATED_DESC' };

  let valuesHandler;
  const toastShow = jest.fn();

  const findGroups = () => wrapper.findAllComponents(WorkItemListGroup);
  const findGroupNames = () => findGroups().wrappers.map((group) => group.props('value').name);
  const findCounts = () => wrapper.findAllComponents(BoardColumnCount);
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findEmptyState = () => wrapper.findByTestId('empty-state-slot');
  const findAllGroupsHiddenPrompt = () => wrapper.findComponentByTestId('all-groups-hidden-prompt');

  const createComponent = async (props = {}) => {
    wrapper = shallowMountExtended(GroupedListView, {
      apolloProvider: createMockApollo([[valuesQuery, valuesHandler]]),
      provide: { isGroup: false },
      mocks: { $toast: { show: toastShow } },
      stubs: {
        WorkItemBulkEditSidebar: stubComponent(WorkItemBulkEditSidebar),
        IssuableBulkEditSidebar: stubComponent(IssuableBulkEditSidebar, {
          template: '<div><slot name="bulk-edit-actions" /><slot name="sidebar-items" /></div>',
        }),
      },
      propsData: {
        rootPageFullPath: 'full/path',
        queryVariables,
        groupBy: { property: 'thing' },
        visibleGroups: null,
        visibleGroupsLoaded: true,
        ...props,
      },
      slots: { 'empty-state': '<div data-testid="empty-state-slot" />' },
    });
    await waitForPromises();
  };

  const setCounts = async (counts) => {
    findCounts().wrappers.forEach((count, index) => {
      count.vm.$emit('change', { valueId: count.props('value').id, count: counts[index] });
    });
    await nextTick();
  };

  beforeEach(() => {
    valuesHandler = jest.fn().mockResolvedValue({ data: { values } });
    jest.spyOn(grouping, 'groupingStrategyFor').mockReturnValue(strategy);
  });

  it('renders a group for each value, with the grouping and list context', async () => {
    await createComponent({
      hiddenMetadataKeys: ['labels'],
      activeItem: { id: 'gid://gitlab/WorkItem/1' },
      detailPanelEnabled: false,
    });

    expect(valuesHandler).toHaveBeenCalledWith({ fullPath: 'full/path' });
    expect(findGroupNames()).toEqual(['First', 'Second', 'Third']);
    expect(findGroups().at(0).props()).toMatchObject({
      value: values[0],
      strategy,
      rootPageFullPath: 'full/path',
      baseQueryVariables: queryVariables,
      hiddenMetadataKeys: ['labels'],
      activeItem: { id: 'gid://gitlab/WorkItem/1' },
      detailPanelEnabled: false,
    });
  });

  it('does not fetch the values before the visible groups are loaded', async () => {
    await createComponent({ visibleGroupsLoaded: false });

    expect(valuesHandler).not.toHaveBeenCalled();
    expect(findLoadingIcon().exists()).toBe(true);
  });

  it('passes each group its count', async () => {
    await createComponent();
    await setCounts([4, 0, null]);

    expect(findGroups().wrappers.map((group) => group.props('count'))).toEqual([4, 0, null]);
  });

  it('orders the groups by the group sort', async () => {
    await createComponent({ groupSort: 'desc' });

    expect(findGroupNames()).toEqual(['Third', 'Second', 'First']);
  });

  it('leaves out hidden groups', async () => {
    await createComponent({ visibleGroups: [groupId(values[0]), groupId(values[2])] });

    expect(findGroupNames()).toEqual(['First', 'Third']);
  });

  describe('when all groups are hidden', () => {
    beforeEach(async () => {
      await createComponent({ visibleGroups: [] });
    });

    it('prompts to show groups in the display options', () => {
      expect(findGroups()).toHaveLength(0);
      expect(findAllGroupsHiddenPrompt().exists()).toBe(true);
    });

    it('opens the display options from the prompt', () => {
      findAllGroupsHiddenPrompt().findComponent({ name: 'GlButton' }).vm.$emit('click');

      expect(wrapper.emitted('open-display-settings')).toHaveLength(1);
    });
  });

  describe('when empty groups are hidden', () => {
    beforeEach(async () => {
      await createComponent({ showEmptyGroups: false });
    });

    it('shows a loading icon until the counts load', () => {
      expect(findLoadingIcon().exists()).toBe(true);
      expect(findGroups()).toHaveLength(0);
    });

    it('leaves out groups without items', async () => {
      await setCounts([4, 0, 2]);

      expect(findGroupNames()).toEqual(['First', 'Third']);
    });

    describe('when every group is empty', () => {
      beforeEach(async () => {
        await setCounts([0, 0, 0]);
      });

      it('shows the empty state', () => {
        expect(findGroups()).toHaveLength(0);
        expect(findEmptyState().exists()).toBe(true);
      });
    });
  });

  describe('when there are no work items', () => {
    beforeEach(async () => {
      await createComponent({ hasWorkItems: false });
    });

    it('shows the empty state', () => {
      expect(findGroups()).toHaveLength(0);
      expect(findEmptyState().exists()).toBe(true);
    });
  });

  describe('bulk editing', () => {
    const firstItems = [{ id: 'gid://gitlab/WorkItem/1' }, { id: 'gid://gitlab/WorkItem/2' }];
    const thirdItems = [{ id: 'gid://gitlab/WorkItem/3' }];
    const findWorkItemBulkEditSidebar = () => wrapper.findComponent(WorkItemBulkEditSidebar);

    const loadItems = async () => {
      findGroups().at(0).vm.$emit('items-loaded', firstItems);
      findGroups().at(2).vm.$emit('items-loaded', thirdItems);
      await nextTick();
    };

    it('reports the items loaded across all groups', async () => {
      await createComponent();
      await loadItems();

      expect(wrapper.emitted('work-items-changed').at(-1)).toEqual([
        { count: 3, ids: [...firstItems, ...thirdItems].map(({ id }) => id) },
      ]);
    });

    describe('while the sidebar is open', () => {
      beforeEach(async () => {
        await createComponent({
          showBulkEditSidebar: true,
          checkedIssuableIds: ['gid://gitlab/WorkItem/3'],
        });
      });

      it('shows checkboxes in every group', () => {
        expect(wrapper.findComponent(IssuableBulkEditSidebar).props('expanded')).toBe(true);
        expect(findGroups().wrappers.map((group) => group.props('showCheckbox'))).toEqual([
          true,
          true,
          true,
        ]);
        expect(findGroups().at(0).props('checkedIssuableIds')).toEqual(['gid://gitlab/WorkItem/3']);
      });

      describe.each`
        checked  | expected
        ${true}  | ${['gid://gitlab/WorkItem/3', 'gid://gitlab/WorkItem/1']}
        ${false} | ${['gid://gitlab/WorkItem/3']}
      `('when an item checkbox is set to $checked', ({ checked, expected }) => {
        beforeEach(() => {
          findGroups().at(0).vm.$emit('checked-input', { workItem: firstItems[0], checked });
        });

        it('updates the selection', () => {
          expect(wrapper.emitted('set-checked-issuable-ids')).toEqual([[expected]]);
        });
      });
    });

    it('passes the checked items from all groups to the bulk edit sidebar', async () => {
      await createComponent({
        showBulkEditSidebar: true,
        checkedIssuableIds: ['gid://gitlab/WorkItem/1', 'gid://gitlab/WorkItem/3'],
      });
      await loadItems();

      expect(findWorkItemBulkEditSidebar().props('checkedItems')).toEqual([
        firstItems[0],
        thirdItems[0],
      ]);
    });

    it('closes the sidebar, reloads the items and shows the toast after an update', async () => {
      await createComponent({ showBulkEditSidebar: true });

      findWorkItemBulkEditSidebar().vm.$emit('success', { toastMessage: 'Updated' });

      expect(wrapper.emitted('toggle-bulk-edit-sidebar')).toEqual([[false]]);
      expect(wrapper.emitted('refetch-data')).toEqual([['all']]);
      expect(toastShow).toHaveBeenCalledWith('Updated');
    });
  });

  describe('when an item is updated', () => {
    const item = { id: 'gid://gitlab/WorkItem/9', thingId: values[0].id };

    beforeEach(async () => {
      await createComponent();
      findGroups().at(0).vm.$emit('items-loaded', [item]);
      await nextTick();
    });

    describe.each`
      description                                | updatedWorkItem                                              | refetch
      ${'the item now belongs to another group'} | ${{ ...item, thingId: values[1].id }}                        | ${[['all']]}
      ${'the item stays in its group'}           | ${{ ...item, title: 'Renamed' }}                             | ${undefined}
      ${'no group shows the item'}               | ${{ id: 'gid://gitlab/WorkItem/10', thingId: values[1].id }} | ${undefined}
    `('when $description', ({ updatedWorkItem, refetch }) => {
      beforeEach(async () => {
        await wrapper.setProps({ updatedWorkItem });
      });

      it(`${refetch ? 'reloads' : 'does not reload'} the groups`, () => {
        expect(wrapper.emitted('refetch-data')).toEqual(refetch);
      });
    });
  });

  describe('when live updates arrive', () => {
    const item = { id: 'gid://gitlab/WorkItem/9', thingId: values[0].id };

    beforeEach(async () => {
      await createComponent();
      findGroups().at(0).vm.$emit('items-loaded', [item]);
      await nextTick();
    });

    describe.each`
      description                                  | realtimeUpdatedWorkItems                                                   | refetch
      ${'one of the items moved to another group'} | ${[{ id: 'gid://gitlab/WorkItem/8' }, { ...item, thingId: values[2].id }]} | ${[['all']]}
      ${'none of the items moved'}                 | ${[{ ...item, title: 'Renamed' }]}                                         | ${undefined}
    `('when $description', ({ realtimeUpdatedWorkItems, refetch }) => {
      beforeEach(async () => {
        await wrapper.setProps({ realtimeUpdatedWorkItems });
      });

      it(`${refetch ? 'reloads' : 'does not reload'} the groups`, () => {
        expect(wrapper.emitted('refetch-data')).toEqual(refetch);
      });
    });
  });

  describe('detail panel', () => {
    const workItem = { id: 'gid://gitlab/WorkItem/7', iid: '7' };

    describe('when a group item is selected', () => {
      beforeEach(async () => {
        await createComponent();
        findGroups().at(0).vm.$emit('select-item', workItem);
      });

      it('emits set-active-item', () => {
        expect(wrapper.emitted('set-active-item')).toEqual([[workItem]]);
        expect(updateHistory).not.toHaveBeenCalled();
      });
    });

    describe('when the selection is cleared', () => {
      beforeEach(async () => {
        await createComponent();
        findGroups().at(0).vm.$emit('select-item', null);
      });

      it('removes the show param', () => {
        expect(wrapper.emitted('set-active-item')).toEqual([[null]]);
        expect(updateHistory).toHaveBeenCalled();
      });
    });

    describe('with a show param in the URL', () => {
      beforeEach(async () => {
        setWindowLocation(`?show=${btoa(JSON.stringify({ id: 7, full_path: 'full/path' }))}`);
        await createComponent();
        findGroups().at(1).vm.$emit('items-loaded', [workItem]);
      });

      it('opens the item once a group loads it', () => {
        expect(wrapper.emitted('set-active-item')).toEqual([
          [{ ...workItem, fullPath: 'full/path' }],
        ]);
      });
    });
  });
});
