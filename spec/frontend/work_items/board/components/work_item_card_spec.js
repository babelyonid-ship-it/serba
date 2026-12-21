import { nextTick } from 'vue';
import {
  GlDisclosureDropdown,
  GlDisclosureDropdownGroup,
  GlDisclosureDropdownItem,
  GlLabel,
} from '@gitlab/ui';
import { resetHTMLFixture, setHTMLFixture } from 'helpers/fixtures';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { visitUrl } from '~/lib/utils/url_utility';
import WorkItemCard from '~/work_items/board/components/work_item_card.vue';
import {
  BOARD_CARD_LINK_CLASS,
  BOARD_CARD_LIST_CLASS,
  BOARD_COLUMN_BODY_CLASS,
} from '~/work_items/board/constants';
import WorkItemTypeIcon from '~/work_items/components/work_item_type_icon.vue';
import IssuableAssignees from '~/issuable/components/issue_assignees.vue';
import IssueMilestone from '~/issuable/components/issue_milestone.vue';
import WorkItemDatesAttribute from '~/work_items/components/shared/work_item_dates_attribute.vue';
import WorkItemRelationshipIcons from '~/work_items/components/shared/work_item_relationship_icons.vue';
import WorkItemParentMetadata from '~/work_items/components/shared/work_item_parent_metadata.vue';
import {
  mockAssignees,
  mockLabels,
  mockStatus,
  mockMilestone,
  buildWorkItemNode,
  buildAssigneesWidget,
  buildLabelsWidget,
  buildAiSessionWidget,
  buildStatusWidget,
  buildMilestoneWidget,
  buildStartAndDueDateWidget,
  buildWeightWidget,
  buildIterationWidget,
  buildHealthStatusWidget,
  buildLinkedItemsWidget,
  buildHierarchyWidget,
  buildBoardFeatures,
  mockParent,
} from '../mock_data';

jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

const buildItem = (overrides = {}) => buildWorkItemNode(1, overrides);

