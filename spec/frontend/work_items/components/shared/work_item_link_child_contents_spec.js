import { GlLabel, GlLink, GlButton, GlAvatarsInline } from '@gitlab/ui';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

import WorkItemLinkChildMetadata from 'ee_else_ce/work_items/components/shared/work_item_link_child_metadata.vue';

import { createAlert } from '~/alert';
import RichTimestampTooltip from '~/work_items/components/rich_timestamp_tooltip.vue';
import WorkItemStateBadge from '~/work_items/components/work_item_state_badge.vue';
import WorkItemLinkChildContents from '~/work_items/components/shared/work_item_link_child_contents.vue';
import { WIDGET_TYPE_HIERARCHY, WORK_ITEM_TYPE_NAME_OBJECTIVE } from '~/work_items/constants';
import WorkItemRelationshipIcons from '~/work_items/components/shared/work_item_relationship_icons.vue';

import {
  workItemTask,
  workItemEpic,
  workItemObjectiveWithChild,
  confidentialWorkItemTask,
  closedWorkItemTask,
  otherNamespaceChild,
  workItemObjectiveMetadataWidgets,
  workItemObjectiveWithoutChild,
  mockAssignees as mockAssigneesFromMockData,
} from '../../mock_data';

jest.mock('~/alert');

describe('WorkItemLinkChildContents', () => {
  Vue.use(VueApollo);

  let wrapper;
  const { LABELS, ASSIGNEES, MILESTONE } = workItemObjectiveMetadataWidgets;
  const mockAssignees = ASSIGNEES.assignees.nodes;
  const mockLabels = LABELS.labels.nodes;

  const mockRouterPush = jest.fn();
  const defaultGetRoutesMock = jest.fn().mockReturnValue([{ name: 'workItem' }]);

  const findLinkChild = () => wrapper.findByTestId('links-child');
  const findStatusBadgeComponent = () =>
    wrapper.findByTestId('item-status-icon').findComponent(WorkItemStateBadge);
  const findConfidentialIconComponent = () => wrapper.findComponentByTestId('confidential-icon');
  const findTitleEl = () => wrapper.findComponent(GlLink);
  const findStatusTooltipComponent = () => wrapper.findComponent(RichTimestampTooltip);
  const findMetadataComponent = () => wrapper.findComponent(WorkItemLinkChildMetadata);
  const findAllLabels = () => wrapper.findAllComponents(GlLabel);
  const findRegularLabel = () => findAllLabels().at(0);
  const findScopedLabel = () => findAllLabels().at(1);
  const findRemoveButton = () => wrapper.findComponent(GlButton);
  const findRelationshipIconsComponent = () => wrapper.findComponent(WorkItemRelationshipIcons);
  const findAvatarsInline = () => wrapper.findComponent(GlAvatarsInline);
  const findIssuableCardLinkOverlay = () => wrapper.findByTestId('issuable-card-link-overlay');

  const createComponent = ({
    canUpdate = true,
    childItem = workItemTask,
    hiddenMetadataKeys = [],
    workItemFullPath = 'test-project-path',
    isGroup = false,
    getRoutesMock = defaultGetRoutesMock,
    contextualViewEnabled = false,
  } = {}) => {
    wrapper = shallowMountExtended(WorkItemLinkChildContents, {
      propsData: {
        canUpdate,
        isGroup,
        childItem,
        hiddenMetadataKeys,
        workItemFullPath,
        contextualViewEnabled,
      },
      mocks: {
        $router: {
          push: mockRouterPush,
          getRoutes: getRoutesMock,
        },
      },
      stubs: {
        GlAvatarsInline,
      },
      provide: {
        fullPath: workItemFullPath,
      },
    });
  };

  beforeEach(() => {
    createAlert.mockClear();
  });

  describe.each`
    status      | childItem             | workItemState | rawTimestamp                   | tooltipContents
    ${'open'}   | ${workItemTask}       | ${'OPEN'}     | ${workItemTask.createdAt}      | ${'Created'}
    ${'closed'} | ${closedWorkItemTask} | ${'CLOSED'}   | ${closedWorkItemTask.closedAt} | ${'Closed'}
  `(
    'when item status is `$status`',
    ({ childItem, workItemState, rawTimestamp, tooltipContents }) => {
      beforeEach(() => {
        createComponent({ childItem });
      });

      it('renders item status icon and tooltip', () => {
        expect(findStatusBadgeComponent().props('workItemState')).toBe(workItemState);
        expect(findStatusTooltipComponent().props('rawTimestamp')).toBe(rawTimestamp);
        expect(findStatusTooltipComponent().props('timestampTypeText')).toContain(tooltipContents);
      });
    },
  );

  describe('when item is confidential', () => {
    beforeEach(() => {
      createComponent({ childItem: confidentialWorkItemTask });
    });

    it('renders confidential icon', () => {
      expect(findConfidentialIconComponent().props('name')).toBe('eye-slash');
      expect(findConfidentialIconComponent().attributes('title')).toBe('Confidential');
    });
  });

  it('emits click event with correct parameters on clicking child', () => {
    createComponent();
    findLinkChild().trigger('click');

    expect(wrapper.emitted('click')).toHaveLength(1);
    expect(mockRouterPush).not.toHaveBeenCalled();
  });

  it('renders avatars for assignees', () => {
    createComponent();

    const avatars = findAvatarsInline();

    expect(avatars.exists()).toBe(true);
    expect(avatars.props()).toMatchObject({
      avatars: mockAssignees,
      collapsed: true,
      maxVisible: 2,
      avatarSize: 16,
      badgeTooltipProp: 'name',
      badgeSrOnlyText: '',
    });
  });

  it('renders the assignees from `features.assignees`', () => {
    const [firstAssignee] = mockAssigneesFromMockData;
    createComponent({
      childItem: {
        ...workItemTask,
        features: {
          assignees: {
            assignees: { nodes: [firstAssignee] },
          },
        },
      },
    });

    const avatars = findAvatarsInline();
    expect(avatars.props('avatars')).toEqual([firstAssignee]);
  });

  it('renders link with unique id', () => {
    createComponent();

    expect(findTitleEl().attributes().id).toBe(
      `listItem-${workItemTask.namespace.fullPath}/${getIdFromGraphQLId(workItemTask.id)}`,
    );
  });

  describe('item title', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders item title', () => {
      expect(findTitleEl().attributes('href')).toBe('/gitlab-org/gitlab-test/-/work_items/4');
      expect(findTitleEl().text()).toBe(workItemTask.title);
    });

    it.each`
      action            | event          | emittedEvent
      ${'on mouseover'} | ${'mouseover'} | ${'mouseover'}
      ${'on mouseout'}  | ${'mouseout'}  | ${'mouseout'}
    `('$action item title emit `$emittedEvent` event', ({ event, emittedEvent }) => {
      findTitleEl().vm.$emit(event);

      expect(wrapper.emitted(emittedEvent)).toEqual([[]]);
    });

    describe('when the linked item can be navigated to via Vue Router', () => {
      beforeEach(() => {
        createComponent({
          childItem: workItemEpic,
          isGroup: true,
          workItemFullPath: 'gitlab-org/gitlab-test',
        });

        findLinkChild().trigger('click');
      });

      it('pushes a new router state', () => {
        expect(mockRouterPush).toHaveBeenCalled();
      });

      it('does not emit a click event', () => {
        expect(wrapper.emitted('click')).not.toBeDefined();
      });
    });

    describe('when the router is missing the workItem route', () => {
      beforeEach(() => {
        createComponent({
          childItem: workItemEpic,
          isGroup: true,
          workItemFullPath: 'gitlab-org/gitlab-test',
          getRoutesMock: jest.fn().mockReturnValue([]),
        });

        findLinkChild().trigger('click');
      });

      it('does not push router state', () => {
        expect(mockRouterPush).not.toHaveBeenCalled();
      });

      it('emits a click event', () => {
        expect(wrapper.emitted('click')).toBeDefined();
      });
    });
  });

  describe('item metadata', () => {
    describe('when item has metadata present', () => {
      beforeEach(() => {
        createComponent({
          childItem: workItemObjectiveWithoutChild,
          workItemType: WORK_ITEM_TYPE_NAME_OBJECTIVE,
        });
      });

      it('renders item metadata component', () => {
        expect(findMetadataComponent().props()).toMatchObject({
          reference: '#12',
          metadataWidgets: { LABELS, ASSIGNEES, MILESTONE },
          namespacePath: workItemObjectiveWithoutChild.namespace.fullPath,
        });
      });
    });

    describe('when the hierarchy has rolled-up counts', () => {
      const rolledUpCountsByType = [
        { countsByState: { all: 1, closed: 0 }, workItemType: { name: 'Task' } },
      ];

      beforeEach(() => {
        createComponent({
          childItem: {
            ...workItemTask,
            features: { hierarchy: { rolledUpCountsByType } },
          },
        });
      });

      it('passes the rolled-up counts to the metadata component', () => {
        expect(findMetadataComponent().props('metadataWidgets')).toMatchObject({
          [WIDGET_TYPE_HIERARCHY]: { type: WIDGET_TYPE_HIERARCHY, rolledUpCountsByType },
        });
      });
    });

    describe('when not in the same namespace', () => {
      beforeEach(() => {
        createComponent({
          childItem: otherNamespaceChild,
        });
      });

      it('renders full path', () => {
        expect(findMetadataComponent().props('reference')).toBe('test-project-path/other#24');
      });
    });
  });

  describe('item menu', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders remove button', () => {
      expect(findRemoveButton().exists()).toBe(true);
    });

    it('renders relationship icons', () => {
      expect(findRelationshipIconsComponent().exists()).toBe(true);
    });

    it.each`
      source                      | childItem
      ${'the work item'}          | ${{ ...workItemTask, features: {}, blockingCount: 2, blockedByCount: 1 }}
      ${'`features.linkedItems`'} | ${{ ...workItemTask, features: { linkedItems: { blockingCount: 2, blockedByCount: 1 } } }}
    `('passes the blocked counts from $source to relationship icons', ({ childItem }) => {
      createComponent({ childItem });

      expect(findRelationshipIconsComponent().props()).toMatchObject({
        blockingCount: 2,
        blockedByCount: 1,
      });
    });

    describe('when item is closed', () => {
      beforeEach(() => {
        createComponent({ childItem: closedWorkItemTask });
      });

      it('does not render relationship icons', () => {
        expect(findRelationshipIconsComponent().exists()).toBe(false);
      });
    });

    describe('when canUpdate is false', () => {
      beforeEach(() => {
        createComponent({ canUpdate: false });
      });

      it('does not render work-item-links-menu', () => {
        expect(findRemoveButton().exists()).toBe(false);
      });
    });

    describe('when remove button is clicked', () => {
      beforeEach(() => {
        findRemoveButton().vm.$emit('click', { stopPropagation: jest.fn() });
      });

      it('emits `remove-child` event', () => {
        expect(wrapper.emitted('remove-child')).toEqual([[workItemTask]]);
      });
    });
  });

  describe('item labels', () => {
    it('renders normal and scoped label', () => {
      createComponent({ childItem: workItemObjectiveWithChild });

      const mockLabel = mockLabels[0];

      expect(findAllLabels()).toHaveLength(mockLabels.length);
      expect(findRegularLabel().props()).toMatchObject({
        title: mockLabel.title,
        backgroundColor: mockLabel.color,
        description: mockLabel.description,
        scoped: false,
      });
      expect(findScopedLabel().props('scoped')).toBe(true); // Second label is scoped
    });

    describe.each`
      expectedAssertion           | hiddenMetadataKeys
      ${'renders label'}          | ${[]}
      ${'does not render labels'} | ${['labels']}
    `(
      'when labels are hidden: $hiddenMetadataKeys',
      ({ expectedAssertion, hiddenMetadataKeys }) => {
        beforeEach(() => {
          createComponent({ hiddenMetadataKeys, childItem: workItemObjectiveWithChild });
        });

        it(`${expectedAssertion}`, () => {
          const showLabels = !hiddenMetadataKeys.includes('labels');

          expect(findAllLabels().exists()).toBe(showLabels);
        });
      },
    );
  });

  describe('Anchor overlay rendering based on contextual view state', () => {
    describe('when contextual view is enabled', () => {
      beforeEach(() => {
        createComponent({
          contextualViewEnabled: true,
        });
      });

      it('renders anchor overlay on card', () => {
        expect(findIssuableCardLinkOverlay().exists()).toBe(true);
        expect(findIssuableCardLinkOverlay().element.tagName).toBe('A');
        expect(findIssuableCardLinkOverlay().attributes('href')).toBe(workItemTask.webUrl);
      });
    });

    describe('when contextual view is disabled', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render anchor overlay', () => {
        expect(findIssuableCardLinkOverlay().exists()).toBe(false);
      });
    });
  });
});
