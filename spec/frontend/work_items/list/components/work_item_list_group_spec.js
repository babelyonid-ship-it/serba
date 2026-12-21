import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import getWorkItemsRestQuery from 'ee_else_ce/work_items/list/graphql/get_work_items_rest.query.graphql';
import ResourceListsLoadingStateList from '~/vue_shared/components/resource_lists/loading_state_list.vue';
import IssuableItem from '~/issuable/list/components/issuable_item.vue';
import WorkItemListGroup from '~/work_items/list/components/work_item_list_group.vue';
import {
  DEFAULT_PAGE_SIZE_BOARD_COLUMN,
  DEFAULT_PAGE_SIZE_BOARD_COLUMN_SUBSEQUENT,
} from '~/work_items/constants';
import { workItemsRestQueryResponse } from '../../mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

describe('WorkItemListGroup', () => {
  let wrapper;

  const value = { id: 'gid://gitlab/Group/2', name: 'Done' };
  // A small generic strategy stands in for the real (EE-only) ones.
  const strategy = {
    groupFilter: ({ name }) => ({ status: { name } }),
    headerDecoration: () => ({ type: 'icon', name: 'status-success' }),
  };
  const { nodes } = workItemsRestQueryResponse.data.restWorkItems;

  const responseWith = ({ items = nodes, hasNextPage = false } = {}) => ({
    data: {
      ...workItemsRestQueryResponse.data,
      restWorkItems: {
        ...workItemsRestQueryResponse.data.restWorkItems,
        nodes: items,
        pageInfo: {
          ...workItemsRestQueryResponse.data.restWorkItems.pageInfo,
          hasNextPage,
          endCursor: 'end-cursor',
        },
      },
    },
  });

  const findHeader = () => wrapper.findByTestId('work-item-list-group-header');
  const findCount = () => wrapper.findByTestId('work-item-list-group-count');
  const findItems = () => wrapper.findAllComponents(IssuableItem);
  const findLoadMore = () => wrapper.findComponentByTestId('load-more-button');

  const createComponent = async (handler, props = {}) => {
    wrapper = shallowMountExtended(WorkItemListGroup, {
      apolloProvider: createMockApollo([[getWorkItemsRestQuery, handler]]),
      propsData: {
        value,
        strategy,
        rootPageFullPath: 'full/path',
        baseQueryVariables: { fullPath: 'full/path', sort: 'CREATED_DESC', afterCursor: 'list' },
        ...props,
      },
    });
    await waitForPromises();
  };

  it('loads the first page of items for its group', async () => {
    const handler = jest.fn().mockResolvedValue(responseWith());
    await createComponent(handler);

    expect(handler).toHaveBeenCalledWith(
      expect.objectContaining({
        fullPath: 'full/path',
        sort: 'CREATED_DESC',
        firstPageSize: DEFAULT_PAGE_SIZE_BOARD_COLUMN,
        status: { name: 'Done' },
      }),
    );
    expect(handler.mock.calls[0][0]).not.toHaveProperty('afterCursor');
  });

  it('renders a header with the group name and icon', async () => {
    await createComponent(jest.fn().mockResolvedValue(responseWith()));

    expect(findHeader().text()).toContain('Done');
    expect(findHeader().find('gl-icon-stub').attributes('name')).toBe('status-success');
  });

  describe.each`
    count   | label
    ${null} | ${null}
    ${5}    | ${'5'}
    ${1500} | ${'1,000+'}
  `('when the count is $count', ({ count, label }) => {
    beforeEach(async () => {
      await createComponent(jest.fn().mockResolvedValue(responseWith()), { count });
    });

    it(`shows ${label} as the count`, () => {
      expect(findCount().exists() ? findCount().text() : null).toBe(label);
    });
  });

  it('renders the loaded items', async () => {
    await createComponent(jest.fn().mockResolvedValue(responseWith()), {
      activeItem: { id: nodes[0].id },
      hiddenMetadataKeys: ['labels'],
    });

    expect(findItems()).toHaveLength(nodes.length);
    expect(findItems().at(0).props()).toMatchObject({
      issuable: expect.objectContaining({ id: nodes[0].id }),
      isActive: true,
      hiddenMetadataKeys: ['labels'],
    });
  });

  it('reports the loaded items, so the parent can open the detail panel', async () => {
    await createComponent(jest.fn().mockResolvedValue(responseWith()));

    expect(wrapper.emitted('items-loaded')).toEqual([[expect.any(Array)]]);
    expect(wrapper.emitted('items-loaded')[0][0]).toHaveLength(nodes.length);
  });

  describe('while bulk editing', () => {
    beforeEach(async () => {
      await createComponent(jest.fn().mockResolvedValue(responseWith()), {
        showCheckbox: true,
        checkedIssuableIds: [nodes[0].id],
      });
    });

    it('shows checkboxes for the checked items', () => {
      expect(findItems().at(0).props()).toMatchObject({ showCheckbox: true, checked: true });
      expect(findItems().at(1).props()).toMatchObject({ showCheckbox: true, checked: false });
    });

    describe('when an item checkbox changes', () => {
      beforeEach(() => {
        findItems().at(0).vm.$emit('checked-input', true);
      });

      it('emits checked-input with the item', () => {
        expect(wrapper.emitted('checked-input')).toEqual([
          [{ workItem: expect.objectContaining({ id: nodes[0].id }), checked: true }],
        ]);
      });
    });
  });

  describe('when an item is selected', () => {
    const item = { id: nodes[0].id };

    beforeEach(async () => {
      await createComponent(jest.fn().mockResolvedValue(responseWith()));
      findItems().at(0).vm.$emit('select-issuable', item);
    });

    it('emits select-item', () => {
      expect(wrapper.emitted('select-item')).toEqual([[item]]);
    });
  });

  it('shows a loading state while loading', () => {
    createComponent(jest.fn().mockResolvedValue(responseWith()));

    expect(wrapper.findComponent(ResourceListsLoadingStateList).exists()).toBe(true);
  });

  describe('when the group has no items', () => {
    beforeEach(async () => {
      await createComponent(jest.fn().mockResolvedValue(responseWith({ items: [] })));
    });

    it('shows an empty state', () => {
      expect(wrapper.findByTestId('group-empty-state').text()).toBe('No items');
      expect(findLoadMore().exists()).toBe(false);
    });
  });

  describe('when the items fail to load', () => {
    beforeEach(async () => {
      await createComponent(jest.fn().mockRejectedValue(new Error('failed')));
    });

    it('shows an error', () => {
      expect(wrapper.findByTestId('group-error').exists()).toBe(true);
      expect(wrapper.findByTestId('group-empty-state').exists()).toBe(false);
    });
  });

  describe('when the group has more items', () => {
    let handler;

    describe('when Load more is clicked', () => {
      beforeEach(async () => {
        handler = jest
          .fn()
          .mockResolvedValueOnce(responseWith({ hasNextPage: true }))
          .mockResolvedValueOnce(responseWith({ items: [] }));
        await createComponent(handler);

        findLoadMore().vm.$emit('click');
        await waitForPromises();
      });

      it('loads the next page', () => {
        expect(handler).toHaveBeenLastCalledWith(
          expect.objectContaining({
            firstPageSize: DEFAULT_PAGE_SIZE_BOARD_COLUMN_SUBSEQUENT,
            afterCursor: 'end-cursor',
            status: { name: 'Done' },
          }),
        );
        expect(findLoadMore().exists()).toBe(false);
      });
    });

    describe('when loading more fails', () => {
      beforeEach(async () => {
        handler = jest
          .fn()
          .mockResolvedValueOnce(responseWith({ hasNextPage: true }))
          .mockRejectedValueOnce(new Error('failed'));
        await createComponent(handler);

        findLoadMore().vm.$emit('click');
        await waitForPromises();
      });

      it('shows an error', () => {
        expect(wrapper.findByTestId('load-more-error').exists()).toBe(true);
        expect(wrapper.findByTestId('group-error').exists()).toBe(false);
      });
    });
  });
});
