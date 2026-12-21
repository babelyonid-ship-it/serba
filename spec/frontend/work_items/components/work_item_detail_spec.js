import { GlAlert, GlEmptyState } from '@gitlab/ui';
import Vue, { h, nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import MockAdapter from 'axios-mock-adapter';
import { HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import { isLoggedIn } from '~/lib/utils/common_utils';
import axios from '~/lib/utils/axios_utils';
import toast from '~/vue_shared/plugins/global_toast';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { makeMockUserCalloutDismisser } from 'helpers/mock_user_callout_dismisser';
import waitForPromises from 'helpers/wait_for_promises';
import setWindowLocation from 'helpers/set_window_location_helper';
import { useRealDate } from 'helpers/fake_date';
import { typePolicies } from '~/lib/graphql';
import possibleTypes from '~/graphql_shared/possible_types.json';
import { config as issuableClientConfig } from '~/graphql_shared/issuable_client';
import BaseLayout from '~/vue_shared/components/base_layout.vue';
import DetailLayout from '~/vue_shared/components/detail_layout.vue';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import ServiceDeskEnabledAlert from '~/work_items/components/service_desk_enabled_alert.vue';
import UserCalloutDismisser from '~/vue_shared/components/user_callout_dismisser.vue';
import WorkItemLoading from '~/work_items/components/work_item_loading.vue';
import WorkItemDetail from '~/work_items/components/work_item_detail.vue';
import WorkItemActions from '~/work_items/components/work_item_actions.vue';
import WorkItemAncestors from '~/work_items/components/work_item_ancestors/work_item_ancestors.vue';
import WorkItemDescription from '~/work_items/components/work_item_description.vue';
import WorkItemLinkedResources from '~/work_items/components/work_item_linked_resources.vue';
import WorkItemCreatedUpdated from '~/work_items/components/work_item_created_updated.vue';
import WorkItemAttributesWrapper from '~/work_items/components/work_item_attributes_wrapper.vue';
import WorkItemErrorTracking from '~/work_items/components/work_item_error_tracking.vue';
import WorkItemTree from '~/work_items/components/work_item_links/work_item_tree.vue';
import WorkItemRelationships from '~/work_items/components/work_item_relationships/work_item_relationships.vue';
import WorkItemNotes from '~/work_items/components/work_item_notes.vue';
import WorkItemStickyHeader from '~/work_items/components/work_item_sticky_header.vue';
import WorkItemTestCaseModal from '~/work_items/components/work_item_test_case_modal.vue';
import WorkItemTitle from '~/work_items/components/work_item_title.vue';
import WorkItemAbuseModal from '~/work_items/components/work_item_abuse_modal.vue';
import WorkItemDetailPanel from '~/work_items/components/work_item_detail_panel.vue';
import WorkItemTodosWidget from '~/work_items/components/work_item_todos_widget.vue';
import WorkItemNotificationsWidget from '~/work_items/components/work_item_notifications_widget.vue';
import DesignWidget from '~/work_items/components/design_management/design_management_widget.vue';
import DesignUploadButton from '~/work_items/components/design_management/upload_button.vue';
import WorkItemCreateBranchMergeRequestSplitButton from '~/work_items/components/work_item_development/work_item_create_branch_merge_request_split_button.vue';
import WorkItemDevelopment from '~/work_items/components/work_item_development/work_item_development.vue';
import DesignDropzone from '~/vue_shared/components/upload_dropzone/upload_dropzone.vue';
import uploadDesignMutation from '~/work_items/components/design_management/graphql/upload_design.mutation.graphql';
import { i18n, STATE_CLOSED, WORK_ITEM_DETAIL_PANEL } from '~/work_items/constants';
import workItemByIdQuery from '~/work_items/graphql/work_item_by_id.query.graphql';
import workItemByIidQuery from '~/work_items/graphql/work_item_by_iid.query.graphql';
import updateWorkItemMutation from '~/work_items/graphql/update_work_item.mutation.graphql';
import workItemUpdatedSubscription from '~/work_items/graphql/work_item_updated.subscription.graphql';
import getAllowedWorkItemChildTypes from '~/work_items/graphql/work_item_allowed_children.query.graphql';
import workspacePermissionsQuery from '~/work_items/graphql/workspace_permissions.query.graphql';
import workItemLinkedItemsQuery from '~/work_items/graphql/work_item_linked_items.query.graphql';
import workItemNotesByIidQuery from '~/work_items/graphql/notes/work_item_notes_by_iid.query.graphql';

import {
  workItemByIidResponseFactory,
  workItemQueryResponse,
  mockParent,
  workItemLinkedItemsResponse,
  objectiveType,
  epicType,
  mockBlockingLinkedItem,
  testCaseType,
  ticketType,
  allowedChildrenTypesResponse,
  mockProjectPermissionsQueryResponse,
  mockUploadDesignMutationResponse,
  mockUploadSkippedDesignMutationResponse,
  mockUploadErrorDesignMutationResponse,
  mockWorkItemNotesByIidResponse,
} from 'ee_else_ce_jest/work_items/mock_data';

jest.mock('~/lib/utils/common_utils');
jest.mock('~/work_items/components/design_management/cache_updates');
jest.mock('~/vue_shared/plugins/global_toast');

describe('WorkItemDetail component', () => {
  let wrapper;
  let mockApollo;
  let axiosMock;

  Vue.use(VueApollo);

  const workItemByIidQueryResponse = workItemByIidResponseFactory({
    canUpdate: true,
    canDelete: true,
  });
  const workItemQueryResponseWithNoPermissions = workItemByIidResponseFactory({
    canUpdate: false,
    canDelete: false,
  });
  const workItemQueryResponseWithoutParent = workItemByIidResponseFactory({
    parent: null,
    canUpdate: true,
    canDelete: true,
  });
  const workItemByIdQueryHandler = jest.fn().mockReturnValue(workItemQueryResponse);
  const successHandler = jest.fn().mockReturnValue(workItemByIidQueryResponse);
  const successHandlerWithNoPermissions = jest
    .fn()
    .mockReturnValue(workItemQueryResponseWithNoPermissions);
  const { id } = workItemByIidQueryResponse.data.namespace.workItem;
  const workItemUpdatedSubscriptionHandler = jest
    .fn()
    .mockReturnValue({ data: { workItemUpdated: null } });

  const allowedChildrenTypesSuccessHandler = jest
    .fn()
    .mockReturnValue(allowedChildrenTypesResponse);
  const workspacePermissionsAllowedHandler = jest
    .fn()
    .mockReturnValue(mockProjectPermissionsQueryResponse());
  const workspacePermissionsNotAllowedHandler = jest
    .fn()
    .mockReturnValue(
      mockProjectPermissionsQueryResponse({ createDesign: false, moveDesign: false }),
    );
  const uploadSuccessDesignMutationHandler = jest
    .fn()
    .mockReturnValue(mockUploadDesignMutationResponse);
  const uploadSkippedDesignMutationHandler = jest
    .fn()
    .mockReturnValue(mockUploadSkippedDesignMutationResponse);
  const uploadErrorDesignMutationHandler = jest
    .fn()
    .mockReturnValue(mockUploadErrorDesignMutationResponse);

  const workItemLinkedItemsSuccessHandler = () => workItemLinkedItemsResponse;

  const findAlert = () => wrapper.findComponent(GlAlert);
  const findEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findWorkItemLoading = () => wrapper.findComponent(WorkItemLoading);
  const findPageHeading = () => wrapper.findComponent(PageHeading);
  const findWorkItemActions = () => wrapper.findComponent(WorkItemActions);
  const findWorkItemTitle = () => wrapper.findComponent(WorkItemTitle);
  const findCreatedUpdated = () => wrapper.findComponent(WorkItemCreatedUpdated);
  const findWorkItemDescription = () => wrapper.findComponent(WorkItemDescription);
  const findWorkItemAttributesWrapper = () => wrapper.findComponent(WorkItemAttributesWrapper);
  const findAncestors = () => wrapper.findComponent(WorkItemAncestors);
  const findWorkItemType = () => wrapper.findByTestId('work-item-type');
  const findErrorTrackingWidget = () => wrapper.findComponent(WorkItemErrorTracking);
  const findLinkedResourcesWidget = () => wrapper.findComponent(WorkItemLinkedResources);
  const findHierarchyTree = () => wrapper.findComponent(WorkItemTree);
  const findWorkItemRelationships = () => wrapper.findComponent(WorkItemRelationships);
  const findNotesWidget = () => wrapper.findComponent(WorkItemNotes);
  const findNotificationsWidget = () => wrapper.findComponent(WorkItemNotificationsWidget);
  const findWorkItemAbuseModal = () => wrapper.findComponent(WorkItemAbuseModal);
  const findTodosWidget = () => wrapper.findComponent(WorkItemTodosWidget);
  const findStickyHeader = () => wrapper.findComponent(WorkItemStickyHeader);
  const findWorkItemTwoColumnViewContainer = () => wrapper.findByTestId('work-item-overview');
  const findRightSidebar = () => wrapper.findByTestId('work-item-overview-right-sidebar');
  const findEditButton = () => wrapper.findComponentByTestId('work-item-edit-form-button');
  const findWorkItemDesigns = () => wrapper.findComponent(DesignWidget);
  const findDesignUploadButton = () => wrapper.findComponent(DesignUploadButton);
  const findDetailWrapper = () => wrapper.findByTestId('detail-wrapper');
  const findDetailPanel = () => wrapper.findComponent(WorkItemDetailPanel);
  const findCreateMergeRequestSplitButton = () =>
    wrapper.findComponent(WorkItemCreateBranchMergeRequestSplitButton);
  const findDesignDropzone = () => wrapper.findComponent(DesignDropzone);
  const findDesignUploadButtonObserver = () =>
    wrapper.findComponentByTestId('design-upload-button-observer');
  const findWorkItemDetailInfo = () => wrapper.findByTestId('info-alert');
  const findDetailLayout = () => wrapper.findComponent(DetailLayout);
  const findDetailLayoutContainer = () => wrapper.findByTestId('detail-layout-container');
  const findRootNode = () => wrapper.findByTestId('work-item-detail');
  const findRefetchAlert = () => wrapper.findByTestId('work-item-refetch-alert');
  const findUserCalloutDismisser = () => wrapper.findComponent(UserCalloutDismisser);
  const findWorkItemTestCaseModal = () => wrapper.findComponent(WorkItemTestCaseModal);
  const findServiceDeskEnabledAlert = () => wrapper.findComponent(ServiceDeskEnabledAlert);

  const mockDragEvent = ({ types = ['Files'], files = [], items = [] }) => {
    return { dataTransfer: { types, files, items } };
  };

  // The work items app runs on the `issuable_client` cache config, whose merge functions decide
  // what survives a refetch.
  const issuableCacheOptions = {
    typePolicies: { ...typePolicies, ...issuableClientConfig.cacheConfig.typePolicies },
    possibleTypes: { ...possibleTypes, ...issuableClientConfig.cacheConfig.possibleTypes },
  };

  const createComponent = ({
    props = {},
    provide = {},
    handler = successHandler,
    workItemByIdHandler = workItemByIdQueryHandler,
    mutationHandler,
    router = true,
    workspacePermissionsHandler = workspacePermissionsAllowedHandler,
    uploadDesignMutationHandler = uploadSuccessDesignMutationHandler,
    allowedChildrenTypesHandler = allowedChildrenTypesSuccessHandler,
    lastRealtimeUpdatedAt = new Date('2023-01-01T12:00:00.000Z'),
    scopedSlots = {},
    stubs = {},
    cacheOptions,
  } = {}) => {
    mockApollo = createControlledMockApollo(
      [
        [workItemByIidQuery, handler],
        [workItemByIdQuery, workItemByIdHandler],
        [updateWorkItemMutation, mutationHandler],
        [workItemUpdatedSubscription, workItemUpdatedSubscriptionHandler],
        [getAllowedWorkItemChildTypes, allowedChildrenTypesHandler],
        [workspacePermissionsQuery, workspacePermissionsHandler],
        [uploadDesignMutation, uploadDesignMutationHandler],
        [workItemLinkedItemsQuery, workItemLinkedItemsSuccessHandler],
      ],
      {},
      cacheOptions,
    );

    wrapper = shallowMountExtended(WorkItemDetail, {
      apolloProvider: mockApollo.apolloProvider,
      isLoggedIn: isLoggedIn(),
      propsData: {
        isDetailPanel: false,
        workItemFullPath: 'group/project',
        workItemId: '',
        workItemIid: '1',
        ...props,
      },
      data() {
        return {
          lastRealtimeUpdatedAt,
        };
      },
      provide: {
        groupPath: 'group',
        hasLinkedItemsEpicsFeature: true,
        hasSubepicsFeature: true,
        isGroup: false,
        workItemTypesConfiguration: [
          { id: 'gid://gitlab/WorkItems::Type/1', name: 'Issue', isServiceDesk: false },
          { id: 'gid://gitlab/WorkItems::Type/9', name: 'Ticket', isServiceDesk: true },
        ],
        ...provide,
      },
      stubs: {
        BaseLayout,
        DetailLayout,
        PanelActionsPortal: { template: '<div><slot /></div>' },
        WorkItemAncestors: true,
        WorkItemWeight: true,
        WorkItemIteration: true,
        WorkItemHealthStatus: true,
        WorkItemLinkedResources: true,
        WorkItemErrorTracking,
        ...stubs,
      },
      scopedSlots,
      mocks: {
        $router: router,
      },
    });
  };

  beforeEach(() => {
    isLoggedIn.mockReturnValue(true);
    axiosMock = new MockAdapter(axios);
    axiosMock.onGet('/group/project/-/issues/1/can_create_branch').reply(HTTP_STATUS_OK, {
      can_create_branch: true,
      suggested_branch_name: '1-suggested-branch',
    });
  });

  afterEach(() => {
    axiosMock.restore();
    setWindowLocation('');
    localStorage.removeItem('work_item_show_sidebar');
  });

  it.each`
    isDetailPanel | expected
    ${true}       | ${true}
    ${false}      | ${false}
  `('passes isDrawer prop to child component props', async ({ isDetailPanel, expected }) => {
    createComponent({ props: { isDetailPanel } });
    await mockApollo.resolveAll();

    expect(findWorkItemDescription().props('hideFullscreenMarkdownButton')).toBe(expected);
    expect(findNotesWidget().props('hideFullscreenMarkdownButton')).toBe(expected);
    expect(findNotesWidget().props('isDrawer')).toBe(expected);
  });

  describe('when there is no `workItemIid` prop', () => {
    beforeEach(async () => {
      createComponent({ props: { workItemIid: null } });
      await nextTick();
    });

    it('skips the work item query', () => {
      expect(successHandler).not.toHaveBeenCalled();
    });

    it('skips the work item updated subscription', () => {
      expect(workItemUpdatedSubscriptionHandler).not.toHaveBeenCalled();
    });

    it('does not fetch allowed children types for current work item', () => {
      expect(allowedChildrenTypesSuccessHandler).not.toHaveBeenCalled();
    });
  });

  describe('when loading', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders skeleton loader', () => {
      expect(findWorkItemLoading().exists()).toBe(true);
      expect(findWorkItemTitle().exists()).toBe(false);
    });

    it('hides the page heading', () => {
      expect(findPageHeading().exists()).toBe(false);
    });
  });

  describe('when loaded', () => {
    beforeEach(async () => {
      createComponent();
      await mockApollo.resolveAll();
    });

    it('does not render skeleton', () => {
      expect(findWorkItemLoading().exists()).toBe(false);
      expect(findWorkItemTitle().exists()).toBe(true);
    });

    it('updates the document title', () => {
      expect(document.title).toEqual('Updated _title_ (#1) · Task · test-project-path');
    });

    it('renders todos widget if logged in', () => {
      expect(findTodosWidget().exists()).toBe(true);
    });

    it('calls the work item updated subscription', () => {
      expect(workItemUpdatedSubscriptionHandler).toHaveBeenCalledWith({
        id,
      });
    });

    it('fetches allowed children types for current work item', () => {
      expect(allowedChildrenTypesSuccessHandler).toHaveBeenCalled();
    });

    describe('when workItem.id changes', () => {
      beforeEach(async () => {
        wrapper.vm.workItem = { id: 'gid://gitlab/WorkItem/123' };
        await nextTick();
      });

      it('fetches and sets allowedChildTypes', () => {
        expect(allowedChildrenTypesSuccessHandler).toHaveBeenCalledWith({
          id: 'gid://gitlab/WorkItem/123',
        });
      });
    });

    describe('when fetching allowedChildTypes fails', () => {
      beforeEach(async () => {
        const allowedChildrenTypesErrorHandler = jest.fn();
        createComponent({
          props: { workItemId: 'gid://gitlab/WorkItem/123' },
          allowedChildrenTypesHandler: allowedChildrenTypesErrorHandler,
        });
        await mockApollo.resolveQuery(workItemByIdQuery);
        await mockApollo.rejectQuery(getAllowedWorkItemChildTypes);
        await mockApollo.resolveQuery(workspacePermissionsQuery);
        await mockApollo.resolveQuery(workItemLinkedItemsQuery);
      });

      it('handles Apollo error', () => {
        expect(wrapper.vm.allowedChildTypes).toEqual([]);
      });
    });

    it('passes `parentMilestone` prop to work item tree', () => {
      const { milestone } = workItemByIidQueryResponse.data.namespace.workItem.features.milestone;

      expect(findHierarchyTree().props('parentMilestone')).toEqual(milestone);
    });

    describe('when `features` has a milestone', () => {
      const featuresMilestone = {
        __typename: 'Milestone',
        id: 'gid://gitlab/Milestone/45',
        title: 'v5.0',
        expired: false,
        state: 'active',
        startDate: '2025-01-01',
        dueDate: '2025-06-30',
        webPath: '/milestones/45',
        projectMilestone: true,
      };

      beforeEach(async () => {
        const handler = jest.fn().mockReturnValue(
          workItemByIidResponseFactory({
            features: { milestone: { milestone: featuresMilestone } },
          }),
        );

        createComponent({ handler });
        await mockApollo.resolveAll();
      });

      it('passes `parentMilestone` prop from `features` to work item tree', () => {
        expect(findHierarchyTree().props('parentMilestone')).toEqual(featuresMilestone);
      });
    });

    it('renders error tracking widget', () => {
      expect(findErrorTrackingWidget().props()).toEqual({
        fullPath: 'group/project',
        iid: '1',
      });
    });
  });

  describe('test case migration callout', () => {
    const testCaseHandler = jest.fn().mockReturnValue(
      workItemByIidResponseFactory({
        workItemType: testCaseType,
        canUpdate: true,
        canDelete: true,
      }),
    );
    const testCaseMigrationEnabledProvide = { glFeatures: { workItemTestCaseMigration: true } };

    describe('when the work item type is not Test Case', () => {
      beforeEach(async () => {
        createComponent({ provide: testCaseMigrationEnabledProvide });
        await mockApollo.resolveAll();
      });

      it('does not render the callout', () => {
        expect(findUserCalloutDismisser().exists()).toBe(false);
      });
    });

    it('does not render the callout if the workItemTestCaseMigration feature flag is disabled', async () => {
      createComponent({ handler: testCaseHandler });
      await mockApollo.resolveAll();

      expect(findUserCalloutDismisser().exists()).toBe(false);
    });

    describe('when the work item type is Test Case and the feature flag is enabled', () => {
      beforeEach(async () => {
        createComponent({ handler: testCaseHandler, provide: testCaseMigrationEnabledProvide });
        await mockApollo.resolveAll();
      });

      it('renders the callout with the correct feature name', () => {
        expect(findUserCalloutDismisser().props('featureName')).toBe(
          'work_item_test_case_migration',
        );
      });
    });

    describe('when the callout should be shown', () => {
      beforeEach(async () => {
        createComponent({
          handler: testCaseHandler,
          provide: testCaseMigrationEnabledProvide,
          stubs: {
            UserCalloutDismisser: makeMockUserCalloutDismisser({ shouldShowCallout: true }),
          },
        });
        await mockApollo.resolveAll();
      });

      it('renders the test case modal', () => {
        expect(findWorkItemTestCaseModal().exists()).toBe(true);
      });
    });

    describe('when the callout has already been dismissed', () => {
      beforeEach(async () => {
        createComponent({
          handler: testCaseHandler,
          provide: testCaseMigrationEnabledProvide,
          stubs: {
            UserCalloutDismisser: makeMockUserCalloutDismisser({ shouldShowCallout: false }),
          },
        });
        await mockApollo.resolveAll();
      });

      it('does not render the test case modal', () => {
        expect(findWorkItemTestCaseModal().exists()).toBe(false);
      });
    });

    describe('when the modal emits `hide`', () => {
      let dismiss;

      beforeEach(async () => {
        dismiss = jest.fn();
        createComponent({
          handler: testCaseHandler,
          provide: testCaseMigrationEnabledProvide,
          stubs: {
            UserCalloutDismisser: makeMockUserCalloutDismisser({
              dismiss,
              shouldShowCallout: true,
            }),
          },
        });
        await mockApollo.resolveAll();
        findWorkItemTestCaseModal().vm.$emit('hide');
      });

      it('dismisses the callout', () => {
        expect(dismiss).toHaveBeenCalled();
      });
    });
  });

  describe('ServiceDeskEnabledAlert component', () => {
    describe('when the work item type is not Ticket', () => {
      beforeEach(async () => {
        createComponent();
        await mockApollo.resolveAll();
      });

      it('does not render', () => {
        expect(findServiceDeskEnabledAlert().exists()).toBe(false);
      });
    });

    describe('when the work item type is Ticket', () => {
      beforeEach(async () => {
        createComponent({
          handler: jest
            .fn()
            .mockReturnValue(workItemByIidResponseFactory({ workItemType: ticketType })),
        });
        await mockApollo.resolveAll();
      });

      it('renders', () => {
        expect(findServiceDeskEnabledAlert().exists()).toBe(true);
      });
    });
  });

  describe('confidentiality', () => {
    const errorMessage = 'Mutation failed';
    const confidentialWorkItem = workItemByIidResponseFactory({ confidential: true });
    const mutationHandler = jest.fn().mockReturnValue({
      data: {
        workItemUpdate: {
          workItem: confidentialWorkItem.data.namespace.workItem,
          errors: [],
        },
      },
    });

    it('sends updateInProgress props to child component', async () => {
      createComponent({ mutationHandler });
      await mockApollo.resolveAll();

      findWorkItemActions().vm.$emit('toggle-work-item-confidentiality', true);
      await nextTick();

      expect(findWorkItemActions().props('updateInProgress')).toBe(true);
    });

    describe('when mutation is successful', () => {
      beforeEach(async () => {
        createComponent({ mutationHandler });
        await mockApollo.resolveAll();
        findWorkItemActions().vm.$emit('toggle-work-item-confidentiality', true);
        await mockApollo.resolveMutation(updateWorkItemMutation);
        await nextTick();
      });

      it('shows a toast', () => {
        expect(toast).toHaveBeenCalledWith('Confidentiality turned on.');

        expect(mutationHandler).toHaveBeenCalledWith({
          input: {
            id: 'gid://gitlab/WorkItem/1',
            confidential: true,
          },
        });
      });
    });

    describe('when mutation fails', () => {
      beforeEach(async () => {
        createComponent({ mutationHandler: jest.fn() });
        await mockApollo.resolveAll();
        findWorkItemActions().vm.$emit('toggle-work-item-confidentiality', true);
        await mockApollo.rejectMutation(updateWorkItemMutation, new Error(errorMessage));
      });

      it('shows an alert', () => {
        expect(findAlert().text()).toBe(errorMessage);
      });
    });
  });

  describe('description', () => {
    it('does not show description widget if loading description fails', () => {
      createComponent();

      expect(findWorkItemDescription().exists()).toBe(false);
    });

    it('shows description widget if description loads', async () => {
      createComponent();
      await mockApollo.resolveAll();

      expect(findWorkItemDescription().exists()).toBe(true);
    });

    describe('when description is successfully updated', () => {
      let clearDraftSpy;

      beforeEach(async () => {
        clearDraftSpy = jest.fn();
        const mutationHandler = jest.fn().mockReturnValue({
          data: {
            workItemUpdate: {
              workItem: workItemByIidQueryResponse.data.namespace.workItem,
              errors: [],
            },
          },
        });
        createComponent({ mutationHandler });
        await mockApollo.resolveAll();
        findWorkItemDescription().vm.$emit('update-work-item', { clearDraft: clearDraftSpy });
        await mockApollo.resolveMutation(updateWorkItemMutation);
      });

      it('calls clearDraft', () => {
        expect(clearDraftSpy).toHaveBeenCalled();
      });
    });

    describe('when saving edits', () => {
      const workItemId = workItemByIidQueryResponse.data.namespace.workItem.id;
      let mutationHandler;

      const saveEdits = async () => {
        findWorkItemDescription().vm.$emit('update-work-item', {});
        await mockApollo.resolveMutation(updateWorkItemMutation);
      };

      beforeEach(async () => {
        mutationHandler = jest.fn().mockReturnValue({
          data: {
            workItemUpdate: {
              workItem: workItemByIidQueryResponse.data.namespace.workItem,
              errors: [],
            },
          },
        });
        createComponent({ mutationHandler });
        await mockApollo.resolveAll();
      });

      it('sends no update before save', () => {
        expect(mutationHandler).not.toHaveBeenCalled();
      });

      describe('when only the title is edited', () => {
        beforeEach(async () => {
          findWorkItemTitle().vm.$emit('update-draft', 'New title');
          await saveEdits();
        });

        it('sends the title without a description widget', () => {
          expect(mutationHandler).toHaveBeenCalledWith(
            expect.objectContaining({ input: { id: workItemId, title: 'New title' } }),
          );
        });
      });

      describe('when the title and description are edited', () => {
        beforeEach(async () => {
          findWorkItemTitle().vm.$emit('update-draft', 'New title');
          findWorkItemDescription().vm.$emit('update-draft', 'New description');
          await saveEdits();
        });

        it('sends the title and the description', () => {
          expect(mutationHandler).toHaveBeenCalledWith(
            expect.objectContaining({
              input: {
                id: workItemId,
                title: 'New title',
                descriptionWidget: { description: 'New description' },
              },
            }),
          );
        });
      });

      describe('when the description is cleared', () => {
        beforeEach(async () => {
          findWorkItemDescription().vm.$emit('update-draft', '');
          await saveEdits();
        });

        it('sends the empty description', () => {
          expect(mutationHandler).toHaveBeenCalledWith(
            expect.objectContaining({
              input: { id: workItemId, title: undefined, descriptionWidget: { description: '' } },
            }),
          );
        });
      });
    });

    describe('when description is unsuccessfully updated', () => {
      let clearDraftSpy;

      beforeEach(async () => {
        clearDraftSpy = jest.fn();
        const mutationHandler = jest.fn();
        createComponent({ mutationHandler });
        await mockApollo.resolveAll();
        findWorkItemDescription().vm.$emit('update-work-item', { clearDraft: clearDraftSpy });
        await mockApollo.rejectMutation(updateWorkItemMutation);
      });

      it('does not call clearDraft', () => {
        expect(clearDraftSpy).not.toHaveBeenCalled();
      });
    });

    describe('task list item toggling', () => {
      const taskListToggle = {
        checked: true,
        lineSource: '- [ ] todo 2',
        lineSourcepos: '2:1-2:15',
      };

      let revert;

      const emitTaskItemToggled = () =>
        findWorkItemDescription().vm.$emit('task-item-toggled', { ...taskListToggle, revert });

      const toggleTaskItem = async (mutationHandler) => {
        createComponent({ mutationHandler });
        await mockApollo.resolveAll();

        emitTaskItemToggled();
        await mockApollo.resolveMutation(updateWorkItemMutation);
      };

      beforeEach(() => {
        revert = jest.fn();
      });

      describe('when the mutation succeeds', () => {
        let mutationHandler;

        beforeEach(async () => {
          mutationHandler = jest.fn().mockReturnValue({
            data: {
              workItemUpdate: {
                workItem: workItemByIidQueryResponse.data.namespace.workItem,
                errors: [],
              },
            },
          });

          await toggleTaskItem(mutationHandler);
        });

        it('sends only the task list toggle in the mutation input', () => {
          expect(mutationHandler).toHaveBeenCalledWith({
            input: {
              id: 'gid://gitlab/WorkItem/1',
              descriptionWidget: { taskListToggle },
            },
          });
        });
      });

      describe('when the mutation reports a conflict', () => {
        const conflictMessage = 'Someone edited this issue at the same time you did.';

        beforeEach(async () => {
          await toggleTaskItem(
            jest.fn().mockReturnValue({
              data: {
                workItemUpdate: {
                  workItem: workItemByIidQueryResponse.data.namespace.workItem,
                  errors: [conflictMessage],
                },
              },
            }),
          );
        });

        it('shows an alert', () => {
          expect(findAlert().text()).toBe(conflictMessage);
        });

        it('does not revert the checkbox', () => {
          expect(revert).not.toHaveBeenCalled();
        });
      });

      describe('when the response has no work item to resync from', () => {
        beforeEach(async () => {
          await toggleTaskItem(
            jest.fn().mockReturnValue({
              data: {
                workItemUpdate: {
                  workItem: null,
                  errors: ['Description is too long (maximum is 1048576 characters)'],
                },
              },
            }),
          );
        });

        it('reverts the checkbox', () => {
          expect(revert).toHaveBeenCalled();
        });
      });
    });
  });

  describe('ancestors widget', () => {
    it('does not show ancestors widget by default', () => {
      createComponent();

      expect(findAncestors().exists()).toBe(false);
    });

    it('does not show ancestors widget if there is no parent', async () => {
      createComponent({ handler: () => workItemQueryResponseWithoutParent });

      await mockApollo.resolveAll();

      expect(findAncestors().exists()).toBe(false);
    });

    describe('when there is no parent', () => {
      beforeEach(async () => {
        createComponent({ handler: () => workItemQueryResponseWithoutParent });
        await mockApollo.resolveAll();
      });

      it('shows title in the header', () => {
        expect(findWorkItemType().classes()).toEqual(['@sm/panel:!gl-block', 'gl-w-full']);
      });
    });

    describe('`subepics` is unavailable', () => {
      it('does not show ancestors widget and shows title in the header', async () => {
        const epicWorkItem = workItemByIidResponseFactory({
          workItemType: epicType,
        });
        const epicHandler = () => epicWorkItem;

        createComponent({ provide: { hasSubepicsFeature: false }, handler: epicHandler });

        await mockApollo.resolveAll();

        expect(findAncestors().exists()).toBe(false);
        expect(findWorkItemType().classes()).toEqual(['@sm/panel:!gl-block', 'gl-w-full']);
      });
    });

    describe('`linked_items_epics` is unavailable', () => {
      it('does not show linked items widget', async () => {
        const epicWorkItem = workItemByIidResponseFactory({
          workItemType: epicType,
        });
        const epicHandler = () => epicWorkItem;

        createComponent({ provide: { hasLinkedItemsEpicsFeature: false }, handler: epicHandler });

        await mockApollo.resolveAll();

        expect(findWorkItemRelationships().exists()).toBe(false);
      });
    });

    describe('with parent', () => {
      beforeEach(async () => {
        const parentResponse = workItemByIidResponseFactory(mockParent);
        createComponent({ handler: () => parentResponse });

        await mockApollo.resolveAll();
      });

      it('shows ancestors widget if there is a parent', () => {
        expect(findAncestors().exists()).toBe(true);
      });

      it('does not show title in the header if a parent exists', () => {
        expect(findWorkItemType().classes()).toEqual(['@sm/panel:!gl-hidden', '!gl-mt-3']);
      });
    });

    describe('with inaccessible parent', () => {
      beforeEach(async () => {
        const parentResponse = workItemByIidResponseFactory({ parent: null, hasParent: true });
        createComponent({ handler: () => parentResponse });

        await mockApollo.resolveAll();
      });

      it('shows ancestors widget if there is a inaccessible parent', () => {
        expect(findAncestors().exists()).toBe(true);
      });

      it('does not show title in the header if a parent exists', () => {
        expect(findWorkItemType().classes()).toEqual(['@sm/panel:!gl-hidden', '!gl-mt-3']);
      });
    });
  });

  describe('when the work item query is unsuccessful', () => {
    describe('full view', () => {
      beforeEach(async () => {
        const errorHandler = jest.fn();
        createComponent({
          handler: errorHandler,
          scopedSlots: { widgets: '<div data-testid="widgets-slot" />' },
        });
        await mockApollo.rejectQuery(workItemByIidQuery);
        await mockApollo.resolveQuery(getAllowedWorkItemChildTypes);
        await mockApollo.resolveQuery(workspacePermissionsQuery);
        await mockApollo.resolveQuery(workItemLinkedItemsQuery);
      });

      it('does not show the work item detail wrapper', () => {
        expect(findDetailWrapper().exists()).toBe(false);
      });

      it('shows empty state with an error message', () => {
        expect(findEmptyState().exists()).toBe(true);
        expect(findEmptyState().props('description')).toBe(i18n.fetchError);
      });

      it('does not render work item UI elements', () => {
        expect(findWorkItemType().exists()).toBe(false);
        expect(findWorkItemTitle().exists()).toBe(false);
        expect(findCreatedUpdated().exists()).toBe(false);
        expect(findWorkItemActions().exists()).toBe(false);
        expect(findWorkItemTwoColumnViewContainer().exists()).toBe(false);
        expect(wrapper.findByTestId('widgets-slot').exists()).toBe(false);
      });

      it('does not render the attributes sidebar so the empty state spans the full width', () => {
        expect(findRightSidebar().exists()).toBe(false);
        expect(wrapper.findByTestId('detail-layout-sidebar').exists()).toBe(false);
        expect(findDetailLayoutContainer().classes()).not.toContain(
          'gl-detail-layout-container-has-sidebar',
        );
      });
    });
  });

  describe('when the work item has the widget', () => {
    beforeEach(async () => {
      createComponent();
      await mockApollo.resolveAll();
    });

    // The widget is registered with `defineAsyncComponent`, and its stub exposes no props under
    // Vue 3, so this asserts on rendering rather than on the props the parent passes.
    it('renders the resources widget', () => {
      expect(findLinkedResourcesWidget().exists()).toBe(true);
    });
  });

  describe('when the work item lacks the widget', () => {
    beforeEach(async () => {
      createComponent({
        handler: jest
          .fn()
          .mockResolvedValue(workItemByIidResponseFactory({ linkedResourcesWidgetPresent: false })),
      });
      await mockApollo.resolveAll();
    });

    it('does not render the resources widget', () => {
      expect(findLinkedResourcesWidget().exists()).toBe(false);
    });
  });

  it('calls the work item query', async () => {
    createComponent();
    await mockApollo.resolveAll();

    expect(successHandler).toHaveBeenCalledWith(
      expect.objectContaining({ fullPath: 'group/project', iid: '1' }),
    );
  });

  it('calls the work item query by workItemId', async () => {
    const workItemId = workItemQueryResponse.data.workItem.id;
    createComponent({ props: { workItemId } });
    await mockApollo.resolveQuery(workItemByIdQuery);
    await mockApollo.resolveQuery(getAllowedWorkItemChildTypes);
    await mockApollo.resolveQuery(workspacePermissionsQuery);
    await mockApollo.resolveQuery(workItemLinkedItemsQuery);

    expect(workItemByIdQueryHandler).toHaveBeenCalledWith(
      expect.objectContaining({ id: workItemId }),
    );
    expect(successHandler).not.toHaveBeenCalled();
  });

  describe('when there is no workItemIid and no workItemId', () => {
    beforeEach(async () => {
      createComponent({ props: { workItemIid: null, workItemId: null } });
      await nextTick();
    });

    it('skips calling the work item query', () => {
      expect(successHandler).not.toHaveBeenCalled();
    });
  });

  describe('hierarchy widget', () => {
    describe('when the hierarchy widget is not present', () => {
      beforeEach(async () => {
        const workItemWithoutHierarchy = workItemByIidResponseFactory({
          hierarchyWidgetPresent: false,
        });
        const handler = () => workItemWithoutHierarchy;
        createComponent({ handler });

        await mockApollo.resolveAll();
      });

      it('does not render children tree', () => {
        expect(findHierarchyTree().exists()).toBe(false);
      });
    });

    describe('work item has children', () => {
      const objectiveWorkItem = workItemByIidResponseFactory({
        workItemType: objectiveType,
        confidential: true,
      });
      const objectiveHandler = () => objectiveWorkItem;
      const objectiveNoChildrenHandler = () =>
        workItemByIidResponseFactory({
          workItemType: objectiveType,
          confidential: true,
          hasChildren: false,
        });

      const epicWorkItem = workItemByIidResponseFactory({
        workItemType: epicType,
      });
      const epicHandler = () => epicWorkItem;

      describe.each`
        type           | handler
        ${'Objective'} | ${objectiveHandler}
        ${'Epic'}      | ${epicHandler}
      `('when work item type is $type', ({ handler }) => {
        beforeEach(async () => {
          createComponent({ handler });
          await mockApollo.resolveAll();
        });

        it('renders children tree', () => {
          expect(findHierarchyTree().exists()).toBe(true);
        });
      });

      describe.each`
        context             | handler                       | result
        ${'no child items'} | ${objectiveNoChildrenHandler} | ${false}
        ${'child items'}    | ${objectiveHandler}           | ${true}
      `('when there are $context', ({ handler, result }) => {
        beforeEach(async () => {
          createComponent({ handler });
          await mockApollo.resolveAll();
        });

        it(`sets the prop \`hasChildren\` to ${result} for WorkItemActions`, () => {
          expect(findWorkItemActions().props('hasChildren')).toBe(result);
        });
      });

      describe.each`
        context              | notesWidgetPresent | result
        ${'notes widget'}    | ${true}            | ${true}
        ${'no notes widget'} | ${false}           | ${false}
      `('when there is $context', ({ notesWidgetPresent, result }) => {
        beforeEach(async () => {
          createComponent({
            handler: () => workItemByIidResponseFactory({ notesWidgetPresent }),
          });
          await mockApollo.resolveAll();
        });

        it(`sets the prop \`hasNotes\` to ${result} for WorkItemActions`, () => {
          expect(findWorkItemActions().props('hasNotes')).toBe(result);
        });
      });

      describe.each`
        context                      | notificationsWidgetPresent | result
        ${'notifications widget'}    | ${true}                    | ${true}
        ${'no notifications widget'} | ${false}                   | ${false}
      `('when there is $context', ({ notificationsWidgetPresent, result }) => {
        beforeEach(async () => {
          createComponent({
            handler: () => workItemByIidResponseFactory({ notificationsWidgetPresent }),
          });
          await mockApollo.resolveAll();
        });

        it(`renders the notifications widget: ${result}`, () => {
          expect(findNotificationsWidget().exists()).toBe(result);
        });
      });

      describe('when `select-child` is emitted', () => {
        let child;

        beforeEach(async () => {
          createComponent({ handler: objectiveHandler });
          await mockApollo.resolveAll();
          const event = {
            preventDefault: jest.fn(),
          };
          child = { id: 'childWorkItemId' };
          findHierarchyTree().vm.$emit('select-child', {
            event,
            child,
          });
          await nextTick();
        });

        it('opens the drawer with the child', () => {
          expect(findDetailPanel().props('activeItem')).toEqual(child);
        });
      });

      describe('when `select-child` is emitted twice for the same child', () => {
        beforeEach(async () => {
          createComponent({ handler: objectiveHandler });
          await mockApollo.resolveAll();
          const event = {
            preventDefault: jest.fn(),
          };
          const child = { id: 'childWorkItemId' };
          findHierarchyTree().vm.$emit('select-child', {
            event,
            child,
          });
          await nextTick();
          findHierarchyTree().vm.$emit('select-child', {
            event,
            child,
          });
          await nextTick();
        });

        it('closes the drawer', () => {
          expect(findDetailPanel().props('activeItem')).toEqual(null);
        });
      });

      it('closes the drawer after `select-child` is emitted with `null`', async () => {
        createComponent({ handler: objectiveHandler });
        await mockApollo.resolveAll();
        const event = {
          preventDefault: jest.fn(),
        };
        const child = { id: 'childWorkItemId' };
        findHierarchyTree().vm.$emit('select-child', {
          event,
          child,
        });
        await nextTick();

        expect(findDetailPanel().props('activeItem')).toEqual(child);

        findHierarchyTree().vm.$emit('select-child', {
          event,
          child: null,
        });
        await nextTick();

        expect(findDetailPanel().props('activeItem')).toEqual(null);
      });
    });
  });

  describe('relationship widget', () => {
    describe('when no linkedItems present', () => {
      beforeEach(async () => {
        const mockEmptyLinkedItems = workItemByIidResponseFactory({
          linkedItems: [],
        });
        const handler = () => mockEmptyLinkedItems;
        createComponent({ handler });
        await mockApollo.resolveAll();
      });

      it('does not render', () => {
        expect(findWorkItemRelationships().exists()).toBe(false);
      });
    });

    it('re-fetches workItem query after `WorkItemActions` emits `work-item-created` event', async () => {
      createComponent();

      await mockApollo.resolveAll();

      expect(successHandler).toHaveBeenCalledTimes(1);

      findWorkItemActions().vm.$emit('work-item-created');

      await mockApollo.resolveAll();

      expect(successHandler).toHaveBeenCalledTimes(2);
    });

    describe('work item has children', () => {
      const mockWorkItemLinkedItem = workItemByIidResponseFactory({
        linkedItems: mockBlockingLinkedItem,
      });
      const handler = () => mockWorkItemLinkedItem;

      describe('when work item has linked items', () => {
        beforeEach(async () => {
          createComponent({ handler });
          await mockApollo.resolveAll();
        });

        it('renders relationship widget', () => {
          expect(findWorkItemRelationships().exists()).toBe(true);
        });
      });

      describe('when `show-modal` is emitted', () => {
        let child;

        beforeEach(async () => {
          createComponent({
            handler,
          });
          await mockApollo.resolveAll();
          const event = {
            preventDefault: jest.fn(),
          };
          child = { id: 'childWorkItemId' };
          findWorkItemRelationships().vm.$emit('show-modal', {
            event,
            child,
          });
          await nextTick();
        });

        it('opens the drawer with the linked item', () => {
          expect(findDetailPanel().props('activeItem')).toEqual(child);
        });
      });

      // The widget uses activePanel to tell "the panel closed" from "another panel replaced it",
      // and only scrolls back to the item in the first case.
      it('passes the open panel down to the relationship widget', async () => {
        createComponent({ handler });
        await mockApollo.resolveAll();

        expect(findWorkItemRelationships().props('activePanel')).toBe(null);

        findWorkItemRelationships().vm.$emit('show-modal', {
          event: { preventDefault: jest.fn() },
          child: { id: 'childWorkItemId' },
        });
        await nextTick();

        expect(findWorkItemRelationships().props('activePanel')).toBe(WORK_ITEM_DETAIL_PANEL);
      });
    });
  });

  describe('notes widget', () => {
    it('renders notes by default', async () => {
      createComponent();
      await mockApollo.resolveAll();

      const { confidential } = workItemByIidQueryResponse.data.namespace.workItem;

      expect(findNotesWidget().exists()).toBe(true);
      expect(findNotesWidget().props('isWorkItemConfidential')).toBe(confidential);
      expect(findNotesWidget().props('canCreateNote')).toBeDefined();
    });

    describe('when the type has no assignees', () => {
      beforeEach(async () => {
        createComponent({
          handler: () => workItemByIidResponseFactory({ features: { assignees: null } }),
        });
        await mockApollo.resolveAll();
      });

      it('passes no assignees to the notes widget', () => {
        expect(findNotesWidget().props('assignees')).toEqual([]);
      });
    });

    describe('when the notes widget emits `duo-question-answered`', () => {
      beforeEach(async () => {
        createComponent();
        await mockApollo.resolveAll();
        findNotesWidget().vm.$emit('duo-question-answered');
      });

      it('emits `duo-question-answered`', () => {
        expect(wrapper.emitted('duo-question-answered')).toEqual([[]]);
      });
    });

    describe('comment templates', () => {
      const mockCommentTemplatePaths = [
        {
          text: 'Your comment templates',
          href: '/-/profile/comment_templates',
          __typename: 'CommentTemplatePathType',
        },
        {
          text: 'Project comment templates',
          href: '/gitlab-org/gitlab-test/-/comment_templates',
          __typename: 'CommentTemplatePathType',
        },
        {
          text: 'Group comment templates',
          href: '/groups/gitlab-org/-/comment_templates',
          __typename: 'CommentTemplatePathType',
        },
      ];

      it('passes fetched comment template paths to WorkItemNotes component', async () => {
        const commentTemplateQueryResponse = workItemByIidResponseFactory({
          commentTemplatesPaths: mockCommentTemplatePaths,
        });

        const commentTemplateHandler = () => commentTemplateQueryResponse;

        createComponent({ handler: commentTemplateHandler });
        await mockApollo.resolveAll();

        expect(findNotesWidget().props('newCommentTemplatePaths')).toEqual(
          mockCommentTemplatePaths,
        );
      });
    });
  });

  it('renders created/updated', async () => {
    createComponent();
    await mockApollo.resolveAll();

    expect(findCreatedUpdated().exists()).toBe(true);
  });

  describe('abuse category selector', () => {
    beforeEach(async () => {
      setWindowLocation('?work_item_id=2');
      createComponent();
      await mockApollo.resolveAll();
    });

    it('should not be visible by default', () => {
      expect(findWorkItemAbuseModal().exists()).toBe(false);
    });

    it('should be visible after the work item actions button emits `toggle-report-abuse-modal` event', async () => {
      findWorkItemActions().vm.$emit('toggle-report-abuse-modal', true);
      await nextTick();

      expect(findWorkItemAbuseModal().exists()).toBe(true);

      findWorkItemAbuseModal().vm.$emit('close-modal');
      await nextTick();

      expect(findWorkItemAbuseModal().exists()).toBe(false);
    });

    it('reports the posting user of a note instead of its author', async () => {
      findNotesWidget().vm.$emit('open-report-abuse', {
        url: 'note-url',
        author: { id: 'gid://gitlab/User/1' },
        postingUser: { id: 'gid://gitlab/User/99' },
      });
      await nextTick();

      expect(findWorkItemAbuseModal().props('reportedUserId')).toBe(99);
    });

    it('reports the author of a note without a posting user', async () => {
      findNotesWidget().vm.$emit('open-report-abuse', {
        url: 'note-url',
        author: { id: 'gid://gitlab/User/1' },
        postingUser: null,
      });
      await nextTick();

      expect(findWorkItemAbuseModal().props('reportedUserId')).toBe(1);
    });
  });

  describe('work item change type', () => {
    beforeEach(async () => {
      createComponent();
      await mockApollo.resolveAll();
    });

    it('should call work item query on type change', async () => {
      findWorkItemActions().vm.$emit('work-item-type-changed');
      await nextTick();

      expect(successHandler).toHaveBeenCalled();
    });
  });

  describe('todos widget', () => {
    beforeEach(async () => {
      isLoggedIn.mockReturnValue(false);
      createComponent();
      await mockApollo.resolveAll();
    });

    it('does not renders if not logged in', () => {
      expect(findTodosWidget().exists()).toBe(false);
    });
  });

  describe('design widget', () => {
    const file = new File(['foo'], 'foo.png', { type: 'image/png' });
    const fileList = [file];

    describe('when designs are not added and no versions exist', () => {
      describe('when valid file is dragged and the Add design button is in viewport', () => {
        beforeEach(async () => {
          createComponent();
          await mockApollo.resolveAll();
          const dragEvent = mockDragEvent({
            types: ['Files', 'image'],
            items: [{ type: 'image/png' }],
          });
          findRootNode().trigger('dragenter', dragEvent);
          findDesignUploadButtonObserver().vm.$emit('appear');
          await nextTick();
          findRootNode().trigger('dragover', dragEvent);
          findDesignUploadButtonObserver().vm.$emit('appear');
          await nextTick();
        });

        it('renders the design dropzone', () => {
          expect(findDesignDropzone().exists()).toBe(true);
        });
      });

      it('does not render the design dropzone if add design button is not in viewport', async () => {
        createComponent();
        await mockApollo.resolveAll();

        const dragEvent = mockDragEvent({
          types: ['Files', 'image'],
          items: [{ type: 'image/png' }],
        });

        wrapper.trigger('dragenter', dragEvent);
        findDesignUploadButtonObserver().vm.$emit('disappear');
        await nextTick();

        wrapper.trigger('dragover', dragEvent);
        findDesignUploadButtonObserver().vm.$emit('disappear');
        await nextTick();

        expect(findDesignDropzone().exists()).toBe(false);
      });

      describe('when invalid file is dragged', () => {
        beforeEach(async () => {
          createComponent();
          await mockApollo.resolveAll();
          const dragEvent = mockDragEvent({
            types: ['Files'],
            items: [{ type: 'text/plain' }],
          });
          wrapper.trigger('dragenter', dragEvent);
          await nextTick();
        });

        it('does not render the design dropzone', () => {
          expect(findDesignDropzone().exists()).toBe(false);
        });
      });
    });

    it('does not render if application has no router', async () => {
      createComponent({ router: false });
      await mockApollo.resolveAll();

      expect(findWorkItemDesigns().exists()).toBe(false);
    });

    it('renders if work item has design widget', async () => {
      createComponent();
      await mockApollo.resolveAll();

      expect(findWorkItemDesigns().exists()).toBe(true);
      expect(findDesignUploadButton().exists()).toBe(true);
    });

    it('renders if within a drawer', async () => {
      createComponent({ props: { isDetailPanel: true } });
      await mockApollo.resolveAll();

      expect(findWorkItemDesigns().exists()).toBe(true);
    });

    it('does not render upload design button if user does not have permission to upload', async () => {
      createComponent({ workspacePermissionsHandler: workspacePermissionsNotAllowedHandler });
      await mockApollo.resolveAll();

      expect(findDesignUploadButton().exists()).toBe(false);
    });

    it('does not call permisisons query for a group work item', async () => {
      createComponent({
        provide: { isGroup: true },
        workspacePermissionsHandler: workspacePermissionsAllowedHandler,
      });
      await mockApollo.resolveQuery(workItemByIidQuery);
      await mockApollo.resolveQuery(getAllowedWorkItemChildTypes);
      await mockApollo.resolveQuery(workItemLinkedItemsQuery);

      expect(workspacePermissionsAllowedHandler).not.toHaveBeenCalled();
    });

    it('uploads a design', async () => {
      createComponent();
      await mockApollo.resolveAll();

      expect(findWorkItemDesigns().exists()).toBe(true);

      findDesignUploadButton().vm.$emit('upload', fileList);
      await nextTick();
      await mockApollo.resolveMutation(uploadDesignMutation);

      expect(uploadSuccessDesignMutationHandler).toHaveBeenCalled();
    });

    describe('when upload is skipped', () => {
      beforeEach(async () => {
        createComponent({ uploadDesignMutationHandler: uploadSkippedDesignMutationHandler });
        await mockApollo.resolveAll();

        findDesignUploadButton().vm.$emit('upload', fileList);
        await nextTick();
        await mockApollo.resolveMutation(uploadDesignMutation);
      });

      it('shows the skipped upload error', () => {
        expect(uploadSkippedDesignMutationHandler).toHaveBeenCalled();
        expect(findWorkItemDesigns().props('uploadError')).toContain('Upload skipped.');
      });
    });

    it('dismisses the error after an upload fails', async () => {
      createComponent({ uploadDesignMutationHandler: uploadErrorDesignMutationHandler });
      await mockApollo.resolveAll();

      findDesignUploadButton().vm.$emit('upload', fileList);
      await nextTick();
      await mockApollo.resolveMutation(uploadDesignMutation);

      expect(uploadErrorDesignMutationHandler).toHaveBeenCalled();
      expect(findWorkItemDesigns().props('uploadError')).toBe(
        'Error uploading a new design. Please try again.',
      );

      findWorkItemDesigns().vm.$emit('dismiss-error');
      await nextTick();
      expect(findWorkItemDesigns().props('uploadError')).toBe(null);
    });
  });

  describe('canPasteDesign', () => {
    it('sets `canPasteDesign` to true on work item notes focus event', async () => {
      createComponent();
      await mockApollo.resolveAll();

      expect(findWorkItemDesigns().props('canPasteDesign')).toBe(true);

      findNotesWidget().vm.$emit('focus');
      await nextTick();

      expect(findWorkItemDesigns().props('canPasteDesign')).toBe(false);
    });

    it('sets `canPasteDesign` to false on work item notes blur event', async () => {
      createComponent();
      await mockApollo.resolveAll();

      findNotesWidget().vm.$emit('focus');
      await nextTick();

      expect(findWorkItemDesigns().props('canPasteDesign')).toBe(false);

      findNotesWidget().vm.$emit('blur');
      await nextTick();

      expect(findWorkItemDesigns().props('canPasteDesign')).toBe(true);
    });
  });

  describe('widgets slot', () => {
    it('provides workItem data through the widgets scoped slot', async () => {
      let slotProps;
      createComponent({
        scopedSlots: {
          widgets(props) {
            slotProps = props;
            return h('div');
          },
        },
      });
      await mockApollo.resolveAll();

      expect(slotProps).toBeDefined();
      expect(slotProps.workItem.id).toBe('gid://gitlab/WorkItem/1');
    });
  });

  describe('work item dev widget create split button', () => {
    const developmentWidgetHandler = () =>
      workItemByIidResponseFactory({
        canUpdate: true,
        canDelete: true,
        developmentWidgetPresent: true,
      });

    it('should not show the button by default', async () => {
      createComponent();
      await mockApollo.resolveAll();

      expect(findCreateMergeRequestSplitButton().exists()).toBe(false);
    });

    it('requests can_create_branch once and passes the result to both children', async () => {
      createComponent({ handler: developmentWidgetHandler });
      await mockApollo.resolveAll();
      await waitForPromises();

      expect(axiosMock.history.get).toHaveLength(1);
      expect(findCreateMergeRequestSplitButton().props()).toMatchObject({
        canCreateBranch: true,
        canCreateBranchLoading: false,
        suggestedBranchName: '1-suggested-branch',
      });
      expect(wrapper.findComponent(WorkItemDevelopment).props()).toMatchObject({
        canCreateBranch: true,
        suggestedBranchName: '1-suggested-branch',
      });
    });

    describe('when the can_create_branch request fails', () => {
      beforeEach(async () => {
        axiosMock.reset();
        axiosMock.onGet('/group/project/-/issues/1/can_create_branch').networkError();
        createComponent({ handler: developmentWidgetHandler });
        await mockApollo.resolveAll();
        await waitForPromises();
      });

      it('stops loading without branch permission', () => {
        expect(findCreateMergeRequestSplitButton().props()).toMatchObject({
          canCreateBranch: false,
          canCreateBranchLoading: false,
        });
      });
    });

    it('ignores a can_create_branch response for a previous work item', async () => {
      let resolveFirstRequest;
      axiosMock.reset();
      axiosMock.onGet('/group/project/-/issues/1/can_create_branch').reply(
        () =>
          new Promise((resolve) => {
            resolveFirstRequest = () =>
              resolve([
                HTTP_STATUS_OK,
                { can_create_branch: true, suggested_branch_name: '1-suggested-branch' },
              ]);
          }),
      );
      axiosMock.onGet('/group/project/-/issues/2/can_create_branch').reply(HTTP_STATUS_OK, {
        can_create_branch: true,
        suggested_branch_name: '2-suggested-branch',
      });

      createComponent({ handler: developmentWidgetHandler });
      await mockApollo.resolveAll();
      await wrapper.setProps({ workItemIid: '2' });
      await mockApollo.resolveAll();
      await waitForPromises();

      resolveFirstRequest();
      await waitForPromises();

      expect(axiosMock.history.get).toHaveLength(2);
      expect(findCreateMergeRequestSplitButton().props('suggestedBranchName')).toBe(
        '2-suggested-branch',
      );
    });

    describe('when the work item becomes confidential', () => {
      useRealDate();

      it('keeps the branch permission while it fetches a new suggested branch name', async () => {
        let resolveSecondRequest;
        const handler = jest
          .fn()
          .mockReturnValueOnce(developmentWidgetHandler())
          .mockReturnValue(
            workItemByIidResponseFactory({
              canUpdate: true,
              canDelete: true,
              developmentWidgetPresent: true,
              confidential: true,
            }),
          );
        createComponent({ handler });
        await mockApollo.resolveAll();
        await waitForPromises();

        axiosMock.resetHandlers();
        axiosMock.onGet('/group/project/-/issues/1/can_create_branch').reply(
          () =>
            new Promise((resolve) => {
              resolveSecondRequest = () =>
                resolve([
                  HTTP_STATUS_OK,
                  { can_create_branch: true, suggested_branch_name: '1-confidential-issue' },
                ]);
            }),
        );
        document.dispatchEvent(new CustomEvent('actioncable:reconnected'));
        await mockApollo.resolveAll();
        await waitForPromises();

        expect(findCreateMergeRequestSplitButton().props('canCreateBranch')).toBe(true);

        resolveSecondRequest();
        await waitForPromises();

        expect(axiosMock.history.get).toHaveLength(2);
        expect(findCreateMergeRequestSplitButton().props('suggestedBranchName')).toBe(
          '1-confidential-issue',
        );
      });
    });

    describe('when the work item is closed', () => {
      beforeEach(async () => {
        createComponent({
          handler: () =>
            workItemByIidResponseFactory({
              canUpdate: true,
              canDelete: true,
              developmentWidgetPresent: true,
              state: STATE_CLOSED,
            }),
        });
        await mockApollo.resolveAll();
      });

      it('should not show the button', () => {
        expect(findCreateMergeRequestSplitButton().exists()).toBe(false);
        expect(axiosMock.history.get).toHaveLength(0);
      });
    });
  });

  describe('work item attributes wrapper', () => {
    beforeEach(async () => {
      createComponent();
      await mockApollo.resolveAll();
    });

    it('renders the work item attributes wrapper', () => {
      expect(findWorkItemAttributesWrapper().exists()).toBe(true);
    });

    describe('when it emits an `error` event', () => {
      let updateError;

      beforeEach(async () => {
        updateError = 'Failed to update';
        findWorkItemAttributesWrapper().vm.$emit('error', updateError);
        await waitForPromises();
      });

      it('shows an error message', () => {
        expect(findAlert().text()).toBe(updateError);
      });
    });
  });

  describe('work item two column view', () => {
    beforeEach(async () => {
      createComponent();
      await mockApollo.resolveAll();
    });

    it('renders the work item sticky header component', () => {
      expect(findStickyHeader().exists()).toBe(true);
    });

    it('has the right sidebar', () => {
      expect(findRightSidebar().exists()).toBe(true);
    });
  });

  describe('work item sticky header', () => {
    beforeEach(async () => {
      createComponent();
      await mockApollo.resolveAll();
    });

    it('sticky header is visible by default', () => {
      expect(findStickyHeader().exists()).toBe(true);
    });

    it('sticky header is visible in drawer view', async () => {
      createComponent({ props: { isDetailPanel: true } });
      await mockApollo.resolveAll();

      expect(findStickyHeader().exists()).toBe(true);
    });
    describe('when content is passed for the sticky header', () => {
      beforeEach(async () => {
        createComponent({
          scopedSlots: {
            'sticky-header-append': '<span data-testid="sticky-header-extra">Extra</span>',
          },
        });
        await mockApollo.resolveAll();
      });

      it('renders it inside the sticky header', () => {
        expect(findStickyHeader().find('[data-testid="sticky-header-extra"]').exists()).toBe(true);
      });
    });
  });

  describe('edit button for work item title and description', () => {
    describe('with permissions to update', () => {
      beforeEach(async () => {
        createComponent();
        await mockApollo.resolveAll();
      });

      it('shows the edit button', () => {
        expect(findEditButton().exists()).toBe(true);
        expect(findEditButton().attributes('title')).toContain('Edit title and description');
      });

      it('renders the work item title with edit component', () => {
        expect(findWorkItemTitle().exists()).toBe(true);
        expect(findWorkItemTitle().props('isEditing')).toBe(false);
      });

      it('work item description is not shown in edit mode by default', () => {
        expect(findWorkItemDescription().props('editMode')).toBe(false);
      });

      describe('when edit is clicked', () => {
        beforeEach(async () => {
          findEditButton().vm.$emit('click');
          await nextTick();
        });

        it('work item title component shows in edit mode', () => {
          expect(findWorkItemTitle().props('isEditing')).toBe(true);
        });

        it('work item description component shows in edit mode', () => {
          expect(findWorkItemDescription().props('editMode')).toBe(true);
        });
      });
    });

    describe('without permissions', () => {
      describe('when user does not have the permissions for it', () => {
        beforeEach(async () => {
          createComponent({ handler: successHandlerWithNoPermissions });
          await mockApollo.resolveAll();
        });

        it('does not show edit button', () => {
          expect(findEditButton().exists()).toBe(false);
        });
      });
    });
  });

  describe('calculates correct isGroup prop for attributes wrapper', () => {
    describe('when `isGroup` is provided', () => {
      beforeEach(async () => {
        createComponent({ provide: { isGroup: true } });
        await mockApollo.resolveQuery(workItemByIidQuery);
        await mockApollo.resolveQuery(getAllowedWorkItemChildTypes);
        await mockApollo.resolveQuery(workItemLinkedItemsQuery);
      });

      it('equal to isGroup injection', () => {
        expect(findWorkItemAttributesWrapper().props('isGroup')).toBe(true);
      });
    });
  });

  describe('more-actions-prepend slot', () => {
    const closeDropdown = jest.fn();
    const focusToggle = jest.fn();
    const slotSpy = jest.fn().mockReturnValue('Slot content');
    const WorkItemActionsWithSlot = {
      props: ['fullPath'],
      template: `<div><slot name="more-actions-prepend" :close-dropdown="closeDropdown" :focus-toggle="focusToggle" /></div>`,
      data: () => ({ closeDropdown, focusToggle }),
    };

    it('forwards the slot to `WorkItemActions` with the work item context', async () => {
      createComponent({
        scopedSlots: { 'more-actions-prepend': slotSpy },
        stubs: { WorkItemActions: WorkItemActionsWithSlot },
      });
      await mockApollo.resolveAll();

      expect(slotSpy).toHaveBeenCalledWith(
        expect.objectContaining({
          workItem: expect.objectContaining({ id: expect.any(String) }),
          canUpdate: expect.any(Boolean),
          editMode: false,
          closeDropdown,
          focusToggle,
          onError: expect.any(Function),
        }),
      );
    });

    describe('when none is given', () => {
      beforeEach(async () => {
        createComponent({ stubs: { WorkItemActions: WorkItemActionsWithSlot } });
        await mockApollo.resolveAll();
      });

      it('passes no slot to `WorkItemActions`', () => {
        expect(findWorkItemActions().text()).toBe('');
      });
    });
  });

  describe('work item parent id', () => {
    const parentId = 'gid://gitlab/Issue/1';

    it('passes the `parentWorkItemId` value down to the `WorkItemActions` component', async () => {
      createComponent();
      await mockApollo.resolveAll();

      expect(findWorkItemActions().props('parentId')).toBe(parentId);
    });

    it('passes the `parentWorkItemId` value down to the `WorkItemNotes` component', async () => {
      createComponent();
      await mockApollo.resolveAll();

      expect(findNotesWidget().props('parentId')).toBe(parentId);
    });
  });

  describe('displays flash message when resolves a discussion', () => {
    describe('when it resolves one discussion', () => {
      beforeEach(async () => {
        setWindowLocation('?resolves_discussion=1');

        createComponent();
        await mockApollo.resolveAll();
      });

      it('shows the message', () => {
        expect(findWorkItemDetailInfo().text()).toBe('Resolved 1 discussion.');
      });
    });

    describe('when it resolves all discussions', () => {
      beforeEach(async () => {
        setWindowLocation('?resolves_discussion=all');

        createComponent();
        await mockApollo.resolveAll();
      });

      it('shows the message', () => {
        expect(findWorkItemDetailInfo().text()).toBe('Resolved all discussions.');
      });
    });
  });

  describe('shows sidebar based on view options', () => {
    describe('when sidebar is shown based on view options', () => {
      beforeEach(async () => {
        localStorage.setItem('work_item_show_sidebar', 'true');
        createComponent();
        await mockApollo.resolveAll();
      });

      it('shows the sidebar', () => {
        expect(findDetailLayout().props('showSidebar')).toBe(true);
        expect(findDetailLayoutContainer().classes()).not.toContain(
          'gl-detail-layout-sidebar-collapsed',
        );
      });
    });

    describe('when sidebar is hidden based on view options', () => {
      beforeEach(async () => {
        localStorage.setItem('work_item_show_sidebar', 'false');
        createComponent();
        await mockApollo.resolveAll();
      });

      it('collapses the sidebar', () => {
        expect(findDetailLayout().props('showSidebar')).toBe(false);
        expect(findDetailLayoutContainer().classes()).toContain(
          'gl-detail-layout-sidebar-collapsed',
        );
        expect(findRightSidebar().exists()).toBe(true);
      });
    });

    it('starts with the stored hidden sidebar, before the work item loads', () => {
      localStorage.setItem('work_item_show_sidebar', 'false');
      createComponent();

      expect(findDetailLayout().props()).toMatchObject({ loading: true, showSidebar: false });
      expect(findWorkItemLoading().props('sidebar')).toBe(false);
    });

    it('adds the layout sidebar toggle, hidden while the sidebar stacks', async () => {
      createComponent();
      await mockApollo.resolveAll();
      expect(findDetailLayout().props()).toMatchObject({
        sidebarToggle: true,
        keepSidebarWhenStacked: true,
      });
    });

    describe('when the layout toggle is used', () => {
      beforeEach(async () => {
        localStorage.setItem('work_item_show_sidebar', 'false');
        createComponent();
        await mockApollo.resolveAll();
        findDetailLayout().vm.$emit('toggle-sidebar', true);
        await nextTick();
      });

      it('shows the sidebar', () => {
        expect(findDetailLayout().props('showSidebar')).toBe(true);
        expect(findDetailLayoutContainer().classes()).not.toContain(
          'gl-detail-layout-sidebar-collapsed',
        );
      });
    });
  });

  describe('tracking', () => {
    const { bindInternalEventDocument } = useMockInternalEventsTracking();

    beforeEach(async () => {
      createComponent();
      await mockApollo.resolveAll();
    });

    describe('sidebar visibility tracking', () => {
      it('tracks after the sidebar is toggled', async () => {
        const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

        findDetailLayout().vm.$emit('toggle-sidebar', false);
        await nextTick();

        expect(trackEventSpy).toHaveBeenCalledWith(
          'change_work_item_sidebar_visibility',
          {
            label: 'false',
          },
          undefined,
        );

        findDetailLayout().vm.$emit('toggle-sidebar', true);
        await nextTick();

        expect(trackEventSpy).toHaveBeenCalledWith(
          'change_work_item_sidebar_visibility',
          {
            label: 'true',
          },
          undefined,
        );
      });
    });

    describe('description truncation tracking', () => {
      it('tracks after the truncation setting is toggled', async () => {
        const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

        findWorkItemActions().vm.$emit('toggle-truncation-enabled');
        await nextTick();

        expect(trackEventSpy).toHaveBeenCalledWith(
          'change_work_item_description_truncation',
          {
            label: 'false',
          },
          undefined,
        );

        findWorkItemActions().vm.$emit('toggle-truncation-enabled');
        await nextTick();

        expect(trackEventSpy).toHaveBeenCalledWith(
          'change_work_item_description_truncation',
          {
            label: 'true',
          },
          undefined,
        );
      });
    });
  });

  describe('when websocket is reconnecting', () => {
    useRealDate();

    it('refetches work item after `actioncable:reconnected` event is emitted', async () => {
      createComponent();
      await mockApollo.resolveAll();

      expect(successHandler).toHaveBeenCalledTimes(1);

      document.dispatchEvent(new CustomEvent('actioncable:reconnected'));
      await mockApollo.resolveAll();

      expect(successHandler).toHaveBeenCalledTimes(2);
    });

    it('does not refetch work item if less than 5 minutes have passed since last fetch', async () => {
      createComponent({ lastRealtimeUpdatedAt: new Date() });
      await mockApollo.resolveAll();

      expect(successHandler).toHaveBeenCalledTimes(1);

      document.dispatchEvent(new CustomEvent('actioncable:reconnected'));
      await waitForPromises();

      expect(successHandler).toHaveBeenCalledTimes(1);
    });

    describe('with the issuable cache config', () => {
      // Notes are fetched by their own query and stored under the work item's `features`,
      // which the work item query also selects (without `discussions`).
      const notesVariables = { fullPath: 'group/project', iid: '1' };
      const { namespace } = workItemByIidQueryResponse.data;
      const { workItem } = namespace;
      const notesWorkItem = mockWorkItemNotesByIidResponse.data.namespace.workItem;
      const toIds = (discussions) => discussions.nodes.map((discussion) => discussion.id);
      const discussionIds = toIds(notesWorkItem.features.notes.discussions);
      let handler;
      const readDiscussionIds = () => {
        const data = mockApollo.client.readQuery({
          query: workItemNotesByIidQuery,
          variables: notesVariables,
        });
        return data && toIds(data.namespace.workItem.features.notes.discussions);
      };

      beforeEach(async () => {
        // The refetch returns newer data, as it does for a tab that has been open for a while
        handler = jest
          .fn()
          .mockReturnValueOnce(workItemByIidResponseFactory({ features: {} }))
          .mockReturnValue(
            workItemByIidResponseFactory({ features: {}, updatedAt: '2023-01-01T13:00:00Z' }),
          );
        createComponent({ handler, cacheOptions: issuableCacheOptions });
        await mockApollo.resolveAll();

        mockApollo.client.writeQuery({
          query: workItemNotesByIidQuery,
          variables: notesVariables,
          data: {
            namespace: {
              ...namespace,
              workItem: {
                ...notesWorkItem,
                id: workItem.id,
                iid: workItem.iid,
                namespace: workItem.namespace,
              },
            },
          },
        });
      });

      it('keeps the discussions stored by the notes query after refetching the work item', async () => {
        expect(readDiscussionIds()).toEqual(discussionIds);

        document.dispatchEvent(new CustomEvent('actioncable:reconnected'));
        await mockApollo.resolveAll();

        expect(handler).toHaveBeenCalledTimes(2);
        expect(readDiscussionIds()).toEqual(discussionIds);
      });
    });
  });

  describe('when refetching work item fails', () => {
    beforeEach(async () => {
      createComponent();
      await mockApollo.resolveAll();

      // refetch triggers a new query through the mock link, creating a pending operation
      // we then reject it to simulate a network error
      // unfortunately, calling refetch this way here is the only way to prevent Jest spec from failing
      // if we try refetching via user action, we cannot handle refetch Apollo error properly
      wrapper.vm.$apollo.queries.workItem.refetch().catch(() => {});
      await mockApollo.rejectQuery(workItemByIidQuery, new Error('Refetch failed'));
    });

    it('renders refetch alert', () => {
      expect(findRefetchAlert().exists()).toBe(true); // Just to ensure the test runs without errors
    });

    it('applies correct classes to refetch alert', () => {
      expect(findRefetchAlert().classes()).toEqual([
        'flash-container',
        'flash-container-page',
        'sticky',
      ]);
    });

    describe('when the refetch alert is dismissed', () => {
      beforeEach(async () => {
        findRefetchAlert().findComponent(GlAlert).vm.$emit('dismiss');
        await nextTick();
      });

      it('hides refetch alert', () => {
        expect(findRefetchAlert().exists()).toBe(false);
      });
    });

    it('hides refetch alert on successful refetch', async () => {
      successHandler.mockReturnValueOnce(workItemByIidQueryResponse);
      findRefetchAlert().findComponent(GlAlert).vm.$emit('primary-action');
      await mockApollo.resolveAll();

      expect(findRefetchAlert().exists()).toBe(false);
    });
  });

  it('applied correct classes to refetch error banner in the drawer', async () => {
    createComponent({ props: { isDetailPanel: true } });
    await mockApollo.resolveAll();

    // refetch triggers a new query through the mock link, creating a pending operation
    // we then reject it to simulate a network error
    // unfortunately, calling refetch this way here is the only way to prevent Jest spec from failing
    // if we try refetching via user action, we cannot handle refetch Apollo error properly
    wrapper.vm.$apollo.queries.workItem.refetch().catch(() => {});
    await mockApollo.rejectQuery(workItemByIidQuery, new Error('Refetch failed'));

    expect(findRefetchAlert().classes()).toEqual(['gl-sticky', 'gl-top-0']);
  });

  describe.each([true, false])('when archived is %s', (archived) => {
    const mockResponse = workItemByIidResponseFactory({ archived });
    const mockHandler = () => mockResponse;

    it('passes correct props', async () => {
      createComponent({ handler: mockHandler });
      await mockApollo.resolveAll();

      expect(findStickyHeader().props('archived')).toBe(archived);
    });
  });

  describe('Enables edit mode based on `edit` query parameter', () => {
    describe('when edit=true query parameter is present', () => {
      beforeEach(async () => {
        setWindowLocation('?edit=true');
        createComponent();
        await mockApollo.resolveAll();
      });

      it('enables edit mode', () => {
        expect(findWorkItemDescription().props('editMode')).toBe(true);
      });
    });

    describe('when edit query parameter is false', () => {
      beforeEach(async () => {
        setWindowLocation('?edit=false');
        createComponent();
        await mockApollo.resolveAll();
      });

      it('does not enable edit mode', () => {
        expect(findWorkItemDescription().props('editMode')).toBe(false);
      });
    });

    describe('when edit query parameter is not present', () => {
      beforeEach(async () => {
        createComponent();
        await mockApollo.resolveAll();
      });

      it('does not enable edit mode', () => {
        expect(findWorkItemDescription().props('editMode')).toBe(false);
      });
    });
  });
});
