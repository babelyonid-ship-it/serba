import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo, { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { isLoggedIn } from '~/lib/utils/common_utils';
import BoardView from '~/work_items/board/board_view.vue';
import BoardSkeleton from '~/work_items/board/components/board_skeleton.vue';
import BoardColumn from '~/work_items/board/components/board_column.vue';
import { CARD_METADATA_KEY_BY_GROUP_PROPERTY } from '~/work_items/board/constants';
import CreateWorkItemModal from '~/work_items/components/create_work_item_modal.vue';
import * as grouping from '~/work_items/board/grouping';
import { METADATA_KEYS } from '~/work_items/constants';
import { RELATIVE_POSITION_ASC } from '~/work_items/list/constants';
import {
  addWorkItemToColumn,
  adjustWorkItemCountInColumn,
  readWorkItemConnectionFromColumn,
  readWorkItemFromColumn,
  removeWorkItemFromColumn,
} from '~/work_items/board/graphql/cache_updates';
import getWorkItemsRestQuery from 'ee_else_ce/work_items/list/graphql/get_work_items_rest.query.graphql';
import {
  buildAllowedStatusesResponse,
  buildWorkItemTypesResponse,
  buildBoardRestWorkItemsResponse,
  buildWorkItemNode,
  buildStatus,
  mockStatus,
} from './mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');
jest.mock('~/lib/utils/common_utils', () => ({
  ...jest.requireActual('~/lib/utils/common_utils'),
  isLoggedIn: jest.fn(),
}));
jest.mock('~/work_items/board/graphql/cache_updates');

const { groupingStrategyFor } = grouping;

Vue.use(VueApollo);

