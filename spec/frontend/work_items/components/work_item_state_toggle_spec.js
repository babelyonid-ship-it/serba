import { GlButton, GlLink } from '@gitlab/ui';
import { cloneDeep } from 'lodash-es';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import { TEST_HOST } from 'helpers/test_constants';
import { mockTracking } from 'helpers/tracking_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended, mountExtended } from 'helpers/vue_test_utils_helper';
import WorkItemStateToggle from '~/work_items/components/work_item_state_toggle.vue';
import {
  STATE_EVENT_CLOSE,
  STATE_EVENT_REOPEN,
  STATE_CLOSED,
  STATE_OPEN,
  TRACKING_CATEGORY_SHOW,
  WORK_ITEM_TYPE_NAME_EPIC,
  WORK_ITEM_TYPE_NAME_KEY_RESULT,
  WORK_ITEM_TYPE_NAME_OBJECTIVE,
  WORK_ITEM_TYPE_NAME_TASK,
} from '~/work_items/constants';
import { updateCountsForParent } from '~/work_items/graphql/cache_utils';
import updateWorkItemMutation from '~/work_items/graphql/update_work_item.mutation.graphql';
import workItemByIidQuery from '~/work_items/graphql/work_item_by_iid.query.graphql';
import workItemLinkedItemsQuery from '~/work_items/graphql/work_item_linked_items.query.graphql';
import workItemOpenChildCountQuery from '~/work_items/graphql/open_child_count.query.graphql';
import {
  updateWorkItemMutationResponseFactory,
  mockBlockedByLinkedItem,
  mockBlockedByOpenAndClosedLinkedItems,
  mockLinkedItemChildFeatures,
  workItemByIidResponseFactory,
  workItemBlockedByLinkedItemsResponseWithFeatures,
  workItemNoBlockedByLinkedItemsResponseWithFeatures,
  mockOpenChildrenCountWithFeatures,
  mockNoOpenChildrenCountWithFeatures,
} from 'ee_else_ce_jest/work_items/mock_data';

jest.mock('~/work_items/graphql/cache_utils', () => ({
  updateCountsForParent: jest.fn(),
}));

