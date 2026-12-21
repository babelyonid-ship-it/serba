import { GlIntersectionObserver } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VirtualList from 'vue-virtual-scroll-list';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { stubComponent } from 'helpers/stub_component';
import * as BoardUtils from 'ee/boards/boards_util';
import EpicLane from 'ee/boards/components/epic_lane.vue';
import EpicsSwimlanes from 'ee/boards/components/epics_swimlanes.vue';
import IssueLaneList from 'ee/boards/components/issues_lane_list.vue';
import SwimlanesLoadingSkeleton from 'ee/boards/components/swimlanes_loading_skeleton.vue';
import { EPIC_LANE_BASE_HEIGHT } from 'ee/boards/constants';
import epicsSwimlanesQuery from 'ee/boards/graphql/epics_swimlanes.query.graphql';
import BoardListHeader from 'ee_else_ce/boards/components/board_list_header.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import Draggable from '~/lib/utils/vue3compat/draggable_compat.vue';
import * as cacheUpdates from '~/boards/graphql/cache_updates';
import { mockLists, mockEpics, mockEpic, mockEpicSwimlanesResponse } from '../mock_data';

Vue.use(VueApollo);
jest.mock('ee/boards/boards_util');

describe('EpicsSwimlanes', () => {
  let wrapper;
  let mockApollo;
  const bufferSize = 100;

  const findDraggable = () => wrapper.findComponent(Draggable);
  const findLoadMoreEpicsButton = () => wrapper.findComponentByTestId('load-more-epics');
  const findUnassignedLaneList = () => wrapper.findComponent(IssueLaneList);
  const findLaneUnassignedIssues = () => wrapper.findByTestId('board-lane-unassigned-issues-title');
  const findToggleUnassignedLaneButton = () =>
    wrapper.findComponentByTestId('unassigned-lane-toggle');
  const findLoadMoreIssuesButton = () => wrapper.findByTestId('board-lane-load-more-issues-button');
  const findLoadingSkeleton = () => wrapper.findComponent(SwimlanesLoadingSkeleton);
  const findIntersectionObserver = () => wrapper.findComponent(GlIntersectionObserver);

  const epicsSwimlanesQueryHandlerSuccess = jest
    .fn()
    .mockResolvedValue(mockEpicSwimlanesResponse());
  const errorMessage = 'Failed to fetch issues';
  const epicsSwimlanesQueryHandlerFailure = jest.fn().mockRejectedValue(new Error(errorMessage));

  const createComponent = ({
    canAdminList = false,
    addColumnFormVisible = false,
    epicsSwimlanesQueryHandler = epicsSwimlanesQueryHandlerSuccess,
    typePolicies = {},
    stubs = {},
  } = {}) => {
    mockApollo = createMockApollo(
      [[epicsSwimlanesQuery, epicsSwimlanesQueryHandler]],
      {},
      {
        typePolicies: {
          Group: {
            fields: {
              board: {
                merge: true,
              },
            },
          },
          ...typePolicies,
        },
      },
    );
    const defaultProps = {
      lists: mockLists,
      boardId: 'gid://gitlab/Board/1',
    };

    wrapper = shallowMountExtended(EpicsSwimlanes, {
      propsData: { ...defaultProps, canAdminList, addColumnFormVisible, filters: {} },
      apolloProvider: mockApollo,
      stubs: {
        BoardListHeader: stubComponent(BoardListHeader, { props: ['listDragDisabled'] }),
        ...stubs,
      },
      provide: {
        fullPath: 'gitlab-org',
        boardType: 'group',
        disabled: false,
      },
    });
  };

  beforeEach(() => {
    jest.spyOn(BoardUtils, 'calculateSwimlanesBufferSize').mockReturnValue(bufferSize);
    cacheUpdates.setError = jest.fn();
  });

  afterEach(() => {
    mockApollo = null;
  });

  describe('reorder lists', () => {
    describe('when canAdminList prop is true', () => {
      beforeEach(async () => {
        createComponent({ canAdminList: true });
        await waitForPromises();
      });

      it('should return Draggable reference', () => {
        expect(findDraggable().exists()).toBe(true);
      });

      describe('when drag & dropping list', () => {
        beforeEach(async () => {
          findDraggable().vm.$emit('end', { oldIndex: 1, newIndex: 0 });
          await nextTick();
        });

        it('emits move-list event', () => {
          expect(wrapper.emitted('move-list')).toEqual([[{ oldIndex: 1, newIndex: 0 }]]);
        });
      });
    });

    describe('when canAdminList prop is false', () => {
      beforeEach(() => {
        createComponent();
      });

      it('should not return Draggable reference', () => {
        expect(findDraggable().exists()).toBe(false);
      });
    });
  });

  describe('template', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('displays BoardListHeader components for lists', () => {
      expect(wrapper.findAllComponents(BoardListHeader)).toHaveLength(4);
    });

    it('does not display IssueLaneList component by default', () => {
      expect(findUnassignedLaneList().exists()).toBe(false);
    });

    it('renders virtual-list', () => {
      const scrollableContainer = wrapper.findComponent({ ref: 'scrollableContainer' }).element;

      expect(BoardUtils.calculateSwimlanesBufferSize).toHaveBeenCalledWith(
        wrapper.element.offsetTop,
      );

      expect(wrapper.findComponent(VirtualList).props()).toMatchObject({
        remain: bufferSize,
        bench: bufferSize,
        size: EPIC_LANE_BASE_HEIGHT,
      });
      expect(wrapper.findComponent(VirtualList).props('scrollelement')).toBe(scrollableContainer);
    });

    it('renders epic lanes', () => {
      expect(wrapper.findAllComponents(EpicLane)).toHaveLength(mockEpics.length);
    });

    it('does not display load more epics button if there are no more epics', () => {
      expect(findLoadMoreEpicsButton().exists()).toBe(false);
    });

    it('does not add a shadow to the unassigned issues lane by default', () => {
      expect(findLaneUnassignedIssues().classes()).not.toContain('board-epic-lane-shadow');
    });

    describe('when toggling unassigned issues lane', () => {
      beforeEach(async () => {
        findToggleUnassignedLaneButton().vm.$emit('click');
        await nextTick();
      });

      it('displays IssueLaneList component', () => {
        expect(findLaneUnassignedIssues().classes()).toContain('board-epic-lane-shadow');
        expect(findUnassignedLaneList().exists()).toBe(true);
      });
    });

    it('makes non preset lists draggable', () => {
      expect(wrapper.findAll('[data-testid="board-header-container"]').at(1).classes()).toContain(
        'is-draggable',
      );
    });

    it('pauses list dragging while the add column form is open', async () => {
      createComponent({ canAdminList: true, addColumnFormVisible: true });
      await waitForPromises();

      const findHeaders = () => wrapper.findAllComponents(BoardListHeader).wrappers;
      expect(findDraggable().vm.$attrs.disabled).toBe(true);
      expect(findHeaders().map((header) => header.props('listDragDisabled'))).toEqual(
        mockLists.map(() => true),
      );

      await wrapper.setProps({ addColumnFormVisible: false });
      expect(findDraggable().vm.$attrs.disabled).toBe(false);
      expect(findHeaders().map((header) => header.props('listDragDisabled'))).toEqual(
        mockLists.map(() => false),
      );
    });

    it('does not make preset lists draggable', () => {
      expect(
        wrapper.findAll('[data-testid="board-header-container"]').at(0).classes(),
      ).not.toContain('is-draggable');
    });
    describe('unassigned issues lane', () => {
      it('does not add a shadow to the unassigned issues lane header by default', () => {
        expect(findLaneUnassignedIssues().classes()).not.toContain('show');
      });

      describe('when the intersection observer is hidden', () => {
        beforeEach(async () => {
          findIntersectionObserver().vm.$emit('disappear');
          await nextTick();
        });

        it('adds a shadow to the unassigned issues lane header', () => {
          expect(findLaneUnassignedIssues().classes()).toContain('show');
        });
      });
    });
  });

  describe('load more epics', () => {
    const queryLoadMoreHandler = jest.fn();

    beforeEach(async () => {
      queryLoadMoreHandler.mockResolvedValueOnce(mockEpicSwimlanesResponse({ hasNextPage: true }));
      queryLoadMoreHandler.mockResolvedValueOnce(
        mockEpicSwimlanesResponse({
          epics: [
            {
              ...mockEpic,
              id: 'gid://gitlab/Epic/417',
              userPreferences: {
                collapsed: false,
              },
            },
          ],
        }),
      );
      createComponent({ epicsSwimlanesQueryHandler: queryLoadMoreHandler });
      await waitForPromises();
    });

    it('fetches more epics on click on Load more epics button', async () => {
      expect(findLoadMoreEpicsButton().exists()).toBe(true);
      findLoadMoreEpicsButton().vm.$emit('click');

      await waitForPromises();

      expect(queryLoadMoreHandler).toHaveBeenCalledTimes(2);
    });
  });

  describe('when more epics are loaded after the board is scrolled', () => {
    // Same pagination policies as app/assets/javascripts/boards/index.js
    const typePolicies = {
      Board: { fields: { epics: { keyArgs: ['boardId', 'issueFilters'] } } },
      BoardEpicConnection: {
        merge(existing = { nodes: [] }, incoming, { args }) {
          return args.after
            ? { ...incoming, nodes: [...existing.nodes, ...incoming.nodes] }
            : incoming;
        },
      },
    };

    const epicsPage = ({ epics = mockEpics, hasNextPage = false } = {}) => ({
      data: {
        group: {
          id: 'gid://gitlab/Group/114',
          __typename: 'Group',
          board: {
            id: 'gid://gitlab/Board/1',
            __typename: 'Board',
            epics: {
              __typename: 'BoardEpicConnection',
              nodes: epics,
              pageInfo: { endCursor: 'cursor', hasNextPage },
            },
          },
        },
      },
    });

    beforeEach(async () => {
      const handler = jest
        .fn()
        .mockResolvedValueOnce(epicsPage({ hasNextPage: true }))
        .mockResolvedValueOnce(
          epicsPage({ epics: [{ ...mockEpics[0], id: 'gid://gitlab/Epic/417' }] }),
        );
      createComponent({
        epicsSwimlanesQueryHandler: handler,
        typePolicies,
        stubs: { VirtualList },
      });
      await waitForPromises();

      await wrapper.findByTestId('board-swimlanes').trigger('scroll');
      findLoadMoreEpicsButton().vm.$emit('click');
      await waitForPromises();
    });

    it('renders the lanes of the loaded epics', () => {
      expect(wrapper.findAllComponents(EpicLane)).toHaveLength(6);
    });
  });

  it('displays loading skeleton while data is loading', async () => {
    createComponent();

    expect(findLoadingSkeleton().exists()).toBe(true);

    await waitForPromises();

    expect(findLoadingSkeleton().exists()).toBe(false);
  });

  describe('Queries', () => {
    beforeEach(async () => {
      createComponent({ canAdminList: true });
      await waitForPromises();
    });

    it('fetches epics swimlanes with includeSubepics set to false', () => {
      expect(epicsSwimlanesQueryHandlerSuccess).toHaveBeenCalledWith({
        boardId: 'gid://gitlab/Board/1',
        fullPath: 'gitlab-org',
        isGroup: true,
        isProject: false,
        issueFilters: { includeSubepics: false },
        sort: 'TITLE_ASC',
      });
    });

    it('emits move-list event on reordering lists', () => {
      findDraggable().vm.$emit('end', {});

      expect(wrapper.emitted('move-list')).toHaveLength(1);
    });

    describe('unassigned issues lane', () => {
      it('collapses the unassigned issues lane by default', () => {
        expect(findUnassignedLaneList().exists()).toBe(false);
        expect(findLaneUnassignedIssues().exists()).toBe(true);
      });

      describe('when all issues are loaded', () => {
        beforeEach(async () => {
          findToggleUnassignedLaneButton().vm.$emit('click');
          await nextTick();
        });

        it('load more issues button does not display', () => {
          expect(findUnassignedLaneList().exists()).toBe(true);
          expect(findLoadMoreIssuesButton().exists()).toBe(false);
        });
      });

      describe('when there are more issues to load', () => {
        beforeEach(async () => {
          findToggleUnassignedLaneButton().vm.$emit('click');
          await nextTick();
          wrapper
            .findComponent(IssueLaneList)
            .vm.$emit('update-page-info', { hasNextPage: true, endCursor: 'xyz' }, mockLists[0].id);
          await nextTick();
        });

        it('load more issues button displays', () => {
          expect(findLoadMoreIssuesButton().exists()).toBe(true);
        });
      });
    });

    describe('when fetch epics swimlanes query fails', () => {
      beforeEach(async () => {
        createComponent({
          canAdminList: true,
          epicsSwimlanesQueryHandler: epicsSwimlanesQueryHandlerFailure,
        });
        await waitForPromises();
      });

      it('sets error', () => {
        expect(cacheUpdates.setError).toHaveBeenCalled();
      });
    });
  });
});
