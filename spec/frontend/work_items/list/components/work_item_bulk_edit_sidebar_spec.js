import { GlForm } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert, VARIANT_DANGER, VARIANT_INFO } from '~/alert';
import WorkItemBulkEditAssignee from '~/work_items/list/components/work_item_bulk_edit_assignee.vue';
import WorkItemBulkEditLabels from '~/work_items/list/components/work_item_bulk_edit_labels.vue';
import WorkItemBulkEditMilestone from '~/work_items/list/components/work_item_bulk_edit_milestone.vue';
import WorkItemBulkEditParent from '~/work_items/list/components/work_item_bulk_edit_parent.vue';
import WorkItemBulkEditSidebar from '~/work_items/list/components/work_item_bulk_edit_sidebar.vue';
import WorkItemBulkMove from '~/work_items/list/components/work_item_bulk_move.vue';
import workItemBulkUpdateMutation from '~/work_items/list/graphql/work_item_bulk_update.mutation.graphql';
import getAvailableBulkEditWidgets from '~/work_items/list/graphql/get_available_bulk_edit_widgets.query.graphql';
import {
  BULK_EDIT_NO_VALUE,
  WIDGET_TYPE_ASSIGNEES,
  WIDGET_TYPE_HEALTH_STATUS,
  WIDGET_TYPE_HIERARCHY,
  WIDGET_TYPE_LABELS,
  WIDGET_TYPE_MILESTONE,
} from '~/work_items/constants';
import { availableBulkEditWidgetsQueryResponse } from '../../mock_data';

jest.mock('~/alert');

Vue.use(VueApollo);

const availableWidgetsWithout = (widgetToExclude) => {
  const widgetNames = availableBulkEditWidgetsQueryResponse.data.namespace.workItemsWidgets.filter(
    (name) => name !== widgetToExclude,
  );
  return {
    data: {
      namespace: {
        ...availableBulkEditWidgetsQueryResponse.data.namespace,
        workItemsWidgets: widgetNames,
      },
    },
  };
};