describe('BoardView', () => {
  let wrapper;

  const groupValuesHandler = jest.fn();
  const gateDataHandler = jest.fn();
  // CE and EE use different queries here (CE has a placeholder, EE has the real
  // status queries), so pull them from whichever strategy the board actually resolves.
  const { valuesQuery: groupValuesQuery, gateQuery } = groupingStrategyFor('status');

  const queryVariables = { state: 'opened', sort: 'CREATED_DESC' };

  const findBoardSkeleton = () => wrapper.findComponent(BoardSkeleton);
  const findBoardColumns = () => wrapper.findAllComponents(BoardColumn);
  const findAllGroupsHiddenPrompt = () => wrapper.findComponentByTestId('all-groups-hidden-prompt');

  let apolloProvider;
  let controlledApollo;

  const createComponent = ({
    props = {},
    visibleGroups = null,
    visibleGroupsLoaded = true,
    glFeatures = {},
    duoRemoteFlowsAvailability = false,
    handlers = [],
    controlled = false,
  } = {}) => {
    const allHandlers = [
      [groupValuesQuery, groupValuesHandler],
      // In EE both are the same query, so one handler answers for both.
      ...(gateQuery && gateQuery !== groupValuesQuery ? [[gateQuery, gateDataHandler]] : []),
      ...handlers,
    ];

    if (controlled) {
      controlledApollo = createControlledMockApollo(allHandlers);
      ({ apolloProvider } = controlledApollo);
    } else {
      apolloProvider = createMockApollo(allHandlers);
    }

    wrapper = shallowMountExtended(BoardView, {
      apolloProvider,
      provide: {
        glFeatures,
        duoRemoteFlowsAvailability,
      },
      propsData: {
        rootPageFullPath: 'full/path',
        queryVariables,
        // `true` by default so the group values query fires immediately, matching
        // the common case in tests below that aren't specifically about loading.
        visibleGroups,
        visibleGroupsLoaded,
        ...props,
      },
    });
  };

  beforeEach(() => {
    groupValuesHandler.mockResolvedValue(buildAllowedStatusesResponse([]));
    gateDataHandler.mockResolvedValue(buildWorkItemTypesResponse());
  });

  // Statuses don't exist in CE, so the placeholder strategy extracts no values
  // and the board just renders no columns. That's correct behavior, not a bug.
  describe('grouping by status', () => {
    it('renders no column groups', async () => {
      createComponent();
      await waitForPromises();

      expect(findBoardColumns()).toHaveLength(0);
    });

    it('renders no skeleton once settled', async () => {
      createComponent();
      await waitForPromises();

      expect(findBoardSkeleton().exists()).toBe(false);
    });

    it('reports no error', async () => {
      createComponent();
      await waitForPromises();

      expect(Sentry.captureException).not.toHaveBeenCalled();
      expect(wrapper.emitted('set-error')).toBeUndefined();
    });
  });

  describe('tracking', () => {
    const { bindInternalEventDocument } = useMockInternalEventsTracking();

    it('tracks the board being viewed on mount, labelled with the grouping attribute', async () => {
      createComponent();
      await waitForPromises();
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      expect(trackEventSpy).toHaveBeenCalledTimes(1);
      expect(trackEventSpy).toHaveBeenCalledWith(
        'view_work_item_board',
        { label: 'status' },
        undefined,
      );
    });

    describe('when props change', () => {
      let trackEventSpy;

      beforeEach(async () => {
        createComponent();
        await waitForPromises();
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));
        await wrapper.setProps({ collapsedGroups: ['status:1'] });
        await waitForPromises();
      });

      it('does not track again', () => {
        expect(trackEventSpy).toHaveBeenCalledTimes(1);
      });
    });
  });

  describe('when a work item is created on the board', () => {
    const createdWorkItem = buildWorkItemNode(42);

    const requestCreate = async () => {
      wrapper.findComponent(BoardColumn).vm.$emit('create-item', mockStatus);
      await waitForPromises();
      wrapper.findComponent(CreateWorkItemModal).vm.$emit('work-item-created', createdWorkItem);
      await waitForPromises();
    };

    beforeEach(() => {
      jest.spyOn(grouping, 'groupingStrategyFor').mockReturnValue({
        property: 'status',
        valuesQuery: groupValuesQuery,
        extractValues: () => [mockStatus],
        groupFilter: (value) => ({ status: { name: value.name } }),
        headerDecoration: () => ({ type: 'none' }),
        moveInput: () => ({}),
        newItemDraft: () => ({}),
        patchCard: () => {},
        itemValueId: () => mockStatus.id,
      });
      groupValuesHandler.mockResolvedValue(buildAllowedStatusesResponse([mockStatus]));
    });

    describe.each`
      isGroup  | hideNamespaceSelector
      ${true}  | ${false}
      ${false} | ${true}
    `('when queryVariables.isGroup is $isGroup', ({ isGroup, hideNamespaceSelector }) => {
      beforeEach(async () => {
        createComponent({ props: { queryVariables: { ...queryVariables, isGroup } } });
        await waitForPromises();
        wrapper.findComponent(BoardColumn).vm.$emit('create-item', mockStatus);
        await waitForPromises();
      });

      it(`passes hideNamespaceSelector as ${hideNamespaceSelector} to the modal`, () => {
        expect(wrapper.findComponent(CreateWorkItemModal).props('hideNamespaceSelector')).toBe(
          hideNamespaceSelector,
        );
      });
    });

    describe.each`
      flag     | duoAvailable | loggedIn | expected
      ${true}  | ${true}      | ${true}  | ${true}
      ${true}  | ${false}     | ${true}  | ${false}
      ${false} | ${true}      | ${true}  | ${false}
      ${true}  | ${true}      | ${false} | ${false}
    `(
      'when the flag is $flag, Duo remote flows are $duoAvailable and logged in is $loggedIn',
      ({ flag, duoAvailable, loggedIn, expected }) => {
        beforeEach(async () => {
          isLoggedIn.mockReturnValue(loggedIn);
          createComponent({
            glFeatures: { planningViewBoardAiSessions: flag },
            duoRemoteFlowsAvailability: duoAvailable,
          });
          await waitForPromises();
        });

        it(`passes includeAiSessions=${expected} to the columns`, () => {
          expect(wrapper.findComponent(BoardColumn).props('includeAiSessions')).toBe(expected);
        });
      },
    );

    it('inserts the created item using the REST query', async () => {
      const restQueryHandler = jest
        .fn()
        .mockResolvedValue(buildBoardRestWorkItemsResponse([createdWorkItem]));
      createComponent({
        handlers: [[getWorkItemsRestQuery, restQueryHandler]],
      });
      await waitForPromises();

      await requestCreate();

      expect(addWorkItemToColumn).toHaveBeenCalledWith(
        expect.objectContaining({ query: getWorkItemsRestQuery }),
      );
    });
  });

  describe('when realtime changes are matched for items already on the board', () => {
    const createdMatch = buildWorkItemNode(43);
    const updatedMatch = buildWorkItemNode(44);
    const otherStatus = buildStatus(2, 'Doing');

    // Matches the shape `handleWorkItemCreated`'s tests use above, except `itemValueId`
    // is parameterized so a test can target either column.
    const fakeStrategy = (targetStatusId) => ({
      property: 'status',
      valuesQuery: groupValuesQuery,
      extractValues: () => [mockStatus, otherStatus],
      groupFilter: (value) => ({ status: { name: value.name } }),
      headerDecoration: () => ({ type: 'none' }),
      moveInput: () => ({}),
      newItemDraft: () => ({}),
      patchCard: () => {},
      itemValueId: () => targetStatusId,
    });

    beforeEach(() => {
      groupValuesHandler.mockResolvedValue(buildAllowedStatusesResponse([mockStatus, otherStatus]));
    });

    it('inserts a matched created item into the column its grouped value points to', async () => {
      jest.spyOn(grouping, 'groupingStrategyFor').mockReturnValue(fakeStrategy(otherStatus.id));
      createComponent();
      await waitForPromises();

      wrapper.setProps({ realtimeMatches: { created: [createdMatch], updated: [] } });
      await waitForPromises();

      expect(addWorkItemToColumn).toHaveBeenCalledWith(
        expect.objectContaining({
          workItem: createdMatch,
          index: 0,
          variables: expect.objectContaining({ status: { name: otherStatus.name } }),
        }),
      );
      expect(adjustWorkItemCountInColumn).toHaveBeenCalledWith(
        expect.objectContaining({ delta: 1 }),
      );
    });

    it('does not insert a matched created item whose grouped value has no column', async () => {
      jest
        .spyOn(grouping, 'groupingStrategyFor')
        .mockReturnValue(fakeStrategy('gid://gitlab/WorkItems::Statuses::Custom::Status/999'));
      createComponent();
      await waitForPromises();

      wrapper.setProps({ realtimeMatches: { created: [createdMatch], updated: [] } });
      await waitForPromises();

      expect(addWorkItemToColumn).not.toHaveBeenCalled();
    });

    describe('under manual sort', () => {
      const manualSortQueryVariables = { ...queryVariables, sort: RELATIVE_POSITION_ASC };

      describe('when it has nothing left to load', () => {
        let nodes;

        beforeEach(async () => {
          jest.spyOn(grouping, 'groupingStrategyFor').mockReturnValue(fakeStrategy(otherStatus.id));
          nodes = [buildWorkItemNode(1), buildWorkItemNode(2), buildWorkItemNode(3)];
          readWorkItemConnectionFromColumn.mockReturnValue({
            nodes,
            pageInfo: { hasNextPage: false },
          });
          createComponent({ props: { queryVariables: manualSortQueryVariables } });
          await waitForPromises();
          wrapper.setProps({ realtimeMatches: { created: [createdMatch], updated: [] } });
          await waitForPromises();
        });

        it('appends a matched created item to the end of the column', () => {
          expect(addWorkItemToColumn).toHaveBeenCalledWith(
            expect.objectContaining({ workItem: createdMatch, index: nodes.length }),
          );
          expect(adjustWorkItemCountInColumn).toHaveBeenCalledWith(
            expect.objectContaining({ delta: 1 }),
          );
        });
      });

      describe('when the column has more pages to load', () => {
        beforeEach(async () => {
          jest.spyOn(grouping, 'groupingStrategyFor').mockReturnValue(fakeStrategy(otherStatus.id));
          readWorkItemConnectionFromColumn.mockReturnValue({
            nodes: [buildWorkItemNode(1)],
            pageInfo: { hasNextPage: true },
          });
          createComponent({ props: { queryVariables: manualSortQueryVariables } });
          await waitForPromises();
          wrapper.setProps({ realtimeMatches: { created: [createdMatch], updated: [] } });
          await waitForPromises();
        });

        it('skips a matched created item but still bumps the count', () => {
          expect(addWorkItemToColumn).not.toHaveBeenCalled();
          expect(adjustWorkItemCountInColumn).toHaveBeenCalledWith(
            expect.objectContaining({ delta: 1 }),
          );
        });
      });
    });

    it('ignores a matched created item already in its target column', async () => {
      jest.spyOn(grouping, 'groupingStrategyFor').mockReturnValue(fakeStrategy(otherStatus.id));
      readWorkItemConnectionFromColumn.mockReturnValue({
        nodes: [createdMatch],
        pageInfo: { hasNextPage: false },
      });
      createComponent();
      await waitForPromises();

      wrapper.setProps({ realtimeMatches: { created: [createdMatch], updated: [] } });
      await waitForPromises();

      expect(addWorkItemToColumn).not.toHaveBeenCalled();
      expect(adjustWorkItemCountInColumn).not.toHaveBeenCalled();
    });

    it('moves a matched updated item into its new column', async () => {
      jest.spyOn(grouping, 'groupingStrategyFor').mockReturnValue(fakeStrategy(otherStatus.id));
      readWorkItemFromColumn.mockImplementation(({ variables }) =>
        variables.status?.name === mockStatus.name ? updatedMatch : null,
      );
      createComponent();
      await waitForPromises();

      wrapper.setProps({ realtimeMatches: { created: [], updated: [updatedMatch] } });
      await waitForPromises();

      expect(removeWorkItemFromColumn).toHaveBeenCalledWith(
        expect.objectContaining({
          workItemId: updatedMatch.id,
          variables: expect.objectContaining({ status: { name: mockStatus.name } }),
        }),
      );
      expect(addWorkItemToColumn).toHaveBeenCalledWith(
        expect.objectContaining({
          workItem: updatedMatch,
          variables: expect.objectContaining({ status: { name: otherStatus.name } }),
        }),
      );
    });

    it('does not move a matched updated item that is already in the right column', async () => {
      jest.spyOn(grouping, 'groupingStrategyFor').mockReturnValue(fakeStrategy(mockStatus.id));
      readWorkItemFromColumn.mockImplementation(({ variables }) =>
        variables.status?.name === mockStatus.name ? updatedMatch : null,
      );
      createComponent();
      await waitForPromises();

      wrapper.setProps({ realtimeMatches: { created: [], updated: [updatedMatch] } });
      await waitForPromises();

      expect(removeWorkItemFromColumn).not.toHaveBeenCalled();
      expect(addWorkItemToColumn).not.toHaveBeenCalled();
    });
  });

  describe('when the detail panel reports a work item on a filtered board', () => {
    const workItem = buildWorkItemNode(45);
    const changedWorkItem = { ...workItem, title: 'Changed in the panel' };
    const otherWorkItem = buildWorkItemNode(46);
    const otherStatus = buildStatus(2, 'Doing');
    let restQueryHandler;

    const mockStrategy = (targetStatusId) => {
      jest.spyOn(grouping, 'groupingStrategyFor').mockReturnValue({
        property: 'status',
        valuesQuery: groupValuesQuery,
        extractValues: () => [mockStatus, otherStatus],
        groupFilter: (value) => ({ status: { name: value.name } }),
        headerDecoration: () => ({ type: 'none' }),
        moveInput: () => ({}),
        newItemDraft: () => ({}),
        patchCard: () => {},
        itemValueId: () => targetStatusId,
      });
    };

    const createFilteredBoard = async ({ props = {}, controlled = false } = {}) => {
      createComponent({
        props: { hasActiveFilters: true, ...props },
        handlers: [[getWorkItemsRestQuery, restQueryHandler]],
        controlled,
      });
      if (controlled) {
        await controlledApollo.resolveAll();
      } else {
        await waitForPromises();
      }
    };

    // The panel reports the Apollo result, so the same id with a new object means a change.
    const reportWorkItem = async (updatedWorkItem) => {
      wrapper.setProps({ updatedWorkItem });
      await waitForPromises();
    };

    beforeEach(() => {
      groupValuesHandler.mockResolvedValue(buildAllowedStatusesResponse([mockStatus, otherStatus]));
      restQueryHandler = jest.fn().mockResolvedValue(buildBoardRestWorkItemsResponse([workItem]));
      readWorkItemFromColumn.mockImplementation(({ variables }) =>
        variables.status?.name === mockStatus.name ? workItem : null,
      );
    });

    describe('when the panel loads a work item', () => {
      beforeEach(async () => {
        mockStrategy(mockStatus.id);
        await createFilteredBoard();
        await reportWorkItem(workItem);
      });

      it('does not check the filters', () => {
        expect(restQueryHandler).not.toHaveBeenCalled();
      });
    });

    describe('when the panel loads another work item', () => {
      beforeEach(async () => {
        mockStrategy(mockStatus.id);
        await createFilteredBoard();
        await reportWorkItem(workItem);
        await reportWorkItem(otherWorkItem);
      });

      it('does not check the filters', () => {
        expect(restQueryHandler).not.toHaveBeenCalled();
      });
    });

    it('moves a loaded work item to its column from the cache', async () => {
      mockStrategy(otherStatus.id);
      await createFilteredBoard();

      await reportWorkItem(workItem);

      expect(restQueryHandler).not.toHaveBeenCalled();
      expect(addWorkItemToColumn).toHaveBeenCalledWith(
        expect.objectContaining({
          workItem,
          variables: expect.objectContaining({ status: { name: otherStatus.name } }),
        }),
      );
    });

    describe('when the loaded work item changes', () => {
      beforeEach(async () => {
        mockStrategy(mockStatus.id);
        await createFilteredBoard();
        await reportWorkItem(workItem);
        await reportWorkItem(changedWorkItem);
      });

      it('checks the filters of the matching column', () => {
        expect(restQueryHandler).toHaveBeenCalledTimes(1);
        expect(restQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            iid: workItem.iid,
            firstPageSize: 1,
            status: { name: mockStatus.name },
          }),
        );
      });
    });

    describe('when a work item loaded before the board mounted changes', () => {
      beforeEach(async () => {
        mockStrategy(mockStatus.id);
        await createFilteredBoard({ props: { updatedWorkItem: workItem } });
        await reportWorkItem(changedWorkItem);
      });

      it('checks the filters', () => {
        expect(restQueryHandler).toHaveBeenCalledTimes(1);
      });
    });

    describe('when the filter check of a changed work item is in flight', () => {
      const resolveFilterCheck = (nodes) =>
        controlledApollo.resolveQuery(
          getWorkItemsRestQuery,
          buildBoardRestWorkItemsResponse(nodes),
        );

      beforeEach(async () => {
        mockStrategy(mockStatus.id);
        await createFilteredBoard({ controlled: true });
        await reportWorkItem(workItem);
        await reportWorkItem(changedWorkItem);
      });

      it('applies the result after the panel loads another work item', async () => {
        await reportWorkItem(otherWorkItem);
        await resolveFilterCheck([]);

        expect(removeWorkItemFromColumn).toHaveBeenCalledWith(
          expect.objectContaining({ workItemId: workItem.id }),
        );
      });

      describe('when the work item changes again', () => {
        beforeEach(async () => {
          await reportWorkItem({ ...changedWorkItem, title: 'Changed again' });
        });

        it('does not apply the older result', async () => {
          await resolveFilterCheck([]);
          await resolveFilterCheck([workItem]);

          expect(restQueryHandler).toHaveBeenCalledTimes(2);
          expect(removeWorkItemFromColumn).not.toHaveBeenCalled();
        });

        it('applies the newer result', async () => {
          await resolveFilterCheck([workItem]);
          await resolveFilterCheck([]);

          expect(removeWorkItemFromColumn).toHaveBeenCalledTimes(1);
        });
      });
    });
  });

  describe('fields hidden on cards', () => {
    const otherStatus = buildStatus(2, 'Doing');

    const strategyFor = (property) => ({
      property,
      valuesQuery: groupValuesQuery,
      extractValues: () => [mockStatus, otherStatus],
      groupFilter: (value) => ({ status: { name: value.name } }),
      headerDecoration: () => ({ type: 'none' }),
      moveInput: () => ({}),
      newItemDraft: () => ({}),
      patchCard: () => {},
    });

    const createGroupedBy = async (property, hiddenMetadataKeys) => {
      jest.spyOn(grouping, 'groupingStrategyFor').mockReturnValue(strategyFor(property));
      createComponent({ props: { hiddenMetadataKeys } });
      await waitForPromises();
    };

    const columnHiddenKeys = () =>
      findBoardColumns().wrappers.map((column) => column.props('hiddenMetadataKeys'));

    beforeEach(() => {
      groupValuesHandler.mockResolvedValue(buildAllowedStatusesResponse([mockStatus, otherStatus]));
    });

    describe('when grouped by status', () => {
      it('hides the status on the cards of every column', async () => {
        await createGroupedBy('status', []);

        expect(columnHiddenKeys()).toEqual([[METADATA_KEYS.STATUS], [METADATA_KEYS.STATUS]]);
      });

      it('keeps the fields the user hid', async () => {
        await createGroupedBy('status', [METADATA_KEYS.WEIGHT]);

        expect(findBoardColumns().at(0).props('hiddenMetadataKeys')).toEqual([
          METADATA_KEYS.WEIGHT,
          METADATA_KEYS.STATUS,
        ]);
      });

      describe('when the user already hid it', () => {
        beforeEach(async () => {
          await createGroupedBy('status', [METADATA_KEYS.STATUS]);
        });

        it('does not add status twice', () => {
          expect(findBoardColumns().at(0).props('hiddenMetadataKeys')).toEqual([
            METADATA_KEYS.STATUS,
          ]);
        });
      });

      it('does not change the fields the user hid', async () => {
        const hiddenMetadataKeys = [METADATA_KEYS.WEIGHT];
        await createGroupedBy('status', hiddenMetadataKeys);

        expect(hiddenMetadataKeys).toEqual([METADATA_KEYS.WEIGHT]);
      });
    });

    describe('when the grouping property is in the card field map', () => {
      afterEach(() => {
        delete CARD_METADATA_KEY_BY_GROUP_PROPERTY.newProperty;
      });

      describe.each(Object.entries(CARD_METADATA_KEY_BY_GROUP_PROPERTY))(
        'when grouped by %s',
        (property, metadataKey) => {
          beforeEach(async () => {
            await createGroupedBy(property, [METADATA_KEYS.WEIGHT]);
          });

          it('hides the mapped field', () => {
            expect(columnHiddenKeys()).toEqual([
              [METADATA_KEYS.WEIGHT, metadataKey],
              [METADATA_KEYS.WEIGHT, metadataKey],
            ]);
          });
        },
      );

      it('hides the field of a property added to the map', async () => {
        CARD_METADATA_KEY_BY_GROUP_PROPERTY.newProperty = METADATA_KEYS.LABELS;

        await createGroupedBy('newProperty', []);

        expect(columnHiddenKeys()).toEqual([[METADATA_KEYS.LABELS], [METADATA_KEYS.LABELS]]);
      });
    });

    describe('when the grouping property is not in the card field map', () => {
      it('shows the fields following the ones the user hid', async () => {
        await createGroupedBy('milestone', [METADATA_KEYS.WEIGHT]);

        expect(columnHiddenKeys()).toEqual([[METADATA_KEYS.WEIGHT], [METADATA_KEYS.WEIGHT]]);
      });
    });
  });

  describe('fetching group values', () => {
    describe('when visibleGroups is null', () => {
      beforeEach(async () => {
        createComponent({ visibleGroups: null });
        await waitForPromises();
      });

      it('fetches the group values for the namespace', () => {
        expect(groupValuesHandler).toHaveBeenCalledWith({ fullPath: 'full/path' });
      });
    });

    describe('when an explicit list is configured', () => {
      beforeEach(async () => {
        createComponent({ visibleGroups: ['status:1', 'status:2'] });
        await waitForPromises();
      });

      it('fetches the group values unscoped', () => {
        expect(groupValuesHandler).toHaveBeenCalledWith({ fullPath: 'full/path' });
      });
    });

    describe('when no group is visible', () => {
      beforeEach(async () => {
        createComponent({ visibleGroups: [] });
        await waitForPromises();
      });

      it('still fetches the group values', () => {
        expect(groupValuesHandler).toHaveBeenCalledWith({ fullPath: 'full/path' });
      });

      it('tells the user all groups are hidden', () => {
        expect(findAllGroupsHiddenPrompt().exists()).toBe(true);
      });
    });
  });
});
