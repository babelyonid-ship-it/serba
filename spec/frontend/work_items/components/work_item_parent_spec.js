import { GlIcon, GlLink } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import WorkItemPopover from '~/issuable/popover/components/work_item_popover.vue';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { STATE_CLOSED } from '~/work_items/constants';
import WorkItemParent from '~/work_items/components/work_item_parent.vue';
import WorkItemSidebarDropdownWidget from '~/work_items/components/shared/work_item_sidebar_dropdown_widget.vue';
import { updateParent } from '~/work_items/graphql/cache_utils';
import updateWorkItemMutation from '~/work_items/graphql/update_parent.mutation.graphql';
import groupWorkItemsQuery from '~/work_items/graphql/group_work_items.query.graphql';
import projectWorkItemsQuery from '~/work_items/graphql/project_work_items.query.graphql';
import workItemsByReferencesQuery from '~/work_items/graphql/work_items_by_references.query.graphql';
import workItemAllowedParentTypesQuery from '~/work_items/graphql/work_item_allowed_parent_types.query.graphql';
import workItemParentStateQuery from '~/work_items/graphql/work_item_parent_state.query.graphql';
import {
  availableObjectivesResponse,
  mockParentWidgetResponse,
  mockAncestorWidgetResponse,
  mockEmptyAncestorWidgetResponse,
  searchedObjectiveResponse,
  updateWorkItemMutationErrorResponse,
  mockWorkItemReferenceQueryResponse,
  allowedParentTypesResponse,
  groupEpicsWithMilestonesQueryResponseWithFeatures,
  mockFeaturesMilestone,
  availableObjectivesResponseWithoutParent,
} from '../mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');
jest.mock('~/work_items/graphql/cache_utils', () => ({
  updateParent: jest.fn(),
}));

