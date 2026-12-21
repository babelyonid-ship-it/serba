import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlLink } from '@gitlab/ui';
import WorkItemMilestone from '~/work_items/components/work_item_milestone.vue';
import WorkItemSidebarDropdownWidget from '~/work_items/components/shared/work_item_sidebar_dropdown_widget.vue';
import createMockApollo from 'helpers/mock_apollo_helper';
import { mockTracking } from 'helpers/tracking_helper';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { TRACKING_CATEGORY_SHOW } from '~/work_items/constants';
import { newWorkItemId } from '~/work_items/utils';
import updateWorkItemMutation from '~/work_items/graphql/update_work_item.mutation.graphql';
import projectMilestonesQuery from '~/sidebar/queries/project_milestones.query.graphql';
import { ISSUE_MR_CHANGE_MILESTONE } from '~/behaviors/shortcuts/keybindings';
import {
  updateWorkItemMutationErrorResponse,
  updateWorkItemMutationResponseFactory,
  projectMilestonesResponse,
  projectMilestonesResponseWithNoMilestones,
  mockMilestoneWidgetResponse,
} from 'ee_else_ce_jest/work_items/mock_data';

const updateWorkItemMutationResponse = updateWorkItemMutationResponseFactory();

describe('WorkItemMilestone component', () => {
  Vue.use(VueApollo);

  let wrapper;

  const workItemId = 'gid://gitlab/WorkItem/1';
  const workItemType = 'Task';

  const findSidebarDropdownWidget = () => wrapper.findComponent(WorkItemSidebarDropdownWidget);

  const successSearchQueryHandler = jest.fn().mockResolvedValue(projectMilestonesResponse);
  const successSearchWithNoMatchingMilestones = jest
    .fn()
    .mockResolvedValue(projectMilestonesResponseWithNoMilestones);
  const successUpdateWorkItemMutationHandler = jest
    .fn()
    .mockResolvedValue(updateWorkItemMutationResponse);

  const showDropdown = () => findSidebarDropdownWidget().vm.$emit('dropdown-shown');

  const createComponent = ({
    mountFn = shallowMountExtended,
    canUpdate = true,
    milestone = mockMilestoneWidgetResponse,
    searchQueryHandler = successSearchQueryHandler,
    mutationHandler = successUpdateWorkItemMutationHandler,
    isGroup = false,
    id = workItemId,
  } = {}) => {
    wrapper = mountFn(WorkItemMilestone, {
      apolloProvider: createMockApollo([
        [projectMilestonesQuery, searchQueryHandler],
        [updateWorkItemMutation, mutationHandler],
      ]),
      propsData: {
        fullPath: 'full-path',
        canUpdate,
        workItemMilestone: milestone,
        workItemId: id,
        workItemType,
        isGroup,
      },
    });
  };

  it('has "Milestone" label', () => {
    createComponent();

    expect(findSidebarDropdownWidget().props('dropdownLabel')).toBe('Milestone');
  });

  it('has key shortcut tooltip', () => {
    createComponent();

    expect(findSidebarDropdownWidget().props('shortcut')).toBe(ISSUE_MR_CHANGE_MILESTONE);
  });

  describe('Default text with canUpdate false and milestone value', () => {
    describe.each`
      description             | milestone                      | value
      ${'when no milestone'}  | ${null}                        | ${'None'}
      ${'when milestone set'} | ${mockMilestoneWidgetResponse} | ${mockMilestoneWidgetResponse.title}
    `('$description', ({ milestone, value }) => {
      it(`has a value of "${value}"`, () => {
        createComponent({ mountFn: mountExtended, canUpdate: false, milestone });

        expect(findSidebarDropdownWidget().props('canUpdate')).toBe(false);
        expect(wrapper.text()).toContain(value);
      });
    });

    it('shows set milestone with attributes required for popover', () => {
      createComponent({ mountFn: mountExtended, milestone: mockMilestoneWidgetResponse });

      const milestoneLink = wrapper.findComponent(GlLink);
      expect(milestoneLink.classes()).toContain('has-popover');
      expect(milestoneLink.attributes()).toEqual(
        expect.objectContaining({
          'data-placement': 'left',
          'data-reference-type': 'milestone',
          'data-milestone': '30',
        }),
      );
    });
  });

  describe('Dropdown search', () => {
    describe('when no items', () => {
      beforeEach(() => {
        createComponent({
          searchQueryHandler: successSearchWithNoMatchingMilestones,
        });
      });

      it('shows no matching results', () => {
        expect(findSidebarDropdownWidget().props('listItems')).toHaveLength(0);
      });
    });
  });

  describe('Dropdown options', () => {
    beforeEach(() => {
      createComponent({ canUpdate: true });
    });

    describe('when dropdown is opened', () => {
      beforeEach(async () => {
        showDropdown();
        await waitForPromises();
      });

      it('calls successSearchQueryHandler with variables', () => {
        expect(successSearchQueryHandler).toHaveBeenCalledWith({
          first: 20,
          fullPath: 'full-path',
          state: 'active',
          title: '',
        });
      });
    });

    describe('when the items are being fetched on click', () => {
      it('shows the skeleton loader', async () => {
        showDropdown();
        await nextTick();

        expect(findSidebarDropdownWidget().props('loading')).toBe(true);
      });
    });

    describe('when the items have finished fetching', () => {
      beforeEach(async () => {
        showDropdown();
        await waitForPromises();
      });

      it('shows the milestones in dropdown', () => {
        expect(findSidebarDropdownWidget().props('loading')).toBe(false);
        expect(findSidebarDropdownWidget().props('listItems')).toHaveLength(
          projectMilestonesResponse.data.namespace.attributes.nodes.length,
        );
      });
    });

    it('changes the milestone to null on clear', async () => {
      findSidebarDropdownWidget().vm.$emit('update-value', null);

      await nextTick();

      expect(findSidebarDropdownWidget().props('updateInProgress')).toBe(true);
      expect(successUpdateWorkItemMutationHandler).toHaveBeenCalledWith({
        input: {
          id: workItemId,
          milestoneWidget: {
            milestoneId: null,
          },
        },
      });

      await waitForPromises();
      expect(findSidebarDropdownWidget().props('updateInProgress')).toBe(false);
      expect(findSidebarDropdownWidget().props('itemValue')).toBe(null);
    });

    describe('when user clicks on Clear', () => {
      beforeEach(async () => {
        findSidebarDropdownWidget().vm.$emit('update-value', null);
        await waitForPromises();
      });

      it('clears the autofilled parent milestone', () => {
        expect(wrapper.emitted('parent-milestone')).toEqual([[null]]);
        expect(findSidebarDropdownWidget().props('itemValue')).toBe(null);
      });
    });

    it('changes the milestone to the selected milestone', async () => {
      const milestoneAtIndex = projectMilestonesResponse.data.namespace.attributes.nodes[0];

      showDropdown();

      await waitForPromises();
      findSidebarDropdownWidget().vm.$emit('update-value', milestoneAtIndex.id);

      await nextTick();

      expect(findSidebarDropdownWidget().props('itemValue')).toBe(milestoneAtIndex.id);
    });
  });

  describe('when creating a new work item', () => {
    it('emits `update-widget-draft` with the selected milestone path', async () => {
      const milestoneAtIndex = projectMilestonesResponse.data.namespace.attributes.nodes[0];
      createComponent({ id: newWorkItemId(workItemType) });

      showDropdown();
      await waitForPromises();
      findSidebarDropdownWidget().vm.$emit('update-value', milestoneAtIndex.id);

      expect(wrapper.emitted('update-widget-draft')).toEqual([
        [{ milestone: expect.objectContaining({ webPath: milestoneAtIndex.webPath }) }],
      ]);
    });
  });

  describe('Error handlers', () => {
    describe.each`
      errorType          | expectedErrorMessage                                                 | mockValue                              | resolveFunction
      ${'graphql error'} | ${'Something went wrong while updating the Task. Please try again.'} | ${updateWorkItemMutationErrorResponse} | ${'mockResolvedValue'}
      ${'network error'} | ${'Something went wrong while updating the Task. Please try again.'} | ${new Error()}                         | ${'mockRejectedValue'}
    `('with a $errorType', ({ mockValue, expectedErrorMessage, resolveFunction }) => {
      beforeEach(async () => {
        createComponent({
          mutationHandler: jest.fn()[resolveFunction](mockValue),
          canUpdate: true,
        });

        showDropdown();
        findSidebarDropdownWidget().vm.$emit('update-value', null);

        await waitForPromises();
      });

      it('emits an error', () => {
        expect(wrapper.emitted('error')).toEqual([[expectedErrorMessage]]);
      });
    });
  });

  describe('Tracking event', () => {
    it('tracks updating the milestone', async () => {
      const trackingSpy = mockTracking(undefined, wrapper.element, jest.spyOn);
      createComponent({ canUpdate: true });

      showDropdown();
      findSidebarDropdownWidget().vm.$emit('update-value', null);

      await waitForPromises();

      expect(trackingSpy).toHaveBeenCalledWith(TRACKING_CATEGORY_SHOW, 'updated_milestone', {
        category: TRACKING_CATEGORY_SHOW,
        label: 'item_milestone',
        property: 'type_Task',
        extra: { viewContext: 'full_screen' },
      });
    });
  });
});