describe('Work Item State toggle button component', () => {
  let wrapper;

  Vue.use(VueApollo);

  const workItemQueryResponse = workItemByIidResponseFactory();
  const closedAndOpenLinkedItemsResponse = {
    data: {
      namespace: {
        __typename: 'Namespace',
        id: 'gid://gitlab/Group/1',
        workItem: {
          id: 'gid://gitlab/WorkItem/2',
          features: {
            linkedItems: {
              ...mockBlockedByOpenAndClosedLinkedItems,
              linkedItems: {
                ...mockBlockedByOpenAndClosedLinkedItems.linkedItems,
                nodes: mockBlockedByOpenAndClosedLinkedItems.linkedItems.nodes.map((node) => ({
                  ...node,
                  workItem: { ...node.workItem, features: mockLinkedItemChildFeatures },
                })),
              },
            },
            __typename: 'WorkItemFeatures',
          },
          __typename: 'WorkItem',
        },
      },
    },
  };

  const mutationSuccessHandler = jest
    .fn()
    .mockResolvedValue(updateWorkItemMutationResponseFactory());
  const querySuccessHander = jest.fn().mockResolvedValue(workItemQueryResponse);
  const workItemBlockedByItemsSuccessHandler = jest
    .fn()
    .mockResolvedValue(workItemNoBlockedByLinkedItemsResponseWithFeatures);
  const openChildCountSuccessHandler = jest
    .fn()
    .mockResolvedValue(mockNoOpenChildrenCountWithFeatures);

  const blockedByResponseForGuard = cloneDeep(workItemBlockedByLinkedItemsResponseWithFeatures);

  const findStateToggleButton = () => wrapper.findComponent(GlButton);
  const findBlockedByModal = () => wrapper.findByTestId('blocked-by-issues-modal');
  const findBlockedByModalLinkAt = (index) =>
    findBlockedByModal().findAllComponents(GlLink).at(index);
  const findOpenChildrenModal = () => wrapper.findByTestId('open-children-warning-modal');

  const { id, iid } = workItemQueryResponse.data.namespace.workItem;

  const createComponent = ({
    mutationHandler = mutationSuccessHandler,
    workItemLinkedItemsHandler = workItemBlockedByItemsSuccessHandler,
    workItemOpenChildCountHandler = openChildCountSuccessHandler,
    canUpdate = true,
    workItemState = STATE_OPEN,
    workItemType = WORK_ITEM_TYPE_NAME_TASK,
    hasComment = false,
    disabled = false,
    parentId = null,
    beforeCommentSubmit = undefined,
    mountFn = shallowMountExtended,
  } = {}) => {
    wrapper = mountFn(WorkItemStateToggle, {
      apolloProvider: createMockApollo([
        [updateWorkItemMutation, mutationHandler],
        [workItemByIidQuery, querySuccessHander],
        [workItemLinkedItemsQuery, workItemLinkedItemsHandler],
        [workItemOpenChildCountQuery, workItemOpenChildCountHandler],
      ]),
      propsData: {
        workItemId: id,
        workItemIid: iid,
        fullPath: 'test-project-path',
        workItemState,
        workItemType,
        canUpdate,
        hasComment,
        disabled,
        parentId,
        ...(beforeCommentSubmit && { beforeCommentSubmit }),
      },
    });
  };

  describe('when disabled prop is set', () => {
    beforeEach(() => {
      createComponent({
        disabled: true,
      });
    });

    it('disables button', () => {
      expect(findStateToggleButton().props('disabled')).toBe(true);
    });
  });

  describe('work item State button text', () => {
    describe.each`
      workItemState   | workItemType                      | buttonText
      ${STATE_OPEN}   | ${WORK_ITEM_TYPE_NAME_TASK}       | ${'Close task'}
      ${STATE_CLOSED} | ${WORK_ITEM_TYPE_NAME_TASK}       | ${'Reopen task'}
      ${STATE_OPEN}   | ${WORK_ITEM_TYPE_NAME_OBJECTIVE}  | ${'Close objective'}
      ${STATE_CLOSED} | ${WORK_ITEM_TYPE_NAME_OBJECTIVE}  | ${'Reopen objective'}
      ${STATE_OPEN}   | ${WORK_ITEM_TYPE_NAME_KEY_RESULT} | ${'Close key result'}
      ${STATE_CLOSED} | ${WORK_ITEM_TYPE_NAME_KEY_RESULT} | ${'Reopen key result'}
    `(
      'when "$workItemType" state is "$workItemState"',
      ({ workItemState, workItemType, buttonText }) => {
        beforeEach(() => {
          createComponent({ workItemState, workItemType });
        });

        it('has the matching button text', () => {
          expect(findStateToggleButton().text()).toBe(buttonText);
        });
      },
    );

    describe.each`
      workItemState   | workItemType                      | buttonText
      ${STATE_OPEN}   | ${WORK_ITEM_TYPE_NAME_TASK}       | ${'Comment and close task'}
      ${STATE_CLOSED} | ${WORK_ITEM_TYPE_NAME_TASK}       | ${'Comment and reopen task'}
      ${STATE_OPEN}   | ${WORK_ITEM_TYPE_NAME_OBJECTIVE}  | ${'Comment and close objective'}
      ${STATE_CLOSED} | ${WORK_ITEM_TYPE_NAME_OBJECTIVE}  | ${'Comment and reopen objective'}
      ${STATE_OPEN}   | ${WORK_ITEM_TYPE_NAME_KEY_RESULT} | ${'Comment and close key result'}
      ${STATE_CLOSED} | ${WORK_ITEM_TYPE_NAME_KEY_RESULT} | ${'Comment and reopen key result'}
    `(
      'when "$workItemType" state is "$workItemState" and hasComment is true',
      ({ workItemState, workItemType, buttonText }) => {
        beforeEach(() => {
          createComponent({ workItemState, workItemType, hasComment: true });
        });

        it('has the matching button text', () => {
          expect(findStateToggleButton().text()).toBe(buttonText);
        });
      },
    );
  });

  describe('when updating the state', () => {
    it('calls a mutation', () => {
      createComponent();

      findStateToggleButton().vm.$emit('click');

      expect(mutationSuccessHandler).toHaveBeenCalledWith(
        expect.objectContaining({
          input: {
            id,
            stateEvent: STATE_EVENT_CLOSE,
          },
        }),
      );
    });

    it('calls a mutation with REOPEN', () => {
      createComponent({
        workItemState: STATE_CLOSED,
      });

      findStateToggleButton().vm.$emit('click');

      expect(mutationSuccessHandler).toHaveBeenCalledWith(
        expect.objectContaining({
          input: {
            id,
            stateEvent: STATE_EVENT_REOPEN,
          },
        }),
      );
    });

    describe('when hasComment is true', () => {
      beforeEach(async () => {
        createComponent({ hasComment: true });
        findStateToggleButton().vm.$emit('click');
        await waitForPromises();
      });

      it('emits `submit-comment`', () => {
        expect(wrapper.emitted('submit-comment')).toBeDefined();
      });
    });

    describe('with a `beforeCommentSubmit` guard', () => {
      describe('when the guard resolves false', () => {
        let beforeCommentSubmit;
        let mutationHandler;

        beforeEach(async () => {
          beforeCommentSubmit = jest.fn().mockResolvedValue(false);
          mutationHandler = jest.fn().mockResolvedValue(updateWorkItemMutationResponseFactory());
          createComponent({ hasComment: true, beforeCommentSubmit, mutationHandler });
          await waitForPromises();
          findStateToggleButton().vm.$emit('click');
          await waitForPromises();
        });

        it('does not update or emit', () => {
          expect(beforeCommentSubmit).toHaveBeenCalledTimes(1);
          expect(mutationHandler).not.toHaveBeenCalled();
          expect(wrapper.emitted('submit-comment')).toBeUndefined();
          expect(wrapper.emitted('work-item-state-updated')).toBeUndefined();
        });
      });

      describe('when the guard resolves true', () => {
        let mutationHandler;

        beforeEach(async () => {
          const beforeCommentSubmit = jest.fn().mockResolvedValue(true);
          mutationHandler = jest.fn().mockResolvedValue(updateWorkItemMutationResponseFactory());
          createComponent({ hasComment: true, beforeCommentSubmit, mutationHandler });
          await waitForPromises();
          findStateToggleButton().vm.$emit('click');
          await waitForPromises();
        });

        it('updates and emits `submit-comment`', () => {
          expect(mutationHandler).toHaveBeenCalledTimes(1);
          expect(wrapper.emitted('submit-comment')).toHaveLength(1);
        });
      });

      describe('when hasComment is false', () => {
        let beforeCommentSubmit;
        let mutationHandler;

        beforeEach(async () => {
          beforeCommentSubmit = jest.fn().mockResolvedValue(false);
          mutationHandler = jest.fn().mockResolvedValue(updateWorkItemMutationResponseFactory());
          createComponent({ hasComment: false, beforeCommentSubmit, mutationHandler });
          await waitForPromises();
          findStateToggleButton().vm.$emit('click');
          await waitForPromises();
        });

        it('does not call the guard', () => {
          expect(beforeCommentSubmit).not.toHaveBeenCalled();
          expect(mutationHandler).toHaveBeenCalledTimes(1);
        });
      });

      it.each`
        scenario                | handlerKey                         | modalId
        ${'blocked by items'}   | ${'workItemLinkedItemsHandler'}    | ${'blocked-by-issues-modal'}
        ${'with open children'} | ${'workItemOpenChildCountHandler'} | ${'open-children-warning-modal'}
      `(
        'shows the confirmation modal only after the guard resolves true for $scenario',
        async ({ handlerKey, modalId }) => {
          const handlers = {
            workItemLinkedItemsHandler: jest
              .fn()
              .mockResolvedValue(
                handlerKey === 'workItemLinkedItemsHandler'
                  ? blockedByResponseForGuard
                  : workItemNoBlockedByLinkedItemsResponseWithFeatures,
              ),
            workItemOpenChildCountHandler: jest
              .fn()
              .mockResolvedValue(
                handlerKey === 'workItemOpenChildCountHandler'
                  ? mockOpenChildrenCountWithFeatures
                  : mockNoOpenChildrenCountWithFeatures,
              ),
          };
          const beforeCommentSubmit = jest
            .fn()
            .mockResolvedValueOnce(false)
            .mockResolvedValue(true);
          createComponent({
            hasComment: true,
            beforeCommentSubmit,
            mountFn: mountExtended,
            ...handlers,
          });
          await waitForPromises();
          const findRenderedModal = () => document.getElementById(modalId);

          findStateToggleButton().vm.$emit('click');
          await waitForPromises();

          expect(beforeCommentSubmit).toHaveBeenCalledTimes(1);
          expect(findRenderedModal()).toBeNull();

          findStateToggleButton().vm.$emit('click');
          await waitForPromises();

          expect(beforeCommentSubmit).toHaveBeenCalledTimes(2);
          expect(findRenderedModal()).not.toBeNull();
        },
      );
    });

    describe('when the mutation was unsuccessful', () => {
      beforeEach(async () => {
        createComponent({ mutationHandler: jest.fn().mockRejectedValue('Error!') });
        findStateToggleButton().vm.$emit('click');
        await waitForPromises();
      });

      it('emits an error message', () => {
        expect(wrapper.emitted('error')).toEqual([
          ['Something went wrong while updating the Task. Please try again.'],
        ]);
      });
    });

    it('tracks editing the state', async () => {
      const trackingSpy = mockTracking(undefined, wrapper.element, jest.spyOn);

      createComponent();

      findStateToggleButton().vm.$emit('click');
      await waitForPromises();

      expect(trackingSpy).toHaveBeenCalledWith(TRACKING_CATEGORY_SHOW, 'updated_state', {
        category: TRACKING_CATEGORY_SHOW,
        label: 'item_state',
        property: 'type_Task',
        extra: { viewContext: 'full_screen' },
      });
    });

    describe('and the `parentId` prop is provided', () => {
      describe('when changing the state', () => {
        beforeEach(async () => {
          createComponent({ parentId: 'example-id' });
          findStateToggleButton().vm.$emit('click');
          await waitForPromises();
        });

        it('calls the `updateCountsForParent` cache util', () => {
          expect(updateCountsForParent).toHaveBeenCalledWith({
            cache: expect.anything(Object),
            parentId: 'example-id',
            isClosing: true,
            workItemType: WORK_ITEM_TYPE_NAME_TASK,
          });
        });
      });
    });
  });

  describe('with blocking issues', () => {
    const blockers = mockBlockedByLinkedItem.linkedItems.nodes;
    const blockedByResponse = cloneDeep(workItemBlockedByLinkedItemsResponseWithFeatures);
    blockedByResponse.data.namespace.workItem.features.linkedItems.linkedItems.nodes.forEach(
      ({ workItem }) => {
        Object.assign(workItem, { webUrl: `${TEST_HOST}${workItem.webPath}` });
      },
    );

    beforeEach(async () => {
      createComponent({
        workItemLinkedItemsHandler: jest.fn().mockResolvedValue(blockedByResponse),
      });
      await waitForPromises();
    });

    it('has title text', () => {
      expect(findBlockedByModal().attributes('title')).toBe(
        'Are you sure you want to close this blocked task?',
      );
    });

    it('has body text', () => {
      expect(findBlockedByModal().text()).toContain(
        'This task is currently blocked by the following items:',
      );
    });

    describe.each`
      ordinal     | index
      ${'first'}  | ${0}
      ${'second'} | ${1}
    `('$ordinal blocked-by issue link', ({ index }) => {
      it('has link text', () => {
        expect(findBlockedByModalLinkAt(index).text()).toBe(`#${blockers[index].workItem.iid}`);
      });

      it('links to `webPath`', () => {
        expect(findBlockedByModalLinkAt(index).attributes('href')).toBe(
          blockers[index].workItem.webPath,
        );
      });
    });

    it('does not show closed linked items', async () => {
      const blockersWithClosed = mockBlockedByOpenAndClosedLinkedItems.linkedItems.nodes;

      createComponent({
        workItemLinkedItemsHandler: jest.fn().mockResolvedValue(closedAndOpenLinkedItemsResponse),
        workItemType: WORK_ITEM_TYPE_NAME_EPIC,
      });
      await waitForPromises();

      expect(findBlockedByModal().findAllComponents(GlLink)).toHaveLength(
        blockersWithClosed.length - 1,
      );
    });
  });

  describe('with open child items', () => {
    beforeEach(async () => {
      createComponent({
        workItemOpenChildCountHandler: jest
          .fn()
          .mockResolvedValue(mockOpenChildrenCountWithFeatures),
        workItemType: WORK_ITEM_TYPE_NAME_EPIC,
      });
      await waitForPromises();
    });

    it('has title text', () => {
      expect(findOpenChildrenModal().attributes('title')).toBe(
        'Are you sure you want to close this epic?',
      );
    });

    it('has body text', () => {
      expect(findOpenChildrenModal().text()).toContain(
        'This epic has open child items. If you close this epic, they will remain open.',
      );
    });
  });
});