describe('WorkItemBulkEditSidebar component', () => {
  let wrapper;

  const checkedItems = [
    {
      id: 'gid://gitlab/WorkItem/11',
      title: 'Work Item 11',
      workItemType: { id: 'gid://gitlab/WorkItems::Type/8' },
    },
    {
      id: 'gid://gitlab/WorkItem/22',
      title: 'Work Item 22',
      workItemType: { id: 'gid://gitlab/WorkItems::Type/5' },
    },
  ];

  const workItemBulkUpdateHandler = jest
    .fn()
    .mockResolvedValue({ data: { workItemBulkUpdate: { updatedWorkItemCount: 1 } } });
  const defaultAvailableWidgetsHandler = jest
    .fn()
    .mockResolvedValue(availableBulkEditWidgetsQueryResponse);

  const createComponent = ({
    provide = {},
    props = {},
    mutationHandler = workItemBulkUpdateHandler,
    availableWidgetsHandler = defaultAvailableWidgetsHandler,
    items = checkedItems,
  } = {}) => {
    wrapper = shallowMountExtended(WorkItemBulkEditSidebar, {
      apolloProvider: createMockApollo([
        [workItemBulkUpdateMutation, mutationHandler],
        [getAvailableBulkEditWidgets, availableWidgetsHandler],
      ]),
      provide: {
        hasIssuableHealthStatusFeature: false,
        hasIterationsFeature: false,
        hasStatusFeature: false,
        ...provide,
      },
      propsData: {
        checkedItems: items,
        fullPath: 'group/project',
        isGroup: false,
        ...props,
      },
    });
  };

  const findForm = () => wrapper.findComponent(GlForm);
  const findStateComponent = () => wrapper.findComponentByTestId('bulk-edit-state');
  const findAssigneeComponent = () => wrapper.findComponent(WorkItemBulkEditAssignee);
  const findAddLabelsComponent = () => wrapper.findAllComponents(WorkItemBulkEditLabels).at(0);
  const findRemoveLabelsComponent = () => wrapper.findAllComponents(WorkItemBulkEditLabels).at(1);
  const findHealthStatusComponent = () => wrapper.findComponentByTestId('bulk-edit-health-status');
  const findSubscriptionComponent = () => wrapper.findComponentByTestId('bulk-edit-subscription');
  const findConfidentialityComponent = () =>
    wrapper.findComponentByTestId('bulk-edit-confidentiality');
  const findMilestoneComponent = () => wrapper.findComponent(WorkItemBulkEditMilestone);
  const findParentComponent = () => wrapper.findComponent(WorkItemBulkEditParent);
  const findBulkMoveComponent = () => wrapper.findComponent(WorkItemBulkMove);

  describe('form', () => {
    it('renders', () => {
      createComponent();

      expect(findForm().attributes('id')).toBe('work-item-list-bulk-edit');
    });

    it('calls mutation to bulk edit with project fullPath', async () => {
      const addLabelIds = ['gid://gitlab/Label/1'];
      const removeLabelIds = ['gid://gitlab/Label/2'];
      createComponent({
        provide: {
          hasIssuableHealthStatusFeature: true,
        },
        props: { fullPath: 'group/project' },
      });
      await waitForPromises();

      findAssigneeComponent().vm.$emit('input', 'gid://gitlab/User/5');
      findAddLabelsComponent().vm.$emit('select', addLabelIds);
      findRemoveLabelsComponent().vm.$emit('select', removeLabelIds);
      findHealthStatusComponent().vm.$emit('input', 'on_track');
      findConfidentialityComponent().vm.$emit('input', 'true');
      findMilestoneComponent().vm.$emit('input', 'gid://gitlab/Milestone/30');
      findSubscriptionComponent().vm.$emit('input', 'unsubscribe');
      findStateComponent().vm.$emit('input', 'reopen');
      findParentComponent().vm.$emit('input', 'gid://gitlab/WorkItem/101');
      findForm().vm.$emit('submit', { preventDefault: () => {} });

      expect(workItemBulkUpdateHandler).toHaveBeenCalledWith({
        input: {
          fullPath: 'group/project',
          ids: ['gid://gitlab/WorkItem/11', 'gid://gitlab/WorkItem/22'],
          labelsWidget: {
            addLabelIds,
            removeLabelIds,
          },
          assigneesWidget: {
            assigneeIds: ['gid://gitlab/User/5'],
          },
          confidential: true,
          healthStatusWidget: {
            healthStatus: 'onTrack',
          },
          milestoneWidget: {
            milestoneId: 'gid://gitlab/Milestone/30',
          },
          subscriptionEvent: 'UNSUBSCRIBE',
          stateEvent: 'REOPEN',
          hierarchyWidget: {
            parentId: 'gid://gitlab/WorkItem/101',
          },
        },
      });
      expect(findAddLabelsComponent().props('selectedLabelsIds')).toEqual([]);
      expect(findRemoveLabelsComponent().props('selectedLabelsIds')).toEqual([]);
    });

    describe('when "No value" is chosen', () => {
      beforeEach(async () => {
        createComponent({
          provide: {
            hasIssuableHealthStatusFeature: true,
          },
          props: { fullPath: 'group/project' },
        });
        await waitForPromises();
        findAssigneeComponent().vm.$emit('input', BULK_EDIT_NO_VALUE);
        findHealthStatusComponent().vm.$emit('input', BULK_EDIT_NO_VALUE);
        findMilestoneComponent().vm.$emit('input', BULK_EDIT_NO_VALUE);
        findParentComponent().vm.$emit('input', BULK_EDIT_NO_VALUE);
        findForm().vm.$emit('submit', { preventDefault: () => {} });
      });

      it('calls mutation with null values to bulk edit', () => {
        expect(workItemBulkUpdateHandler).toHaveBeenCalledWith({
          input: {
            fullPath: 'group/project',
            ids: ['gid://gitlab/WorkItem/11', 'gid://gitlab/WorkItem/22'],
            assigneesWidget: {
              assigneeIds: [null],
            },
            healthStatusWidget: {
              healthStatus: null,
            },
            milestoneWidget: {
              milestoneId: null,
            },
            hierarchyWidget: {
              parentId: null,
            },
          },
        });
      });
    });

    it('calls mutation with namespace fullPath', async () => {
      createComponent({
        props: { fullPath: 'group/subgroup/project' },
      });
      await waitForPromises();

      findForm().vm.$emit('submit', { preventDefault: () => {} });

      expect(workItemBulkUpdateHandler).toHaveBeenCalledWith({
        input: {
          fullPath: 'group/subgroup/project',
          ids: ['gid://gitlab/WorkItem/11', 'gid://gitlab/WorkItem/22'],
        },
      });
    });

    describe('when there is a mutation error', () => {
      beforeEach(async () => {
        createComponent({
          mutationHandler: jest.fn().mockRejectedValue(new Error('oh no')),
        });
        findForm().vm.$emit('submit', { preventDefault: () => {} });
        await waitForPromises();
      });

      it('renders error', () => {
        expect(createAlert).toHaveBeenCalledWith({
          captureError: true,
          error: new Error('1 out of 1 chunk(s) failed to update'),
          message: 'Something went wrong while bulk editing.',
          variant: VARIANT_DANGER,
        });
      });
    });
  });

  describe('widget visibility', () => {
    it('shows the correct widgets', () => {
      createComponent();

      // visible
      expect(findStateComponent().exists()).toBe(true);
      expect(findAssigneeComponent().exists()).toBe(true);
      expect(findAddLabelsComponent().exists()).toBe(true);
      expect(findRemoveLabelsComponent().exists()).toBe(true);
      expect(findSubscriptionComponent().exists()).toBe(true);
      expect(findConfidentialityComponent().exists()).toBe(true);
      expect(findMilestoneComponent().exists()).toBe(true);
      expect(findParentComponent().exists()).toBe(true);
      expect(findBulkMoveComponent().exists()).toBe(true);
    });
  });

  describe('getAvailableBulkEditWidgets query', () => {
    beforeEach(() => {
      createComponent();
    });

    it('is called on mount', () => {
      expect(defaultAvailableWidgetsHandler).toHaveBeenCalled();
    });

    describe('when checkedItems is updated and there is a new work item type', () => {
      beforeEach(async () => {
        await wrapper.setProps({
          checkedItems: [
            ...checkedItems,
            {
              id: 'gid://gitlab/WorkItem/14',
              title: 'Work Item 14',
              workItemType: { id: 'gid://gitlab/WorkItems::Type/9' },
            },
          ],
        });
        await nextTick();
        await waitForPromises();
      });

      it('is called again, for a total of two calls', () => {
        expect(defaultAvailableWidgetsHandler).toHaveBeenCalledTimes(2);
      });
    });
  });

  describe('"State" component', () => {
    it('renders', () => {
      createComponent();

      expect(findStateComponent().exists()).toBe(true);
    });

    describe('when "State" component emits "input" event', () => {
      beforeEach(async () => {
        createComponent();
        findStateComponent().vm.$emit('input', 'reopen');
        await nextTick();
      });

      it('updates state', () => {
        expect(findStateComponent().props('value')).toBe('reopen');
      });
    });
  });

  describe('"Assignee" component', () => {
    describe('when "Assignee" component emits "input" event', () => {
      beforeEach(async () => {
        createComponent();
        findAssigneeComponent().vm.$emit('input', 'gid://gitlab/User/5');
        await nextTick();
      });

      it('updates assignee', () => {
        expect(findAssigneeComponent().props('value')).toBe('gid://gitlab/User/5');
      });
    });

    describe('when "Assignees" widget is available', () => {
      beforeEach(async () => {
        createComponent();
        await nextTick();
        await waitForPromises();
      });

      it('enables "Assignee" component', () => {
        expect(findAssigneeComponent().props('disabled')).toBe(false);
      });
    });

    describe('when "Assignees" widget is unavailable', () => {
      beforeEach(async () => {
        createComponent({
          availableWidgetsHandler: jest
            .fn()
            .mockResolvedValue(availableWidgetsWithout(WIDGET_TYPE_ASSIGNEES)),
        });
        await nextTick();
        await waitForPromises();
      });

      it('disables "Assignee" component', () => {
        expect(findAssigneeComponent().props('disabled')).toBe(true);
      });
    });
  });

  describe('"Add labels" component', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders', () => {
      expect(findAddLabelsComponent().props('formLabel')).toBe('Add labels');
    });

    describe('when "Add labels" component emits "select" event', () => {
      let labelIds;

      beforeEach(async () => {
        labelIds = ['gid://gitlab/Label/1', 'gid://gitlab/Label/2'];
        findAddLabelsComponent().vm.$emit('select', labelIds);
        await nextTick();
      });

      it('updates labels to add', () => {
        expect(findAddLabelsComponent().props('selectedLabelsIds')).toEqual(labelIds);
      });
    });

    describe('when "Labels" widget is available', () => {
      beforeEach(async () => {
        createComponent();
        await nextTick();
        await waitForPromises();
      });

      it('enables "Add labels" component', () => {
        expect(findAddLabelsComponent().props('disabled')).toBe(false);
      });
    });

    describe('when "Labels" widget is unavailable', () => {
      beforeEach(async () => {
        createComponent({
          availableWidgetsHandler: jest
            .fn()
            .mockResolvedValue(availableWidgetsWithout(WIDGET_TYPE_LABELS)),
        });
        await nextTick();
        await waitForPromises();
      });

      it('disables "Add labels" component', () => {
        expect(findAddLabelsComponent().props('disabled')).toBe(true);
      });
    });
  });

  describe('"Remove labels" component', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders', () => {
      expect(findRemoveLabelsComponent().props('formLabel')).toBe('Remove labels');
    });

    describe('when "Remove labels" component emits "select" event', () => {
      let labelIds;

      beforeEach(async () => {
        labelIds = ['gid://gitlab/Label/1', 'gid://gitlab/Label/2'];
        findRemoveLabelsComponent().vm.$emit('select', labelIds);
        await nextTick();
      });

      it('updates labels to remove', () => {
        expect(findRemoveLabelsComponent().props('selectedLabelsIds')).toEqual(labelIds);
      });
    });

    describe('when "Labels" widget is available', () => {
      beforeEach(async () => {
        createComponent();
        await nextTick();
        await waitForPromises();
      });

      it('enables "Remove labels" component', () => {
        expect(findRemoveLabelsComponent().props('disabled')).toBe(false);
      });
    });

    describe('when "Labels" widget is unavailable', () => {
      beforeEach(async () => {
        createComponent({
          availableWidgetsHandler: jest
            .fn()
            .mockResolvedValue(availableWidgetsWithout(WIDGET_TYPE_LABELS)),
        });
        await nextTick();
        await waitForPromises();
      });

      it('disables "Remove labels" component', () => {
        expect(findRemoveLabelsComponent().props('disabled')).toBe(true);
      });
    });
  });

  describe('"Health status" component', () => {
    it.each([true, false])(
      'renders depending on hasIssuableHealthStatusFeature feature',
      (hasIssuableHealthStatusFeature) => {
        createComponent({
          provide: {
            hasIssuableHealthStatusFeature,
          },
        });

        expect(findHealthStatusComponent().exists()).toBe(hasIssuableHealthStatusFeature);
      },
    );

    describe('when "Health status" component emits "input" event', () => {
      beforeEach(async () => {
        createComponent({ provide: { hasIssuableHealthStatusFeature: true } });
        findHealthStatusComponent().vm.$emit('input', 'needs_attention');
        await nextTick();
      });

      it('updates health status', () => {
        expect(findHealthStatusComponent().props('value')).toBe('needs_attention');
      });
    });

    describe('when "Health status" widget is available', () => {
      beforeEach(async () => {
        createComponent({
          provide: {
            hasIssuableHealthStatusFeature: true,
          },
        });
        await nextTick();
        await waitForPromises();
      });

      it('enables "Health status" component', () => {
        expect(findHealthStatusComponent().props('disabled')).toBe(false);
      });
    });

    describe('when "Health status" widget is unavailable', () => {
      beforeEach(async () => {
        createComponent({
          provide: {
            hasIssuableHealthStatusFeature: true,
          },
          availableWidgetsHandler: jest
            .fn()
            .mockResolvedValue(availableWidgetsWithout(WIDGET_TYPE_HEALTH_STATUS)),
        });
        await nextTick();
        await waitForPromises();
      });

      it('disables "Health status" component', () => {
        expect(findHealthStatusComponent().props('disabled')).toBe(true);
      });
    });
  });

  describe('"Subscription" component', () => {
    describe('when "Subscription" component emits "input" event', () => {
      beforeEach(async () => {
        createComponent();
        findSubscriptionComponent().vm.$emit('input', 'unsubscribe');
        await nextTick();
      });

      it('updates subscription', () => {
        expect(findSubscriptionComponent().props('value')).toBe('unsubscribe');
      });
    });
  });

  describe('"Confidentiality" component', () => {
    describe('when "Confidentiality" component emits "input" event', () => {
      beforeEach(async () => {
        createComponent();
        findConfidentialityComponent().vm.$emit('input', 'false');
        await nextTick();
      });

      it('updates confidentiality', () => {
        expect(findConfidentialityComponent().props('value')).toBe('false');
      });
    });
  });

  describe('"Milestone" component', () => {
    describe('when "Milestone" component emits "input" event', () => {
      beforeEach(async () => {
        createComponent();
        findMilestoneComponent().vm.$emit('input', 'gid://gitlab/Milestone/30');
        await nextTick();
      });

      it('updates milestone', () => {
        expect(findMilestoneComponent().props('value')).toBe('gid://gitlab/Milestone/30');
      });
    });

    describe('when "Milestone" widget is available', () => {
      beforeEach(async () => {
        createComponent();
        await nextTick();
        await waitForPromises();
      });

      it('enables "Milestone" component', () => {
        expect(findMilestoneComponent().props('disabled')).toBe(false);
      });
    });

    describe('when "Milestone" widget is unavailable', () => {
      beforeEach(async () => {
        createComponent({
          availableWidgetsHandler: jest
            .fn()
            .mockResolvedValue(availableWidgetsWithout(WIDGET_TYPE_MILESTONE)),
        });
        await nextTick();
        await waitForPromises();
      });

      it('disables "Milestone" component', () => {
        expect(findMilestoneComponent().props('disabled')).toBe(true);
      });
    });
  });

  describe('"Parent" component', () => {
    describe('when "Parent" component emits "input" event', () => {
      beforeEach(async () => {
        createComponent();
        findParentComponent().vm.$emit('input', 'gid://gitlab/WorkItem/30');
        await nextTick();
      });

      it('updates parent', () => {
        expect(findParentComponent().props('value')).toBe('gid://gitlab/WorkItem/30');
      });
    });

    describe('when "Hierarchy" widget is available', () => {
      beforeEach(async () => {
        createComponent();
        await nextTick();
        await waitForPromises();
      });

      it('enables "Parent" component', () => {
        expect(findParentComponent().props('disabled')).toBe(false);
      });
    });

    describe('when "Hierarchy" widget is unavailable', () => {
      beforeEach(async () => {
        createComponent({
          availableWidgetsHandler: jest
            .fn()
            .mockResolvedValue(availableWidgetsWithout(WIDGET_TYPE_HIERARCHY)),
        });
        await nextTick();
        await waitForPromises();
      });

      it('disables "Parent" component', () => {
        expect(findParentComponent().props('disabled')).toBe(true);
      });
    });
  });

  describe('bulk move', () => {
    const mountForBulkMove = (items = checkedItems) => {
      createComponent({
        items,
      });
    };

    describe('when available', () => {
      beforeEach(() => {
        mountForBulkMove();
      });

      it('renders bulk move', () => {
        expect(findBulkMoveComponent().exists()).toBe(true);
      });
    });

    it('passes checked items and fullPath as a prop', () => {
      mountForBulkMove();

      expect(findBulkMoveComponent().props('checkedItems')).toBe(checkedItems);
      expect(findBulkMoveComponent().props('fullPath')).toBe('group/project');
    });

    describe('when there are no checked items', () => {
      beforeEach(() => {
        mountForBulkMove([]);
      });

      it('disables bulk move', () => {
        expect(findBulkMoveComponent().props('disabled')).toBe(true);
      });
    });

    it('disables bulk move once other bulk edit properties are set', async () => {
      mountForBulkMove();

      expect(findBulkMoveComponent().props('disabled')).toBe(false);

      findConfidentialityComponent().vm.$emit('input', 'true');

      await nextTick();

      expect(findBulkMoveComponent().props('disabled')).toBe(true);
    });

    describe('when bulk move emits "move-start"', () => {
      beforeEach(() => {
        mountForBulkMove();
        findBulkMoveComponent().vm.$emit('move-start');
      });

      it('emits "start"', () => {
        expect(wrapper.emitted('start')).toHaveLength(1);
      });
    });

    describe('when bulk move emits "move-success"', () => {
      let events;

      beforeEach(() => {
        mountForBulkMove();
        findBulkMoveComponent().vm.$emit('move-success', { toastMessage: 'hello!' });
        events = wrapper.emitted('success');
      });

      it('emits "success"', () => {
        expect(events).toHaveLength(1);
        expect(events[0][0]).toEqual({ refetchCounts: true, toastMessage: 'hello!' });
      });
    });

    describe('when bulk move emits "move-finish"', () => {
      beforeEach(() => {
        mountForBulkMove();
        findBulkMoveComponent().vm.$emit('move-finish');
      });

      it('emits "finish"', () => {
        expect(wrapper.emitted('finish')).toHaveLength(1);
      });
    });
  });

  describe('chunked bulk edit', () => {
    it('chunks 80 items into 5 groups of 15 and 1 group of 5', async () => {
      const manyItems = Array.from({ length: 80 }, (_, i) => ({
        id: `gid://gitlab/WorkItem/${i + 1}`,
        title: `Work Item ${i + 1}`,
        workItemType: { id: 'gid://gitlab/WorkItems::Type/5' },
      }));

      // Create a handler that works for multiple calls
      const chunkHandler = jest.fn().mockResolvedValue({
        data: { workItemBulkUpdate: { updatedWorkItemCount: 15 } },
      });

      createComponent({
        items: manyItems,
        mutationHandler: chunkHandler,
        props: { fullPath: 'group/project' },
      });
      await waitForPromises();

      findStateComponent().vm.$emit('input', 'reopen');
      findForm().vm.$emit('submit', { preventDefault: () => {} });
      await waitForPromises();

      expect(chunkHandler).toHaveBeenCalledTimes(6);

      [
        [0, 15],
        [15, 30],
        [30, 45],
        [45, 60],
        [60, 75],
        [75, 80],
      ].forEach(([from, to], index) => {
        expect(chunkHandler).toHaveBeenNthCalledWith(index + 1, {
          input: {
            fullPath: 'group/project',
            ids: manyItems.slice(from, to).map((item) => item.id),
            stateEvent: 'REOPEN',
          },
        });
      });
    });

    describe('when some chunks fail during bulk edit', () => {
      let networkError;

      beforeEach(async () => {
        const manyItems = Array.from({ length: 16 }, (_, i) => ({
          id: `gid://gitlab/WorkItem/${i + 1}`,
          title: `Work Item ${i + 1}`,
          workItemType: { id: 'gid://gitlab/WorkItems::Type/5' },
        }));
        networkError = new Error('Network error');
        const failingHandler = jest
          .fn()
          .mockResolvedValueOnce({ data: { workItemBulkUpdate: { updatedWorkItemCount: 15 } } })
          .mockRejectedValueOnce(networkError);
        createComponent({
          items: manyItems,
          mutationHandler: failingHandler,
          props: { fullPath: 'group/project' },
        });
        await waitForPromises();
        findStateComponent().vm.$emit('input', 'reopen');
        findForm().vm.$emit('submit', { preventDefault: () => {} });
        await waitForPromises();
      });

      it('shows error', () => {
        const expectedError = new Error('1 out of 2 chunk(s) failed to update', {
          cause: [networkError],
        });

        expect(createAlert).toHaveBeenCalledWith({
          captureError: true,
          error: expectedError,
          message: 'Something went wrong while bulk editing.',
          variant: VARIANT_DANGER,
        });
        expect(wrapper.emitted('success')).toBeUndefined();
      });
    });

    describe('when a chunk times out', () => {
      beforeEach(async () => {
        // A timed-out field comes back in the `errors` array of an otherwise successful
        // response, so Apollo surfaces it as a GraphQL error rather than a network error.
        const timeoutHandler = jest.fn().mockResolvedValue({
          data: { workItemBulkUpdate: null },
          errors: [{ message: 'Timeout on WorkItemBulkUpdate.updatedWorkItemCount' }],
        });
        createComponent({
          mutationHandler: timeoutHandler,
          props: { fullPath: 'group/project' },
        });
        await waitForPromises();
        findStateComponent().vm.$emit('input', 'reopen');
        findForm().vm.$emit('submit', { preventDefault: () => {} });
        await waitForPromises();
      });

      it('shows a timeout-specific info alert', () => {
        expect(createAlert).toHaveBeenCalledWith({
          captureError: true,
          error: new Error('1 out of 1 chunk(s) failed to update'),
          message: 'Bulk edit took longer than expected. The list has been updated.',
          variant: VARIANT_INFO,
        });
      });

      it('refreshes the list, since the update has been applied', () => {
        expect(wrapper.emitted('success')).toEqual([[{ refetchCounts: true }]]);
      });
    });
  });
});