describe('WorkItemParent component', () => {
  Vue.use(VueApollo);

  let wrapper;

  const workItemId = 'gid://gitlab/WorkItem/1';
  const mockFullPath = 'full-path';

  const firstParentOption =
    groupEpicsWithMilestonesQueryResponseWithFeatures.data.namespace.workItems.nodes[0];

  const groupWorkItemsSuccessHandler = jest
    .fn()
    .mockResolvedValue(groupEpicsWithMilestonesQueryResponseWithFeatures);
  const availableWorkItemsSuccessHandler = jest.fn().mockResolvedValue(availableObjectivesResponse);
  const failedQueryHandler = jest.fn().mockRejectedValue(new Error());
  const allowedParentTypesHandler = jest.fn().mockResolvedValue({
    data: {
      workItem: {
        id: 'gid://gitlab/WorkItem/634',
        workItemType: {
          id: 'gid://gitlab/WorkItems::Type/6',
          name: 'Objective',
          widgetDefinitions: [],
        },
      },
    },
  });
  const workItemReferencesSuccessHandler = jest
    .fn()
    .mockResolvedValue(mockWorkItemReferenceQueryResponse);

  const findSidebarDropdownWidget = () => wrapper.findComponent(WorkItemSidebarDropdownWidget);
  const findAncestorUnavailable = () => wrapper.findByTestId('ancestor-not-available');
  const findLink = () => wrapper.findComponent(GlLink);
  const findInaccessibleParentPopover = () =>
    wrapper.findComponentByTestId('inaccessible-parent-popover');
  const findWorkItemPopover = () => wrapper.findComponent(WorkItemPopover);
  const findClosedLabel = () => wrapper.findByTestId('work-item-parent-closed');

  const successUpdateWorkItemMutationHandler = jest
    .fn()
    .mockResolvedValue(mockAncestorWidgetResponse);

  const showDropdown = () => {
    findSidebarDropdownWidget().vm.$emit('dropdown-shown');
  };

  const mockWorkItemConfigGetter = jest.fn().mockImplementation((workItemType) => {
    // Default mock implementation that returns a valid config structure

    return {
      workItemType,
      isGroupWorkItemType: null,
      widgetDefinitions: [
        {
          autoExpandTreeOnMove: null,
          propagatesMilestone: null,
          type: 'HIERARCHY',
          __typename: 'WorkItemWidgetDefinitionHierarchy',
        },
      ],
    };
  });

  const createComponent = ({
    workItemType = 'Objective',
    canUpdate = true,
    parent = null,
    allowedParentTypesForNewWorkItem = [],
    searchQueryHandler = availableWorkItemsSuccessHandler,
    groupSearchQueryHandler = groupWorkItemsSuccessHandler,
    mutationHandler = successUpdateWorkItemMutationHandler,
    allowedParentTypesQueryHandler = allowedParentTypesHandler,
    parentStateQueryHandler = jest.fn().mockResolvedValue({
      data: {
        workItem: {
          id: parent?.id || 'gid://gitlab/WorkItem/999',
          state: 'OPEN',
          __typename: 'WorkItem',
        },
      },
    }),
    referencesQueryHandler = workItemReferencesSuccessHandler,
    hasParent = true,
    stubs = {},
  } = {}) => {
    wrapper = shallowMountExtended(WorkItemParent, {
      apolloProvider: createMockApollo([
        [projectWorkItemsQuery, searchQueryHandler],
        [groupWorkItemsQuery, groupSearchQueryHandler],
        [updateWorkItemMutation, mutationHandler],
        [workItemsByReferencesQuery, referencesQueryHandler],
        [workItemAllowedParentTypesQuery, allowedParentTypesQueryHandler],
        [workItemParentStateQuery, parentStateQueryHandler],
      ]),
      propsData: {
        canUpdate,
        fullPath: mockFullPath,
        parent,
        workItemId,
        workItemType,
        hasParent,
        allowedParentTypesForNewWorkItem,
      },
      provide: {
        getWorkItemTypeConfiguration: mockWorkItemConfigGetter,
        workItemTypesConfiguration: [
          { id: 'gid://gitlab/WorkItems::Type/1', name: 'Issue', isGroupWorkItemType: false },
          { id: 'gid://gitlab/WorkItems::Type/2', name: 'Incident', isGroupWorkItemType: false },
          { id: 'gid://gitlab/WorkItems::Type/3', name: 'Test Case', isGroupWorkItemType: false },
          { id: 'gid://gitlab/WorkItems::Type/4', name: 'Requirement', isGroupWorkItemType: false },
          { id: 'gid://gitlab/WorkItems::Type/5', name: 'Task', isGroupWorkItemType: false },
          { id: 'gid://gitlab/WorkItems::Type/6', name: 'Objective', isGroupWorkItemType: false },
          { id: 'gid://gitlab/WorkItems::Type/7', name: 'Key Result', isGroupWorkItemType: false },
          { id: 'gid://gitlab/WorkItems::Type/8', name: 'Epic', isGroupWorkItemType: true },
          { id: 'gid://gitlab/WorkItems::Type/9', name: 'Ticket', isGroupWorkItemType: false },
        ],
      },
      stubs: {
        WorkItemPopover,
        ...stubs,
      },
    });
  };

  const selectWorkItem = (workItem) => {
    findSidebarDropdownWidget().vm.$emit('update-value', workItem);
  };

  describe('when loaded', () => {
    it('fetches allowed parent types for the current work item', () => {
      createComponent();

      expect(allowedParentTypesHandler).toHaveBeenCalled();
    });
  });

  describe('label', () => {
    it('shows widget label', () => {
      createComponent();

      expect(findSidebarDropdownWidget().props('dropdownLabel')).toBe('Parent');
    });
  });

  describe('edit button', () => {
    it('is not shown if user cannot edit', () => {
      createComponent({ canUpdate: false });

      expect(findSidebarDropdownWidget().props('canUpdate')).toBe(false);
    });

    it('is shown if user can edit', () => {
      createComponent({ canUpdate: true });

      expect(findSidebarDropdownWidget().props('canUpdate')).toBe(true);
    });

    it('fetches the  work items on edit click', async () => {
      createComponent({
        allowedParentTypesForNewWorkItem: [
          { __typename: 'WorkItemType', id: 'gid://gitlab/WorkItems::Type/1', name: 'Issue' },
          { __typename: 'WorkItemType', id: 'gid://gitlab/WorkItems::Type/2', name: 'Incident' },
          { __typename: 'WorkItemType', id: 'gid://gitlab/WorkItems::Type/9', name: 'Ticket' },
        ],
      });

      showDropdown();
      await nextTick();

      expect(availableWorkItemsSuccessHandler).toHaveBeenCalledWith({
        fullPath: 'full-path',
        iid: null,
        in: undefined,
        includeAncestors: true,
        isNumber: false,
        searchByIid: false,
        searchByText: true,
        searchTerm: '',
        workItemTypeIds: [
          'gid://gitlab/WorkItems::Type/1',
          'gid://gitlab/WorkItems::Type/2',
          'gid://gitlab/WorkItems::Type/9',
        ],
      });
    });
  });

  describe('loading icon', () => {
    it('shows loading icon while update is in progress', async () => {
      createComponent();

      showDropdown();
      selectWorkItem('gid://gitlab/WorkItem/716');
      await nextTick();

      expect(findSidebarDropdownWidget().props('updateInProgress')).toBe(true);

      await waitForPromises();

      expect(findSidebarDropdownWidget().props('updateInProgress')).toBe(false);
    });

    it('shows loading icon on unassign', async () => {
      createComponent({ parent: mockEmptyAncestorWidgetResponse });

      showDropdown();
      findSidebarDropdownWidget().vm.$emit('update-value', null);
      await nextTick();

      expect(findSidebarDropdownWidget().props('updateInProgress')).toBe(true);

      await waitForPromises();

      expect(findSidebarDropdownWidget().props('updateInProgress')).toBe(false);
    });
  });

  describe('value', () => {
    describe('when no parent is set', () => {
      beforeEach(() => {
        createComponent({ hasParent: false });
      });

      it('shows None', () => {
        expect(findSidebarDropdownWidget().props('toggleDropdownText')).toBe('None');
      });
    });

    describe('when parent is set', () => {
      beforeEach(() => {
        createComponent({ parent: mockParentWidgetResponse });
      });

      it('shows parent', () => {
        expect(findSidebarDropdownWidget().props('toggleDropdownText')).toBe(
          mockParentWidgetResponse.title,
        );
        expect(findLink().attributes('href')).toBe(mockParentWidgetResponse.webPath);
      });
    });

    it('renders IssuePopover for parent link', () => {
      createComponent({ parent: mockParentWidgetResponse });

      expect(findWorkItemPopover().exists()).toBe(true);
      expect(findWorkItemPopover().props('target')).toBe(findLink().attributes('id'));
    });

    it('does not show ancestor not available message', () => {
      createComponent({ parent: mockParentWidgetResponse });

      expect(findAncestorUnavailable().exists()).toBe(false);
    });

    it('does not render inaccessible parent popover', () => {
      createComponent({ parent: mockParentWidgetResponse });

      expect(findInaccessibleParentPopover().exists()).toBe(false);
    });
  });

  describe('Parent dropdown', () => {
    it('renders the sidebar dropdown widget with required props by default', () => {
      createComponent();

      expect(findSidebarDropdownWidget().props()).toMatchObject({
        listItems: [],
        headerText: 'Select parent',
        loading: false,
        searchable: true,
        resetButtonLabel: 'Clear',
      });
    });

    it('shows loading while searching', async () => {
      createComponent();

      showDropdown();
      await nextTick();

      expect(findSidebarDropdownWidget().props('loading')).toBe(true);
    });
  });

  describe('work items query', () => {
    const mockText = 'Objective 101';
    const mockURL = 'http://localhost/gitlab-org/test-project-path/-/work_items/111';
    const mockReference = 'gitlab-org/test-project-path#111';

    it('loads work items in the listbox', async () => {
      createComponent();

      showDropdown();
      await waitForPromises();

      expect(findSidebarDropdownWidget().props('loading')).toBe(false);
      expect(findSidebarDropdownWidget().props('listItems')).toStrictEqual([
        {
          text: 'Objective 101',
          textHtml: 'Objective 101',
          value: 'gid://gitlab/WorkItem/716',
          state: 'OPEN',
        },
        {
          text: 'Objective 103',
          textHtml: 'Objective 103',
          value: 'gid://gitlab/WorkItem/712',
          state: 'OPEN',
        },
        {
          text: 'Objective 102',
          textHtml: 'Objective 102',
          value: 'gid://gitlab/WorkItem/711',
          state: 'OPEN',
        },
      ]);
      expect(availableWorkItemsSuccessHandler).toHaveBeenCalled();
    });

    describe('when the query fails', () => {
      beforeEach(async () => {
        createComponent({ searchQueryHandler: failedQueryHandler });
        showDropdown();
        await waitForPromises();
      });

      it('emits error', () => {
        expect(wrapper.emitted('error')).toEqual([
          ['Something went wrong while fetching items. Please try again.'],
        ]);
      });
    });

    describe('when the workItemAllowedParentTypesQuery query fails', () => {
      beforeEach(() => {
        createComponent({ allowedParentTypesHandler: failedQueryHandler });
      });

      it('skips the work item query', () => {
        expect(availableWorkItemsSuccessHandler).not.toHaveBeenCalled();
      });
    });

    it('searches items as input data is entered', async () => {
      const searchedItemQueryHandler = jest.fn().mockResolvedValue(searchedObjectiveResponse);
      createComponent({ searchQueryHandler: searchedItemQueryHandler });

      showDropdown();
      await waitForPromises();

      expect(searchedItemQueryHandler).toHaveBeenCalledWith({
        fullPath: 'full-path',
        searchTerm: '',
        in: undefined,
        iid: null,
        isNumber: false,
        searchByIid: false,
        searchByText: true,
        includeAncestors: true,
        workItemTypeIds: [],
      });

      findSidebarDropdownWidget().vm.$emit('search-started', mockText);
      await waitForPromises();

      expect(searchedItemQueryHandler).toHaveBeenLastCalledWith({
        fullPath: 'full-path',
        searchTerm: mockText,
        in: 'TITLE',
        iid: null,
        isNumber: false,
        searchByIid: false,
        searchByText: true,
        includeAncestors: true,
        workItemTypeIds: [],
      });
      expect(workItemReferencesSuccessHandler).not.toHaveBeenCalled();
      expect(findSidebarDropdownWidget().props('listItems')).toStrictEqual([
        {
          text: mockText,
          textHtml: 'Objective 101',
          value: 'gid://gitlab/WorkItem/716',
          state: 'OPEN',
        },
      ]);
    });

    it.each`
      inputType      | input            | refs
      ${'url'}       | ${mockURL}       | ${[mockURL]}
      ${'reference'} | ${mockReference} | ${[mockReference]}
    `('lists work item after a valid $inputType is pasted', async ({ input, refs }) => {
      createComponent();

      showDropdown();
      await waitForPromises();

      expect(availableWorkItemsSuccessHandler).toHaveBeenCalledWith({
        fullPath: mockFullPath,
        searchTerm: '',
        in: undefined,
        iid: null,
        isNumber: false,
        searchByIid: false,
        searchByText: true,
        includeAncestors: true,
        workItemTypeIds: [],
      });

      findSidebarDropdownWidget().vm.$emit('search-started', input);
      await waitForPromises();

      expect(workItemReferencesSuccessHandler).toHaveBeenCalledWith({
        contextNamespacePath: mockFullPath,
        refs,
      });
      expect(findSidebarDropdownWidget().props('listItems')).toStrictEqual([
        {
          text: 'Objective _linked_ items 104',
          textHtml: 'Objective <em>linked</em> items 104',
          value: 'gid://gitlab/WorkItem/705',
          state: 'OPEN',
        },
      ]);
    });

    describe('when the parent is not in search results', () => {
      beforeEach(async () => {
        const customSearchHandler = jest
          .fn()
          .mockResolvedValue(availableObjectivesResponseWithoutParent);
        createComponent({
          parent: mockParentWidgetResponse,
          searchQueryHandler: customSearchHandler,
        });
        showDropdown();
        await waitForPromises();
      });

      it('includes parent in dropdown list', () => {
        expect(findSidebarDropdownWidget().props('listItems')).toEqual([
          {
            text: 'Objective 101',
            textHtml: 'Objective 101',
            value: 'gid://gitlab/WorkItem/716',
            state: 'OPEN',
          },
          {
            text: 'Objective 103',
            textHtml: 'Objective 103',
            value: 'gid://gitlab/WorkItem/712',
            state: 'OPEN',
          },
          {
            text: 'Objective 102',
            textHtml: 'Objective 102',
            value: 'gid://gitlab/WorkItem/711',
            state: 'OPEN',
          },
        ]);
      });
    });

    describe('when the parent is already in search results', () => {
      beforeEach(async () => {
        const customSearchHandler = jest.fn().mockResolvedValue(availableObjectivesResponse);
        createComponent({
          parent: mockParentWidgetResponse,
          searchQueryHandler: customSearchHandler,
        });
        showDropdown();
        await waitForPromises();
      });

      it('does not duplicate parent', () => {
        expect(findSidebarDropdownWidget().props('listItems')).toEqual([
          {
            text: 'Objective 101',
            textHtml: 'Objective 101',
            value: 'gid://gitlab/WorkItem/716',
            state: 'OPEN',
          },
          {
            text: 'Objective 103',
            textHtml: 'Objective 103',
            value: 'gid://gitlab/WorkItem/712',
            state: 'OPEN',
          },
          {
            text: 'Objective 102',
            textHtml: 'Objective 102',
            value: 'gid://gitlab/WorkItem/711',
            state: 'OPEN',
          },
        ]);
      });
    });

    describe('when the parent does not match the search term', () => {
      beforeEach(async () => {
        const customSearchHandler = jest
          .fn()
          .mockResolvedValue(availableObjectivesResponseWithoutParent);
        createComponent({
          parent: mockParentWidgetResponse,
          searchQueryHandler: customSearchHandler,
        });
        showDropdown();
        await waitForPromises();
        findSidebarDropdownWidget().vm.$emit('search-started', 'Objective 102');
        await waitForPromises();
      });

      it('does not include parent', () => {
        expect(findSidebarDropdownWidget().props('listItems')).not.toContainEqual(
          expect.objectContaining({
            value: 'gid://gitlab/WorkItem/716',
          }),
        );
      });
    });
  });

  describe('listbox', () => {
    describe('when item is selected', () => {
      beforeEach(async () => {
        createComponent();
        showDropdown();
        selectWorkItem('gid://gitlab/WorkItem/716');
        await waitForPromises();
      });

      it('calls mutation', () => {
        expect(successUpdateWorkItemMutationHandler).toHaveBeenCalledWith({
          input: {
            id: 'gid://gitlab/WorkItem/1',
            hierarchyWidget: {
              parentId: 'gid://gitlab/WorkItem/716',
            },
          },
        });
        expect(updateParent).toHaveBeenCalledWith({
          cache: expect.anything(Object),
          fullPath: mockFullPath,
          iid: undefined,
          workItem: { id: 'gid://gitlab/WorkItem/1' },
        });
      });
    });

    describe('when item is unassigned', () => {
      let unAssignParentWorkItemMutationHandler;

      beforeEach(async () => {
        unAssignParentWorkItemMutationHandler = jest
          .fn()
          .mockResolvedValue(mockEmptyAncestorWidgetResponse);
        createComponent({
          parent: {
            iid: '1',
          },
          mutationHandler: unAssignParentWorkItemMutationHandler,
        });
        showDropdown();
        findSidebarDropdownWidget().vm.$emit('update-value', null);
        await waitForPromises();
      });

      it('calls mutation', () => {
        expect(unAssignParentWorkItemMutationHandler).toHaveBeenCalledWith({
          input: {
            id: 'gid://gitlab/WorkItem/1',
            hierarchyWidget: {
              parentId: null,
            },
          },
        });
        expect(updateParent).toHaveBeenCalledWith({
          cache: expect.anything(Object),
          fullPath: mockFullPath,
          iid: '1',
          workItem: { id: 'gid://gitlab/WorkItem/1' },
        });
      });
    });

    describe('when mutation fails', () => {
      beforeEach(async () => {
        createComponent({
          mutationHandler: jest.fn().mockResolvedValue(updateWorkItemMutationErrorResponse),
        });
        showDropdown();
        selectWorkItem('gid://gitlab/WorkItem/716');
        await waitForPromises();
      });

      it('emits error', () => {
        expect(wrapper.emitted('error')).toEqual([['Error!']]);
        expect(findSidebarDropdownWidget().props('itemValue')).toBeNull();
      });
    });

    describe('when network request fails', () => {
      let error;

      beforeEach(async () => {
        error = new Error('error');
        createComponent({ mutationHandler: jest.fn().mockRejectedValue(error) });
        showDropdown();
        selectWorkItem('gid://gitlab/WorkItem/716');
        await waitForPromises();
      });

      it('emits error and captures exception in sentry', () => {
        expect(wrapper.emitted('error')).toEqual([
          ['Something went wrong while updating the Objective. Please try again.'],
        ]);
        expect(Sentry.captureException).toHaveBeenCalledWith(error);
      });
    });
  });

  describe('with inaccessible parent', () => {
    beforeEach(() => {
      createComponent({ hasParent: true });
    });

    it('shows ancestor not available message', () => {
      expect(findAncestorUnavailable().text()).toBe('Ancestor not available');
    });

    it('displays appropriate message in popover on hover and focus', () => {
      expect(findInaccessibleParentPopover().props('triggers')).toBe('hover focus');
      expect(findInaccessibleParentPopover().text()).toEqual(
        `You don't have the necessary permission to view the ancestor.`,
      );
    });
  });

  describe('on group level', () => {
    beforeEach(() => {
      mockWorkItemConfigGetter.mockImplementation(() => ({
        widgetDefinitions: [{ type: 'HIERARCHY', propagatesMilestone: true }],
      }));
      createComponent({
        hasParent: false,
        workItemType: 'Epic',
        allowedParentTypesQueryHandler: jest.fn().mockResolvedValue(allowedParentTypesResponse),
      });
    });

    describe('when the dropdown is opened', () => {
      beforeEach(async () => {
        showDropdown();
        await waitForPromises();
      });

      it('calls group mutation', () => {
        expect(groupWorkItemsSuccessHandler).toHaveBeenCalled();
      });
    });

    it('emits `parent-milestone` if a selected parent has an assigned milestone', async () => {
      showDropdown();
      await waitForPromises();

      selectWorkItem(firstParentOption.id);
      await nextTick();

      expect(wrapper.emitted('parent-milestone')).toBeDefined();
    });

    describe('when the dropdown is shown and closed items exist', () => {
      beforeEach(async () => {
        const closedGroupEpic = {
          ...firstParentOption,
          id: 'gid://gitlab/WorkItem/902',
          title: 'Closed group epic',
          titleHtml: 'Closed group epic',
          state: STATE_CLOSED,
        };
        const groupSearchHandler = jest.fn().mockResolvedValue({
          data: {
            namespace: {
              id: groupEpicsWithMilestonesQueryResponseWithFeatures.data.namespace.id,
              workItems: {
                nodes: [firstParentOption, closedGroupEpic],
              },
            },
          },
        });

        createComponent({
          hasParent: false,
          workItemType: 'Epic',
          groupSearchQueryHandler: groupSearchHandler,
          allowedParentTypesQueryHandler: jest.fn().mockResolvedValue(allowedParentTypesResponse),
          stubs: {
            WorkItemSidebarDropdownWidget: stubComponent(WorkItemSidebarDropdownWidget, {
              template: `
                <div>
                  <template v-for="entry in listItems">
                    <div v-if="entry.options" :key="entry.text" data-testid="dropdown-section">
                      <span data-testid="dropdown-section-header">{{ entry.text }}</span>
                      <div v-for="item in entry.options" :key="item.value" data-testid="dropdown-list-item">
                        <slot name="list-item" :item="item"></slot>
                      </div>
                    </div>
                    <div v-else :key="entry.value" data-testid="dropdown-list-item">
                      <slot name="list-item" :item="entry"></slot>
                    </div>
                  </template>
                </div>
              `,
            }),
          },
        });

        showDropdown();
        await waitForPromises();
      });

      it('groups results into Closed then Open sections', () => {
        expect(findSidebarDropdownWidget().props('listItems')).toEqual([
          {
            text: 'Closed',
            options: [
              expect.objectContaining({
                value: 'gid://gitlab/WorkItem/902',
                state: 'CLOSED',
              }),
            ],
          },
          {
            text: 'Open',
            options: [
              expect.objectContaining({
                value: 'gid://gitlab/WorkItem/58',
                state: 'OPEN',
              }),
            ],
          },
        ]);

        const headers = wrapper
          .findAllByTestId('dropdown-section-header')
          .wrappers.map((header) => header.text());
        expect(headers).toEqual(['Closed', 'Open']);
        expect(wrapper.findAllByTestId('dropdown-list-item')).toHaveLength(2);
      });
    });

    describe('when the group search is successful', () => {
      it('emits `parent-milestone` with data from features.milestone', async () => {
        const featuresHandler = jest
          .fn()
          .mockResolvedValue(groupEpicsWithMilestonesQueryResponseWithFeatures);

        createComponent({
          hasParent: false,
          workItemType: 'Epic',
          groupSearchQueryHandler: featuresHandler,
          allowedParentTypesQueryHandler: jest.fn().mockResolvedValue(allowedParentTypesResponse),
        });

        showDropdown();
        await waitForPromises();

        selectWorkItem(
          groupEpicsWithMilestonesQueryResponseWithFeatures.data.namespace.workItems.nodes[0].id,
        );
        await waitForPromises();
        await nextTick();

        expect(wrapper.emitted('parent-milestone')).toBeDefined();
        expect(wrapper.emitted('parent-milestone')[0]).toEqual([
          expect.objectContaining({
            id: mockFeaturesMilestone.id,
            title: mockFeaturesMilestone.title,
          }),
        ]);
      });
    });
  });

  describe('work item type configuration', () => {
    describe('query selection based on configuration', () => {
      describe.each`
        workItemType               | isGroupWorkItemType | expectedQuery
        ${'Epic'}                  | ${true}             | ${'group'}
        ${'Epic'}                  | ${null}             | ${'project'}
        ${'Objective'}             | ${false}            | ${'project'}
        ${'Objective'}             | ${null}             | ${'project'}
        ${'Issue'}                 | ${true}             | ${'group'}
        ${'Issue'}                 | ${null}             | ${'project'}
        ${'Custom work item type'} | ${false}            | ${'group'}
      `(
        'with workItemType=$workItemType, isGroupWorkItemType=$isGroupWorkItemType',
        ({ workItemType, isGroupWorkItemType, expectedQuery }) => {
          beforeEach(async () => {
            mockWorkItemConfigGetter.mockImplementation(() => {
              return { isGroupWorkItemType };
            });

            createComponent({
              workItemType,
              allowedParentTypesQueryHandler: jest
                .fn()
                .mockResolvedValue(allowedParentTypesResponse),
            });

            showDropdown();
            await waitForPromises();
          });

          it('selects correct query', () => {
            const expectedHandler =
              expectedQuery === 'group'
                ? groupWorkItemsSuccessHandler
                : availableWorkItemsSuccessHandler;
            expect(expectedHandler).toHaveBeenCalled();
          });
        },
      );
    });

    describe('propagatesMilestone', () => {
      describe.each`
        workItemType | propagatesMilestone | isGroupWorkItemType | shouldEmitMilestone
        ${'Epic'}    | ${true}             | ${true}             | ${true}
        ${'Epic'}    | ${false}            | ${true}             | ${false}
        ${'Epic'}    | ${null}             | ${true}             | ${false}
        ${'Issue'}   | ${true}             | ${true}             | ${true}
        ${'Issue'}   | ${false}            | ${true}             | ${false}
        ${'Issue'}   | ${null}             | ${true}             | ${false}
      `(
        'with workItemType=$workItemType and propagatesMilestone=$propagatesMilestone',
        ({ workItemType, propagatesMilestone, isGroupWorkItemType, shouldEmitMilestone }) => {
          beforeEach(async () => {
            mockWorkItemConfigGetter.mockImplementation(() => {
              return {
                isGroupWorkItemType,
                widgetDefinitions: [
                  {
                    type: 'HIERARCHY',
                    propagatesMilestone,
                    __typename: 'WorkItemWidgetDefinitionHierarchy',
                  },
                ],
              };
            });

            createComponent({
              workItemType,
              allowedParentTypesQueryHandler: jest
                .fn()
                .mockResolvedValue(allowedParentTypesResponse),
            });
            showDropdown();
            await waitForPromises();

            selectWorkItem(firstParentOption.id);
            await waitForPromises();
            await nextTick();
          });

          it('emits `parent-milestone` correctly', () => {
            if (shouldEmitMilestone) {
              expect(wrapper.emitted('parent-milestone')).toEqual([
                [
                  expect.objectContaining({
                    id: mockFeaturesMilestone.id,
                    title: mockFeaturesMilestone.title,
                  }),
                ],
              ]);
            } else {
              expect(wrapper.emitted('parent-milestone')).toBeUndefined();
            }
          });
        },
      );
    });

    describe('when candidate parent epics have a parent', () => {
      it('includes parentTitle on list items that have a hierarchy parent and omits it otherwise', async () => {
        const subEpicNode = {
          ...firstParentOption,
          id: 'gid://gitlab/WorkItem/901',
          title: 'Sub Epic',
          titleHtml: 'Sub Epic',
          features: {
            ...firstParentOption.features,
            hierarchy: {
              parent: {
                id: 'gid://gitlab/WorkItem/900',
                title: 'Top Level Epic',
                titleHtml: 'Top <code>Level</code> Epic',
              },
            },
          },
        };
        const topLevelEpicNode = {
          ...firstParentOption,
          id: 'gid://gitlab/WorkItem/900',
          title: 'Top Level Epic',
          titleHtml: 'Top Level Epic',
          features: {
            ...firstParentOption.features,
            hierarchy: {
              parent: null,
            },
          },
        };

        mockWorkItemConfigGetter.mockImplementation(() => ({
          isGroupWorkItemType: true,
          widgetDefinitions: [],
        }));

        createComponent({
          workItemType: 'Issue',
          allowedParentTypesQueryHandler: jest.fn().mockResolvedValue(allowedParentTypesResponse),
          groupSearchQueryHandler: jest.fn().mockResolvedValue({
            data: {
              namespace: {
                id: groupEpicsWithMilestonesQueryResponseWithFeatures.data.namespace.id,
                workItems: {
                  nodes: [subEpicNode, topLevelEpicNode],
                },
              },
            },
          }),
          stubs: {
            WorkItemSidebarDropdownWidget: {
              props: WorkItemSidebarDropdownWidget.props,
              template: `
                <div>
                  <div v-for="item in listItems" :key="item.value" data-testid="dropdown-list-item">
                    <slot name="list-item" :item="item"></slot>
                  </div>
                </div>
              `,
            },
          },
        });

        showDropdown();
        await waitForPromises();

        expect(findSidebarDropdownWidget().props('listItems')).toStrictEqual([
          {
            text: 'Sub Epic',
            textHtml: 'Sub Epic',
            value: 'gid://gitlab/WorkItem/901',
            state: 'OPEN',
            parentTitle: 'Top Level Epic',
            parentTitleHtml: 'Top <code>Level</code> Epic',
          },
          {
            text: 'Top Level Epic',
            textHtml: 'Top Level Epic',
            value: 'gid://gitlab/WorkItem/900',
            state: 'OPEN',
          },
        ]);

        const renderedItems = wrapper.findAllByTestId('dropdown-list-item');
        expect(renderedItems).toHaveLength(2);
        expect(renderedItems.at(0).text()).toContain('Sub Epic');
        expect(renderedItems.at(1).text()).toBe('Top Level Epic');

        const subEpicContext = renderedItems
          .at(0)
          .find('[data-testid="work-item-parent-item-context"]');
        expect(subEpicContext.exists()).toBe(true);
        expect(subEpicContext.text()).toBe('Parent Top Level Epic');
        expect(subEpicContext.find('code').text()).toBe('Level');
        expect(subEpicContext.findComponent(GlIcon).props('name')).toBe('work-item-parent');

        expect(
          renderedItems.at(1).find('[data-testid="work-item-parent-item-context"]').exists(),
        ).toBe(false);
      });
    });
  });

  describe('closed parent state indicator', () => {
    const closedReferenceResponse = {
      data: {
        workItemsByReference: {
          nodes: [
            {
              ...mockWorkItemReferenceQueryResponse.data.workItemsByReference.nodes[0],
              id: 'gid://gitlab/WorkItem/888',
              title: 'Closed referenced epic',
              titleHtml: 'Closed referenced epic',
              state: STATE_CLOSED,
            },
          ],
        },
      },
    };

    const dropdownItemsStub = stubComponent(WorkItemSidebarDropdownWidget, {
      template: `
        <div>
          <div data-testid="parent-readonly">
            <slot name="readonly"></slot>
          </div>
          <template v-for="entry in listItems">
            <div v-if="entry.options" :key="entry.text" data-testid="dropdown-section">
              <span data-testid="dropdown-section-header">{{ entry.text }}</span>
              <div v-for="item in entry.options" :key="item.value" data-testid="dropdown-list-item">
                <slot name="list-item" :item="item"></slot>
              </div>
            </div>
            <div v-else :key="entry.value" data-testid="dropdown-list-item">
              <slot name="list-item" :item="entry"></slot>
            </div>
          </template>
        </div>
      `,
    });

    const createClosedParentStateHandler = (id = mockParentWidgetResponse.id) =>
      jest.fn().mockResolvedValue({
        data: {
          workItem: {
            id,
            state: STATE_CLOSED,
            __typename: 'WorkItem',
          },
        },
      });

    describe('when the selected parent is closed', () => {
      let parentStateQueryHandler;

      beforeEach(async () => {
        parentStateQueryHandler = createClosedParentStateHandler();
        createComponent({
          parent: mockParentWidgetResponse,
          parentStateQueryHandler,
          searchQueryHandler: jest.fn().mockResolvedValue(availableObjectivesResponseWithoutParent),
          stubs: { WorkItemSidebarDropdownWidget: dropdownItemsStub },
        });
        await waitForPromises();
      });

      it('queries parent state and shows "(closed)" in subtle text in the sidebar', () => {
        expect(parentStateQueryHandler).toHaveBeenCalledWith({
          id: mockParentWidgetResponse.id,
        });

        expect(findLink().text()).toBe(mockParentWidgetResponse.title);
        expect(findLink().classes()).toEqual(expect.arrayContaining(['gl-min-w-0', 'gl-truncate']));
        expect(findClosedLabel().text()).toBe('(closed)');
        expect(findClosedLabel().classes()).toEqual(
          expect.arrayContaining(['gl-shrink-0', 'gl-text-subtle']),
        );
      });

      describe('when the dropdown is opened', () => {
        beforeEach(async () => {
          showDropdown();
          await waitForPromises();
        });

        it('groups closed and open items under Closed and Open section headers', () => {
          const headers = wrapper
            .findAllByTestId('dropdown-section-header')
            .wrappers.map((header) => header.text());

          expect(headers).toEqual(['Closed', 'Open']);
          expect(findSidebarDropdownWidget().props('listItems')).toEqual([
            {
              text: 'Closed',
              options: [
                expect.objectContaining({
                  value: mockParentWidgetResponse.id,
                  state: STATE_CLOSED,
                }),
              ],
            },
            {
              text: 'Open',
              options: [
                expect.objectContaining({ value: 'gid://gitlab/WorkItem/712', state: 'OPEN' }),
                expect.objectContaining({ value: 'gid://gitlab/WorkItem/711', state: 'OPEN' }),
              ],
            },
          ]);
        });
      });
    });

    describe('when fetching parent state fails', () => {
      beforeEach(async () => {
        createComponent({
          parent: mockParentWidgetResponse,
          parentStateQueryHandler: failedQueryHandler,
        });
        await waitForPromises();
      });

      it('keeps rendering the parent link without emitting an error', () => {
        expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
        expect(wrapper.emitted('error')).toBeUndefined();
        expect(findLink().text()).toBe(mockParentWidgetResponse.title);
        expect(findClosedLabel().exists()).toBe(false);
      });
    });

    describe('when the parent changes and the new parent state cannot be fetched', () => {
      beforeEach(async () => {
        const parentStateQueryHandler = jest
          .fn()
          .mockResolvedValueOnce({
            data: {
              workItem: {
                id: 'gid://gitlab/WorkItem/716',
                state: 'CLOSED',
                __typename: 'WorkItem',
              },
            },
          })
          .mockRejectedValueOnce(new Error());

        createComponent({ parent: mockParentWidgetResponse, parentStateQueryHandler });
        await waitForPromises();

        await wrapper.setProps({
          parent: {
            ...mockParentWidgetResponse,
            id: 'gid://gitlab/WorkItem/717',
            title: 'Objective 104',
            titleHtml: 'Objective 104',
          },
        });
        await waitForPromises();
      });

      it('shows the new parent without the previous parent "(closed)" text', () => {
        expect(findLink().text()).toBe('Objective 104');
        expect(findClosedLabel().exists()).toBe(false);
      });
    });

    describe('when there is no parent', () => {
      let parentStateQueryHandler;

      beforeEach(async () => {
        parentStateQueryHandler = jest.fn();
        createComponent({ parentStateQueryHandler });
        await waitForPromises();
      });

      it('does not query parent state', () => {
        expect(parentStateQueryHandler).not.toHaveBeenCalled();
      });
    });

    describe('when the selected parent is open', () => {
      let parentStateQueryHandler;

      beforeEach(async () => {
        parentStateQueryHandler = jest.fn().mockResolvedValue({
          data: {
            workItem: {
              id: mockParentWidgetResponse.id,
              state: 'OPEN',
              __typename: 'WorkItem',
            },
          },
        });
        createComponent({ parent: mockParentWidgetResponse, parentStateQueryHandler });
        await waitForPromises();
      });

      it('queries parent state and does not show "(closed)" text in the sidebar', () => {
        expect(parentStateQueryHandler).toHaveBeenCalledWith({
          id: mockParentWidgetResponse.id,
        });
        expect(findClosedLabel().exists()).toBe(false);
      });
    });

    describe('when a closed work item reference is pasted', () => {
      beforeEach(async () => {
        createComponent({
          referencesQueryHandler: jest.fn().mockResolvedValue(closedReferenceResponse),
          stubs: { WorkItemSidebarDropdownWidget: dropdownItemsStub },
        });

        showDropdown();
        await waitForPromises();

        findSidebarDropdownWidget().vm.$emit('search-started', 'gitlab-org/test-project-path#111');
        await waitForPromises();
      });

      it('groups it under the Closed section header and keeps it selectable', async () => {
        const headers = wrapper
          .findAllByTestId('dropdown-section-header')
          .wrappers.map((header) => header.text());
        expect(headers).toEqual(['Closed']);
        expect(wrapper.findAllByTestId('dropdown-list-item')).toHaveLength(1);

        selectWorkItem('gid://gitlab/WorkItem/888');
        await waitForPromises();

        expect(successUpdateWorkItemMutationHandler).toHaveBeenCalledWith({
          input: {
            id: workItemId,
            hierarchyWidget: {
              parentId: 'gid://gitlab/WorkItem/888',
            },
          },
        });
        expect(findClosedLabel().text()).toBe('(closed)');
      });
    });

    describe('when an open work item reference is pasted', () => {
      beforeEach(async () => {
        createComponent({
          stubs: { WorkItemSidebarDropdownWidget: dropdownItemsStub },
        });

        showDropdown();
        await waitForPromises();

        findSidebarDropdownWidget().vm.$emit('search-started', 'gitlab-org/test-project-path#111');
        await waitForPromises();
      });

      it('lists it without section headers', () => {
        const itemWrappers = wrapper.findAllByTestId('dropdown-list-item');

        expect(wrapper.findAllByTestId('dropdown-section')).toHaveLength(0);
        expect(itemWrappers).toHaveLength(1);
        expect(itemWrappers.at(0).text()).toBe('Objective linked items 104');
      });
    });

    describe('when a pasted reference is selected while another parent is set', () => {
      let referencesQueryHandler;

      beforeEach(async () => {
        referencesQueryHandler = jest
          .fn()
          .mockResolvedValueOnce(mockWorkItemReferenceQueryResponse)
          .mockResolvedValueOnce({ data: { workItemsByReference: { nodes: [] } } });

        createComponent({
          parent: mockParentWidgetResponse,
          referencesQueryHandler,
          mutationHandler: jest.fn().mockImplementation(() => new Promise(() => {})),
        });

        showDropdown();
        await waitForPromises();

        findSidebarDropdownWidget().vm.$emit('search-started', 'gitlab-org/test-project-path#111');
        await waitForPromises();

        selectWorkItem('gid://gitlab/WorkItem/705');
        await waitForPromises();
      });

      it('shows the selected work item in the sidebar link and toggle', () => {
        expect(findLink().attributes('href')).toBe('/gitlab-org/gitlab-test/-/work_items/1');
        expect(findLink().text()).toBe('Objective linked items 104');
        expect(findSidebarDropdownWidget().props('toggleDropdownText')).toBe(
          'Objective _linked_ items 104',
        );
      });

      describe('when the list is replaced before parent updates', () => {
        beforeEach(async () => {
          showDropdown();
          findSidebarDropdownWidget().vm.$emit(
            'search-started',
            'gitlab-org/test-project-path#999',
          );
          await waitForPromises();
        });

        it('falls back to resolvedParent', () => {
          expect(findLink().attributes('href')).toBe(mockParentWidgetResponse.webPath);
          expect(findLink().text()).toBe(mockParentWidgetResponse.title);
          expect(findSidebarDropdownWidget().props('toggleDropdownText')).toBe(
            mockParentWidgetResponse.title,
          );
        });
      });
    });

    describe('when a pasted reference is selected with no parent and the list is replaced before parent updates', () => {
      beforeEach(async () => {
        const referencesQueryHandler = jest
          .fn()
          .mockResolvedValueOnce(mockWorkItemReferenceQueryResponse)
          .mockResolvedValueOnce({ data: { workItemsByReference: { nodes: [] } } });

        createComponent({
          referencesQueryHandler,
          mutationHandler: jest.fn().mockImplementation(() => new Promise(() => {})),
        });

        showDropdown();
        await waitForPromises();

        findSidebarDropdownWidget().vm.$emit('search-started', 'gitlab-org/test-project-path#111');
        await waitForPromises();

        selectWorkItem('gid://gitlab/WorkItem/705');
        await waitForPromises();

        showDropdown();
        findSidebarDropdownWidget().vm.$emit('search-started', 'gitlab-org/test-project-path#999');
        await waitForPromises();
      });

      it('falls back to None in the sidebar link and toggle', () => {
        expect(findLink().text()).toBe('None');
        expect(findSidebarDropdownWidget().props('toggleDropdownText')).toBe('None');
      });
    });
  });
});