describe('WorkItemCard', () => {
  let wrapper;

  const findLink = () => wrapper.findByTestId('work-item-link');
  const findTypeDescription = () => wrapper.findByTestId('work-item-type-description');
  const findTitle = () => wrapper.findByTestId('work-item-title');
  const findConfidentialIcon = () => wrapper.findComponentByTestId('confidential-icon');
  const findReference = () => wrapper.findByTestId('work-item-reference');
  const findTypeIcon = () => wrapper.findComponent(WorkItemTypeIcon);
  const findLabels = () => wrapper.findAllComponents(GlLabel);
  const findAssigneesComponent = () => wrapper.findComponent(IssuableAssignees);
  const findStatusBadge = () => wrapper.findComponent({ name: 'WorkItemStatusBadge' });
  const findAiSessionStatus = () => wrapper.findComponent({ name: 'WorkItemCardAiSessionStatus' });
  const findMetadataRow = () => wrapper.findByTestId('work-item-metadata');
  const findMilestone = () => wrapper.findComponent(IssueMilestone);
  const findDates = () => wrapper.findComponent(WorkItemDatesAttribute);
  const findWeight = () => wrapper.findByTestId('work-item-weight');
  const findIteration = () => wrapper.findByTestId('work-item-iteration');
  const findHealthStatus = () => wrapper.findComponentByTestId('work-item-health-status');
  const findParent = () => wrapper.findComponent(WorkItemParentMetadata);
  const findRelationshipIcons = () => wrapper.findComponent(WorkItemRelationshipIcons);

  const stubFrom = (name, props = []) => ({ name, props, template: '<div />' });

  const findCard = () => wrapper.findByTestId('work-item-board-card');
  const findActionsMenu = () => wrapper.findComponentByTestId('card-actions-menu');
  const findToggle = () => wrapper.findByTestId('base-dropdown-toggle');
  const findActionGroups = () => wrapper.findAllComponents(GlDisclosureDropdownGroup);
  const findActionItems = () => wrapper.findAllComponents(GlDisclosureDropdownItem);
  const findActionItem = (text) =>
    findActionItems().wrappers.find((item) => item.props('item').text === text);
  const findActionButton = (text) => findActionItem(text).find('button');

  const createComponent = ({
    item = buildItem(),
    hiddenMetadataKeys = [],
    rootPageFullPath = '',
    activeItem = null,
    detailPanelEnabled = true,
    canReorder = false,
    isFirst = false,
    isLast = false,
    moveTargets = [],
    attachTo,
    mountFn = shallowMountExtended,
  } = {}) => {
    wrapper = mountFn(WorkItemCard, {
      attachTo,
      propsData: {
        item,
        hiddenMetadataKeys,
        rootPageFullPath,
        activeItem,
        detailPanelEnabled,
        canReorder,
        isFirst,
        isLast,
        moveTargets,
      },
      stubs: {
        WorkItemStatusBadge: stubFrom('WorkItemStatusBadge', ['item']),
        WorkItemCardAiSessionStatus: stubFrom('WorkItemCardAiSessionStatus', ['session']),
        IssueWeight: stubFrom('IssueWeight'),
        WorkItemIterationAttribute: stubFrom('WorkItemIterationAttribute'),
        GlDisclosureDropdown,
        GlDisclosureDropdownGroup,
        GlDisclosureDropdownItem,
        IssueHealthStatus: {
          name: 'IssueHealthStatus',
          props: {
            healthStatus: { default: '' },
            displayAsText: { type: Boolean, default: false },
            textSize: { default: '' },
          },
          template: '<div />',
        },
      },
    });
  };

  describe('link', () => {
    it('links to the item webPath', () => {
      createComponent({ item: buildItem({ webPath: '/some/path/-/issues/42' }) });

      expect(findLink().attributes('href')).toBe('/some/path/-/issues/42');
    });

    it('wraps only the title, so the metadata is not nested inside it', () => {
      createComponent();

      expect(findLink().element.contains(findTitle().element)).toBe(true);
      expect(findLink().element.contains(findMetadataRow().element)).toBe(false);
    });

    it('sets the id the side panel focuses on close', () => {
      createComponent();

      expect(findLink().attributes('id')).toBe('listItem-group/1');
    });

    describe('when the item is from another namespace', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            namespace: {
              __typename: 'Project',
              id: 'gid://gitlab/Project/2',
              fullPath: 'other/project',
            },
          }),
        });
      });

      it('uses that namespace in the id', () => {
        expect(findLink().attributes('id')).toBe('listItem-other/project/1');
      });
    });
  });

  describe('screen reader description', () => {
    const describedByIds = () => findLink().attributes('aria-describedby').split(' ');

    it('describes the link with the work item type and the reference', () => {
      createComponent({ item: buildItem({ reference: 'group/project#42' }) });

      const [typeId, referenceId] = describedByIds();

      expect(findTypeDescription().attributes('id')).toBe(typeId);
      expect(findTypeDescription().text()).toBe('Issue');
      expect(findReference().attributes('id')).toBe(referenceId);
      expect(findReference().text()).toBe('group/project#42');
    });

    describe('when the item is confidential', () => {
      it('describes the link with the confidential icon as well', () => {
        createComponent({ item: buildItem({ confidential: true }) });

        expect(describedByIds()).toContain(findConfidentialIcon().attributes('id'));
      });
    });

    describe('when the item has no work item type', () => {
      it('describes the link with the reference alone', () => {
        createComponent({ item: buildItem({ workItemType: null }) });

        expect(findTypeDescription().exists()).toBe(false);
        expect(describedByIds()).toEqual([findReference().attributes('id')]);
      });
    });
  });

  describe('aria-current', () => {
    describe('when the card is not the active item', () => {
      beforeEach(() => {
        createComponent();
      });

      it('is not set', () => {
        expect(findLink().attributes('aria-current')).toBeUndefined();
      });
    });

    describe('when the card is the active item', () => {
      it('marks the link as current', () => {
        const item = buildItem();
        createComponent({ item, activeItem: item });

        expect(findLink().attributes('aria-current')).toBe('true');
      });
    });
  });

  describe('when selecting a card', () => {
    it('emits the `set-active-item` event with the selected item', async () => {
      const item = buildItem();
      createComponent({ item });

      await findLink().trigger('click');

      expect(wrapper.emitted('set-active-item')).toEqual([[item]]);
    });

    describe('when already active', () => {
      let item;

      beforeEach(async () => {
        item = buildItem();
        createComponent({ item, activeItem: item });
        await findLink().trigger('click');
      });

      it('emits the `set-active-item` event with null', () => {
        expect(wrapper.emitted('set-active-item')).toEqual([[null]]);
      });
    });

    describe('when the card matches the active item', () => {
      beforeEach(() => {
        const item = buildItem();
        createComponent({ item, activeItem: item });
      });

      it('applies the active background and border', () => {
        expect(findCard().classes()).toEqual(
          expect.arrayContaining([
            '!gl-border-strong',
            '!gl-bg-neutral-100',
            'dark:!gl-bg-neutral-700',
          ]),
        );
      });
    });

    it('navigates to the detail work item page if the side panel is disabled', async () => {
      createComponent({
        detailPanelEnabled: false,
        item: buildItem({ webPath: '/group/project/-/work_items/1' }),
      });

      await findLink().trigger('click');

      expect(wrapper.emitted('set-active-item')).toBeUndefined();
      expect(visitUrl).toHaveBeenCalledWith('/group/project/-/work_items/1');
    });
  });

  describe('keyboard navigation', () => {
    const otherCard = (testId) =>
      `<li><a class="${BOARD_CARD_LINK_CLASS}" href="#" data-testid="${testId}"></a></li>`;

    const findOtherCard = (testId) => document.querySelector(`[data-testid="${testId}"]`);

    const pressKey = (element, key, options = {}) => {
      const event = new KeyboardEvent('keydown', { key, cancelable: true, ...options });
      element.dispatchEvent(event);
      return event;
    };

    beforeEach(() => {
      setHTMLFixture(`
        <ul class="${BOARD_CARD_LIST_CLASS}">${otherCard('previous-column-card')}</ul>
        <div class="${BOARD_COLUMN_BODY_CLASS}" tabindex="-1" data-testid="column-body">
          <ul class="${BOARD_CARD_LIST_CLASS}">
            ${otherCard('first-card')}
            ${otherCard('card-above')}
            ${otherCard('card-below')}
            ${otherCard('last-card')}
          </ul>
        </div>
        <ul class="${BOARD_CARD_LIST_CLASS}">${otherCard('next-column-card')}</ul>
      `);
      // VTU1 replaces the attachTo element and VTU2 appends into it, so mount
      // detached and move the card in to get a valid ul > li on both.
      createComponent({ canReorder: true, attachTo: document.createElement('div') });
      findOtherCard('card-below').parentElement.before(wrapper.element);
      findLink().element.focus();
    });

    afterEach(() => {
      resetHTMLFixture();
    });

    it.each`
      key             | testId
      ${'ArrowDown'}  | ${'card-below'}
      ${'ArrowUp'}    | ${'card-above'}
      ${'ArrowLeft'}  | ${'previous-column-card'}
      ${'ArrowRight'} | ${'next-column-card'}
      ${'Home'}       | ${'first-card'}
      ${'End'}        | ${'last-card'}
    `('moves focus to $testId on $key', ({ key, testId }) => {
      pressKey(findLink().element, key);

      expect(document.activeElement).toBe(findOtherCard(testId));
    });

    it.each(['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Home', 'End'])(
      'prevents the default %s scroll on the card link',
      (key) => {
        expect(pressKey(findLink().element, key).defaultPrevented).toBe(true);
      },
    );

    it('moves focus to the column on Escape', () => {
      pressKey(findLink().element, 'Escape');

      expect(document.activeElement).toBe(findOtherCard('column-body'));
    });

    describe('when the detail panel is open', () => {
      beforeEach(() => {
        wrapper.destroy();
        createComponent({
          canReorder: true,
          activeItem: { id: 'gid://gitlab/WorkItem/99' },
          attachTo: document.createElement('div'),
        });
        findOtherCard('card-below').parentElement.before(wrapper.element);
        findLink().element.focus();
        pressKey(findLink().element, 'Escape');
      });

      it('leaves Escape to the panel and keeps focus on the card', () => {
        expect(document.activeElement).toBe(findLink().element);
      });
    });

    it('does not handle Shift+ArrowDown on the card link', () => {
      const event = pressKey(findLink().element, 'ArrowDown', { shiftKey: true });

      expect(event.defaultPrevented).toBe(false);
      expect(document.activeElement).toBe(findLink().element);
    });

    it.each(['ArrowDown', 'End'])('does not handle %s on the card actions menu', (key) => {
      const event = pressKey(findActionsMenu().element, key);

      expect(event.defaultPrevented).toBe(false);
      expect(document.activeElement).toBe(findLink().element);
    });

    it('does not handle Ctrl+End on the card link', () => {
      const event = pressKey(findLink().element, 'End', { ctrlKey: true });

      expect(event.defaultPrevented).toBe(false);
      expect(document.activeElement).toBe(findLink().element);
    });
  });

  describe('title', () => {
    it('renders the title HTML without nested links', () => {
      createComponent({
        item: buildItem({
          title: 'Fix `code` in #2',
          titleHtml: 'Fix <code>code</code> in <a href="/issues/2">#2</a>',
        }),
      });

      expect(findTitle().element.innerHTML).toBe('Fix <code>code</code> in #2');
    });
  });

  describe('confidential icon', () => {
    describe('when the item is confidential', () => {
      beforeEach(() => {
        createComponent({ item: buildItem({ confidential: true }) });
      });

      it('is shown', () => {
        expect(findConfidentialIcon().props('name')).toBe('eye-slash');
        expect(findConfidentialIcon().props('ariaLabel')).toBe('Confidential');
      });
    });

    describe('when the item is not confidential', () => {
      beforeEach(() => {
        createComponent();
      });

      it('is not shown', () => {
        expect(findConfidentialIcon().exists()).toBe(false);
      });
    });
  });

  describe('reference', () => {
    describe('when the item is in a different namespace', () => {
      beforeEach(() => {
        createComponent({ rootPageFullPath: 'group/other-project' });
      });

      it('renders the full reference', () => {
        expect(findReference().text()).toBe('group/project#1');
      });
    });

    describe('when the item is in the board namespace', () => {
      beforeEach(() => {
        createComponent({ rootPageFullPath: 'group/project' });
      });

      it('renders the short reference', () => {
        expect(findReference().text()).toBe('#1');
      });
    });
  });

  describe('work item type icon', () => {
    describe('when workItemType is set', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders the type icon', () => {
        expect(findTypeIcon().props()).toMatchObject({
          workItemType: 'Issue',
          typeIconName: 'issue-type-issue',
          iconVariant: 'subtle',
          showTooltipOnHover: true,
        });
      });
    });

    it('keeps the type icon out of the tab order, so the title link is the first tab stop', () => {
      createComponent();

      expect(findTypeIcon().attributes('tabindex')).toBe('-1');
    });

    describe('when workItemType is null', () => {
      beforeEach(() => {
        createComponent({ item: buildItem({ workItemType: null }) });
      });

      it('does not render the type icon', () => {
        expect(findTypeIcon().exists()).toBe(false);
      });
    });
  });

  describe('labels', () => {
    it('renders one GlLabel per label in the LABELS widget', () => {
      createComponent({
        item: buildItem({
          features: { __typename: 'WorkItemFeatures', labels: buildLabelsWidget() },
        }),
      });

      expect(findLabels()).toHaveLength(mockLabels.length);
      expect(findLabels().at(0).props()).toMatchObject({
        backgroundColor: mockLabels[0].color,
        title: mockLabels[0].title,
        description: mockLabels[0].description,
        scoped: false,
      });
    });

    describe('when the widget is absent', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders no labels', () => {
        expect(findLabels()).toHaveLength(0);
      });
    });

    describe('when the widget has no label nodes', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: {
              __typename: 'WorkItemFeatures',
              labels: {
                __typename: 'WorkItemWidgetLabels',
                type: 'LABELS',
                labels: null,
              },
            },
          }),
        });
      });

      it('renders no labels', () => {
        expect(findLabels()).toHaveLength(0);
      });
    });

    describe('when the namespace allows scoped labels', () => {
      it('renders a scoped label as scoped', () => {
        const scopedLabel = { ...mockLabels[0], title: 'team::frontend' };
        createComponent({
          item: buildItem({
            features: {
              __typename: 'WorkItemFeatures',
              labels: { ...buildLabelsWidget([scopedLabel]), allowsScopedLabels: true },
            },
          }),
        });

        expect(findLabels().at(0).props('scoped')).toBe(true);
      });
    });
  });

  describe('assignees', () => {
    it('renders IssuableAssignees with the assignees from the widget', () => {
      createComponent({
        item: buildItem({
          features: { __typename: 'WorkItemFeatures', assignees: buildAssigneesWidget() },
        }),
      });

      expect(findAssigneesComponent().props()).toMatchObject({
        assignees: mockAssignees,
        iconSize: 16,
        maxVisible: 3,
      });
    });

    describe('when the widget is absent', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render IssuableAssignees', () => {
        expect(findAssigneesComponent().exists()).toBe(false);
      });
    });

    describe('when the widget has no assignees', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', assignees: buildAssigneesWidget([]) },
          }),
        });
      });

      it('does not render IssuableAssignees', () => {
        expect(findAssigneesComponent().exists()).toBe(false);
      });
    });
  });

  describe('status badge', () => {
    it('renders the WorkItemStatusBadge with the status from the widget', () => {
      createComponent({
        item: buildItem({
          features: { __typename: 'WorkItemFeatures', status: buildStatusWidget() },
        }),
      });

      expect(findStatusBadge().exists()).toBe(true);
      expect(findStatusBadge().props('item')).toEqual(mockStatus);
    });

    describe('when the widget is absent', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render the status badge', () => {
        expect(findStatusBadge().exists()).toBe(false);
      });
    });

    describe('when the widget has no status', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: {
              __typename: 'WorkItemFeatures',
              status: {
                __typename: 'WorkItemWidgetStatus',
                type: 'STATUS',
                status: null,
              },
            },
          }),
        });
      });

      it('does not render the status badge', () => {
        expect(findStatusBadge().exists()).toBe(false);
      });
    });
  });

  describe('AI session status', () => {
    const session = { status: 'RUNNING', humanStatus: 'running' };

    it('renders the session from the widget', () => {
      createComponent({
        item: buildItem({
          features: { __typename: 'WorkItemFeatures', aiSession: buildAiSessionWidget(session) },
        }),
      });

      expect(findAiSessionStatus().props('session')).toEqual({
        id: 'gid://gitlab/Ai::DuoWorkflows::Workflow/1',
        canViewSession: true,
        ...session,
      });
    });

    describe('when the user cannot read it', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: {
              __typename: 'WorkItemFeatures',
              aiSession: buildAiSessionWidget({ ...session, readDuoWorkflow: false }),
            },
          }),
        });
      });

      it('marks the session as not viewable', () => {
        expect(findAiSessionStatus().props('session').canViewSession).toBe(false);
      });
    });

    describe('when "View all sessions" is clicked', () => {
      let item;

      beforeEach(() => {
        item = buildItem({
          features: { __typename: 'WorkItemFeatures', aiSession: buildAiSessionWidget(session) },
        });
        createComponent({ item, activeItem: item });
        findAiSessionStatus().vm.$emit('view-all-sessions');
      });

      it('opens the item', () => {
        expect(wrapper.emitted('set-active-item')).toEqual([[item]]);
      });
    });

    it('navigates to the item page on "View all sessions" if the side panel is disabled', () => {
      createComponent({
        detailPanelEnabled: false,
        item: buildItem({
          webPath: '/group/project/-/work_items/1',
          features: { __typename: 'WorkItemFeatures', aiSession: buildAiSessionWidget(session) },
        }),
      });

      findAiSessionStatus().vm.$emit('view-all-sessions');

      expect(wrapper.emitted('set-active-item')).toBeUndefined();
      expect(visitUrl).toHaveBeenCalledWith('/group/project/-/work_items/1');
    });

    it('does not render without a session', () => {
      createComponent({
        item: buildItem({
          features: { __typename: 'WorkItemFeatures', aiSession: buildAiSessionWidget() },
        }),
      });

      expect(findAiSessionStatus().exists()).toBe(false);
    });

    describe('when "aiSession" is in hiddenMetadataKeys', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', aiSession: buildAiSessionWidget(session) },
          }),
          hiddenMetadataKeys: ['aiSession'],
        });
      });

      it('does not render', () => {
        expect(findAiSessionStatus().exists()).toBe(false);
      });
    });
  });

  describe('footer', () => {
    const findFooter = () => wrapper.findByTestId('work-item-footer');

    describe('when there are no assignees and no status', () => {
      beforeEach(() => {
        createComponent();
      });

      it('is not rendered', () => {
        expect(findFooter().exists()).toBe(false);
      });
    });

    describe('when only assignees are present', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', assignees: buildAssigneesWidget() },
          }),
        });
      });

      it('is rendered', () => {
        expect(findFooter().exists()).toBe(true);
        expect(findAssigneesComponent().exists()).toBe(true);
        expect(findStatusBadge().exists()).toBe(false);
      });
    });

    describe('when only status is present', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', status: buildStatusWidget() },
          }),
        });
      });

      it('is rendered', () => {
        expect(findFooter().exists()).toBe(true);
        expect(findAssigneesComponent().exists()).toBe(false);
        expect(findStatusBadge().exists()).toBe(true);
      });
    });

    it('renders the health status in the footer using the list-view text style', () => {
      createComponent({
        item: buildItem({
          features: { __typename: 'WorkItemFeatures', healthStatus: buildHealthStatusWidget() },
        }),
      });

      expect(findFooter().exists()).toBe(true);
      expect(findHealthStatus().exists()).toBe(true);
      expect(findHealthStatus().props()).toMatchObject({
        displayAsText: true,
        textSize: 'sm',
      });
    });
  });

  describe('metadata row', () => {
    it('is always rendered because it holds the reference', () => {
      createComponent();

      expect(findMetadataRow().exists()).toBe(true);
      expect(findMetadataRow().find('[data-testid="work-item-reference"]').exists()).toBe(true);
    });

    it('renders the milestone from the MILESTONE widget', () => {
      createComponent({
        item: buildItem({
          features: { __typename: 'WorkItemFeatures', milestone: buildMilestoneWidget() },
        }),
      });

      expect(findMilestone().props('milestone')).toEqual(mockMilestone);
      expect(findMilestone().classes()).toContain('!gl-max-w-28');
    });

    describe('dates', () => {
      describe.each`
        case            | startDate       | dueDate
        ${'start only'} | ${'2026-02-01'} | ${null}
        ${'due only'}   | ${null}         | ${'2026-03-01'}
        ${'both dates'} | ${'2026-02-01'} | ${'2026-03-01'}
      `('when $case is set', ({ startDate, dueDate }) => {
        beforeEach(() => {
          createComponent({
            item: buildItem({
              features: {
                __typename: 'WorkItemFeatures',
                startAndDueDate: buildStartAndDueDateWidget({ startDate, dueDate }),
              },
            }),
          });
        });

        it('renders the dates attribute', () => {
          expect(findDates().props()).toMatchObject({ startDate, dueDate });
        });
      });

      describe('when neither date is set', () => {
        beforeEach(() => {
          createComponent({
            item: buildItem({
              features: {
                __typename: 'WorkItemFeatures',
                startAndDueDate: buildStartAndDueDateWidget({ startDate: null, dueDate: null }),
              },
            }),
          });
        });

        it('does not render the dates attribute', () => {
          expect(findDates().exists()).toBe(false);
        });
      });

      it.each`
        case        | closedAt
        ${'open'}   | ${null}
        ${'closed'} | ${'2026-01-02T00:00:00Z'}
      `('passes isClosed as $case', ({ closedAt }) => {
        createComponent({
          item: buildItem({
            closedAt,
            features: {
              __typename: 'WorkItemFeatures',
              startAndDueDate: buildStartAndDueDateWidget(),
            },
          }),
        });

        expect(findDates().props('isClosed')).toBe(Boolean(closedAt));
      });
    });

    it('renders the weight from the WEIGHT widget', () => {
      createComponent({
        item: buildItem({
          features: { __typename: 'WorkItemFeatures', weight: buildWeightWidget(3) },
        }),
      });

      expect(findWeight().exists()).toBe(true);
    });

    it('renders the iteration from the ITERATION widget', () => {
      createComponent({
        item: buildItem({
          features: { __typename: 'WorkItemFeatures', iteration: buildIterationWidget() },
        }),
      });

      expect(findIteration().exists()).toBe(true);
    });

    it('renders the parent from the HIERARCHY widget', () => {
      createComponent({
        item: buildItem({
          features: { __typename: 'WorkItemFeatures', hierarchy: buildHierarchyWidget() },
        }),
      });

      expect(findParent().props('parent')).toEqual(mockParent);
    });

    describe('when the widget has no parent', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', hierarchy: buildHierarchyWidget(null) },
          }),
        });
      });

      it('does not render the parent', () => {
        expect(findParent().exists()).toBe(false);
      });
    });
  });

  describe('relationship icons', () => {
    describe('when the item is blocking other items', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: {
              __typename: 'WorkItemFeatures',
              linkedItems: buildLinkedItemsWidget({ blockingCount: 2 }),
            },
          }),
        });
      });

      it('renders relationship icons', () => {
        expect(findRelationshipIcons().props()).toMatchObject({
          blockingCount: 2,
          blockedByCount: 0,
        });
      });
    });

    describe('when the item is blocked by other items', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: {
              __typename: 'WorkItemFeatures',
              linkedItems: buildLinkedItemsWidget({ blockedByCount: 1 }),
            },
          }),
        });
      });

      it('renders relationship icons', () => {
        expect(findRelationshipIcons().exists()).toBe(true);
      });
    });

    describe('when there are no blocking relationships', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', linkedItems: buildLinkedItemsWidget() },
          }),
        });
      });

      it('does not render relationship icons', () => {
        expect(findRelationshipIcons().exists()).toBe(false);
      });
    });
  });

  describe('with all board features', () => {
    beforeEach(() => {
      createComponent({
        item: buildItem({ features: buildBoardFeatures() }),
      });
    });

    it('renders the labels', () => {
      expect(findLabels()).toHaveLength(mockLabels.length);
    });

    it('renders the assignees', () => {
      expect(findAssigneesComponent().props('assignees')).toEqual(mockAssignees);
    });

    it('renders the status badge', () => {
      expect(findStatusBadge().props('item')).toEqual(mockStatus);
    });

    it('renders the milestone', () => {
      expect(findMilestone().props('milestone')).toEqual(mockMilestone);
    });

    it('renders the dates', () => {
      expect(findDates().props()).toMatchObject({ startDate: '2026-02-01', dueDate: '2026-03-01' });
    });

    it('renders the weight', () => {
      expect(findWeight().exists()).toBe(true);
    });

    it('renders the iteration', () => {
      expect(findIteration().exists()).toBe(true);
    });

    it('renders the health status', () => {
      expect(findHealthStatus().props('healthStatus')).toBe('onTrack');
    });

    it('renders the parent', () => {
      expect(findParent().props('parent')).toEqual(mockParent);
    });

    it('renders the relationship icons', () => {
      expect(findRelationshipIcons().props()).toMatchObject({
        blockingCount: 2,
        blockedByCount: 1,
      });
    });
  });

  describe('hidden metadata keys', () => {
    const findFooter = () => wrapper.findByTestId('work-item-footer');

    describe('when "labels" is in hiddenMetadataKeys', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', labels: buildLabelsWidget() },
          }),
          hiddenMetadataKeys: ['labels'],
        });
      });

      it('hides labels', () => {
        expect(findLabels()).toHaveLength(0);
      });
    });

    describe('when "assignee" is in hiddenMetadataKeys', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', assignees: buildAssigneesWidget() },
          }),
          hiddenMetadataKeys: ['assignee'],
        });
      });

      it('hides assignees', () => {
        expect(findAssigneesComponent().exists()).toBe(false);
      });
    });

    describe('when "status" is in hiddenMetadataKeys', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', status: buildStatusWidget() },
          }),
          hiddenMetadataKeys: ['status'],
        });
      });

      it('hides the status badge', () => {
        expect(findStatusBadge().exists()).toBe(false);
      });
    });

    describe('when "milestone" is in hiddenMetadataKeys', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', milestone: buildMilestoneWidget() },
          }),
          hiddenMetadataKeys: ['milestone'],
        });
      });

      it('hides the milestone', () => {
        expect(findMilestone().exists()).toBe(false);
      });
    });

    describe('when "dates" is in hiddenMetadataKeys', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: {
              __typename: 'WorkItemFeatures',
              startAndDueDate: buildStartAndDueDateWidget(),
            },
          }),
          hiddenMetadataKeys: ['dates'],
        });
      });

      it('hides the dates attribute', () => {
        expect(findDates().exists()).toBe(false);
      });
    });

    describe('when "weight" is in hiddenMetadataKeys', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', weight: buildWeightWidget() },
          }),
          hiddenMetadataKeys: ['weight'],
        });
      });

      it('hides the weight', () => {
        expect(findWeight().exists()).toBe(false);
      });
    });

    describe('when "iteration" is in hiddenMetadataKeys', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', iteration: buildIterationWidget() },
          }),
          hiddenMetadataKeys: ['iteration'],
        });
      });

      it('hides the iteration', () => {
        expect(findIteration().exists()).toBe(false);
      });
    });

    describe('when "health" is in hiddenMetadataKeys', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', healthStatus: buildHealthStatusWidget() },
          }),
          hiddenMetadataKeys: ['health'],
        });
      });

      it('hides the health status', () => {
        expect(findHealthStatus().exists()).toBe(false);
      });
    });

    describe('when "blocked" is in hiddenMetadataKeys', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: {
              __typename: 'WorkItemFeatures',
              linkedItems: buildLinkedItemsWidget({ blockingCount: 2 }),
            },
          }),
          hiddenMetadataKeys: ['blocked'],
        });
      });

      it('hides the relationship icons', () => {
        expect(findRelationshipIcons().exists()).toBe(false);
      });
    });

    describe('when "parent" is in hiddenMetadataKeys', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: { __typename: 'WorkItemFeatures', hierarchy: buildHierarchyWidget() },
          }),
          hiddenMetadataKeys: ['parent'],
        });
      });

      it('hides the parent', () => {
        expect(findParent().exists()).toBe(false);
      });
    });

    describe('when all footer metadata is hidden', () => {
      beforeEach(() => {
        createComponent({
          item: buildItem({
            features: {
              __typename: 'WorkItemFeatures',
              assignees: buildAssigneesWidget(),
              status: buildStatusWidget(),
              healthStatus: buildHealthStatusWidget(),
              linkedItems: buildLinkedItemsWidget({ blockingCount: 1 }),
            },
          }),
          hiddenMetadataKeys: ['assignee', 'status', 'health', 'blocked'],
        });
      });

      it('hides the footer', () => {
        expect(findFooter().exists()).toBe(false);
      });
    });
  });

  describe('actions menu', () => {
    describe('when canReorder is false', () => {
      beforeEach(() => {
        createComponent({ canReorder: false });
      });

      it('is not rendered', () => {
        expect(findActionsMenu().exists()).toBe(false);
      });
    });

    describe('when the card is both first and last in the column', () => {
      beforeEach(() => {
        createComponent({ canReorder: true, isFirst: true, isLast: true });
      });

      it('is not rendered', () => {
        expect(findActionsMenu().exists()).toBe(false);
      });
    });

    it('renders both move actions in order, each with a direction icon', () => {
      createComponent({ canReorder: true });

      expect(
        findActionItems().wrappers.map((item) => [
          item.props('item').text,
          item.props('item').icon,
        ]),
      ).toEqual([
        ['Move to start of list', 'arrow-up'],
        ['Move to end of list', 'arrow-down'],
      ]);
    });

    it('disables "Move to start of list" on the first card', () => {
      createComponent({ canReorder: true, isFirst: true, isLast: false });

      expect(findActionItem('Move to start of list').props('disabled')).toBe(true);
      expect(findActionItem('Move to start of list').props('item').extraAttrs).toBeUndefined();
      expect(findActionItem('Move to end of list').props('disabled')).toBe(false);
    });

    it('disables "Move to end of list" on the last card', () => {
      createComponent({ canReorder: true, isFirst: false, isLast: true });

      expect(findActionItem('Move to end of list').props('disabled')).toBe(true);
      expect(findActionItem('Move to end of list').props('item').extraAttrs).toBeUndefined();
      expect(findActionItem('Move to start of list').props('disabled')).toBe(false);
    });

    describe('when "Move to start of list" is actioned', () => {
      beforeEach(async () => {
        createComponent({ canReorder: true });
        await findActionButton('Move to start of list').trigger('click');
      });

      it('emits move-to-start', () => {
        expect(wrapper.emitted('move-to-start')).toEqual([[]]);
      });
    });

    describe('when "Move to end of list" is actioned', () => {
      beforeEach(async () => {
        createComponent({ canReorder: true });
        await findActionButton('Move to end of list').trigger('click');
      });

      it('emits move-to-end', () => {
        expect(wrapper.emitted('move-to-end')).toEqual([[]]);
      });
    });

    describe('when the disabled "Move to start of list" is clicked', () => {
      beforeEach(async () => {
        createComponent({ canReorder: true, isFirst: true });
        await findActionButton('Move to start of list').trigger('click');
      });

      it('does not emit move-to-start', () => {
        expect(wrapper.emitted('move-to-start')).toBeUndefined();
      });
    });

    describe('when the disabled "Move to end of list" is clicked', () => {
      beforeEach(async () => {
        createComponent({ canReorder: true, isLast: true });
        await findActionButton('Move to end of list').trigger('click');
      });

      it('does not emit move-to-end', () => {
        expect(wrapper.emitted('move-to-end')).toBeUndefined();
      });
    });

    describe('keyboard access on the first card', () => {
      beforeEach(async () => {
        // The dropdown skips items that jsdom reports as zero-sized.
        jest
          .spyOn(Element.prototype, 'getBoundingClientRect')
          .mockReturnValue({ width: 10, height: 10 });
        createComponent({
          canReorder: true,
          isFirst: true,
          attachTo: document.body,
          mountFn: mountExtended,
        });
        await findToggle().trigger('click');
        await nextTick();
        findToggle().element.focus();
      });

      it('moves focus to the disabled "Move to start of list" on ArrowDown', async () => {
        await findToggle().trigger('keydown', { code: 'ArrowDown' });

        expect(document.activeElement).toBe(findActionItem('Move to start of list').element);
      });

      it('keeps the disabled item focusable and announced as unavailable', () => {
        const { element } = findActionItem('Move to start of list');

        expect(element.getAttribute('tabindex')).toBe('0');
        expect(element.getAttribute('aria-disabled')).toBe('true');
        expect(findActionItem('Move to end of list').element.getAttribute('aria-disabled')).toBe(
          null,
        );
      });

      describe('when the disabled item is clicked', () => {
        beforeEach(async () => {
          await findActionButton('Move to start of list').trigger('click');
        });

        it('keeps the menu open', () => {
          expect(findActionsMenu().emitted('hidden')).toBeUndefined();
        });
      });

      describe('when the disabled item row is clicked', () => {
        beforeEach(async () => {
          await findActionItem('Move to start of list').trigger('click');
        });

        it('keeps the menu open', () => {
          expect(findActionsMenu().emitted('hidden')).toBeUndefined();
        });
      });

      describe.each(['Enter', 'Space'])('when %s is pressed on the disabled item', (code) => {
        beforeEach(async () => {
          await findActionItem('Move to start of list').trigger('keydown', { code });
        });

        it('keeps the menu open', () => {
          expect(findActionsMenu().emitted('hidden')).toBeUndefined();
          expect(wrapper.emitted('move-to-start')).toBeUndefined();
        });
      });
    });

    it('closes the menu after an enabled item is actioned', async () => {
      createComponent({ canReorder: true, attachTo: document.body, mountFn: mountExtended });
      await findToggle().trigger('click');
      await nextTick();

      await findActionButton('Move to end of list').trigger('click');

      expect(findActionsMenu().emitted('hidden')).toHaveLength(1);
    });

    describe.each(['Enter', 'Space'])('when %s is pressed on an enabled item', (code) => {
      beforeEach(async () => {
        createComponent({ canReorder: true, attachTo: document.body, mountFn: mountExtended });
        await findToggle().trigger('click');
        await nextTick();
        await findActionItem('Move to end of list').trigger('keydown', { code });
      });

      it('closes the menu and emits', () => {
        expect(wrapper.emitted('move-to-end')).toEqual([[]]);
        expect(findActionsMenu().emitted('hidden')).toHaveLength(1);
      });
    });

    describe('when opened', () => {
      beforeEach(async () => {
        createComponent({ canReorder: true });
        findActionsMenu().vm.$emit('shown');
        await nextTick();
      });

      it('stacks above the content of the next card', () => {
        expect(findActionsMenu().classes()).toContain('gl-z-2');
      });

      describe('when closed', () => {
        beforeEach(async () => {
          findActionsMenu().vm.$emit('hidden');
          await nextTick();
        });

        it('drops back to the card content level', () => {
          expect(findActionsMenu().classes()).toContain('gl-z-1');
        });
      });
    });

    describe('when there are other lists to move to', () => {
      const moveTargets = [
        { id: 'in-progress', name: 'In progress' },
        { id: 'done', name: 'Done' },
      ];

      describe('when canReorder is false', () => {
        beforeEach(() => {
          createComponent({ canReorder: false, moveTargets });
        });

        it('renders the "Move to list" group', () => {
          expect(findActionGroups()).toHaveLength(1);
          expect(findActionGroups().at(0).text()).toContain('Move to list');
          expect(findActionItems().wrappers.map((item) => item.props('item').text)).toEqual([
            'In progress',
            'Done',
          ]);
        });
      });

      it('shows the "Move to list" group after the reorder actions', () => {
        createComponent({ canReorder: true, moveTargets });

        expect(findActionGroups().wrappers.map((group) => group.props('group').name)).toEqual([
          undefined,
          'Move to list',
        ]);
      });

      describe('when a list is actioned', () => {
        beforeEach(async () => {
          createComponent({ moveTargets });
          await findActionButton('Done').trigger('click');
        });

        it('emits move-to-list with the list', () => {
          expect(wrapper.emitted('move-to-list')).toEqual([[moveTargets[1]]]);
        });
      });

      it('closes the menu after a list is actioned', async () => {
        createComponent({ moveTargets, attachTo: document.body, mountFn: mountExtended });
        await findToggle().trigger('click');
        await nextTick();

        await findActionButton('Done').trigger('click');

        expect(findActionsMenu().emitted('hidden')).toHaveLength(1);
      });
    });
  });
});
