import { GlKeysetPagination } from '@gitlab/ui';
import { defaultDataIdFromObject } from '@apollo/client/core';
import VueApollo from 'vue-apollo';

import Vue, { nextTick } from 'vue';
import RequirementItem from 'ee/requirements/components/requirement_item.vue';
import RequirementStatusBadge from 'ee/requirements/components/requirement_status_badge.vue';
import RequirementsEmptyState from 'ee/requirements/components/requirements_empty_state.vue';
import RequirementsLoading from 'ee/requirements/components/requirements_loading.vue';
import RequirementsRoot from 'ee/requirements/components/requirements_root.vue';
import RequirementForm from 'ee/requirements/components/requirement_form.vue';
import RequirementsTabs from 'ee/requirements/components/requirements_tabs.vue';

import { filterState, STATE_FAILED } from 'ee/requirements/constants';
import exportRequirement from 'ee/requirements/queries/export_requirements.mutation.graphql';

import projectRequirements from 'ee/requirements/queries/project_requirements.query.graphql';
import projectRequirementsCount from 'ee/requirements/queries/project_requirements_count.query.graphql';
import updateRequirement from 'ee/requirements/queries/update_requirement.mutation.graphql';
import createMockApollo from 'helpers/mock_apollo_helper';

import ExportRequirementsModal from 'ee/requirements/components/export_requirements_modal.vue';

import { TEST_HOST } from 'helpers/test_constants';
import { mockTracking, unmockTracking } from 'helpers/tracking_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import { queryToObject } from '~/lib/utils/url_utility';
import createWorkItemMutation from '~/work_items/graphql/create_work_item.mutation.graphql';
import namespaceWorkItemTypesQuery from '~/work_items/graphql/namespace_work_item_types.query.graphql';
import {
  FILTERED_SEARCH_TERM,
  TOKEN_TYPE_AUTHOR,
  TOKEN_TYPE_STATUS,
} from '~/vue_shared/components/filtered_search_bar/constants';
import FilteredSearchBarRoot from '~/vue_shared/components/filtered_search_bar/filtered_search_bar_root.vue';

import {
  mockRequirementsOpen,
  mockRequirementsCount,
  mockPageInfo,
  mockFilters,
  mockAuthorToken,
  mockStatusToken,
  mockInitialRequirementCounts,
  mockProjectRequirementCounts,
  mockProjectRequirements,
  mockUpdateRequirementTitle,
  mockProjectRequirementPassed,
  mockExportRequirement,
  mockCreateRequirement,
  mockWorkItemTypes,
} from '../mock_data';

jest.mock('~/alert');
jest.mock('~/issuable/list/constants', () => ({
  DEFAULT_PAGE_SIZE: 2,
}));

const showToast = jest.fn();

const defaultProps = {
  projectPath: 'gitlab-org/gitlab-shell',
  initialFilterBy: filterState.opened,
  initialRequirementsCount: mockRequirementsCount,
  emptyStatePath: '/assets/illustrations/empty-state/requirements.svg',
  canCreateRequirement: true,
  importCsvPath: '/gitlab-org/gitlab-shell/-/requirements/import_csv',
  currentUserEmail: 'admin@example.com',
};

let wrapper;
let requestHandlers;

const buildHandlers = ({ nodes, opened = 1, archived = 0, pageInfo } = {}) => {
  let mockProjectRequirementsData = { ...mockProjectRequirements };
  if (nodes) {
    mockProjectRequirementsData = {
      ...mockProjectRequirements,
      ...{
        data: {
          project: {
            requirements: {
              nodes,
            },
          },
        },
      },
    };
  }

  if (pageInfo) {
    mockProjectRequirements.data.project.requirements.pageInfo = pageInfo;
  }

  mockProjectRequirementCounts.data.project.requirementStatesCount.opened = opened;
  mockProjectRequirementCounts.data.project.requirementStatesCount.archived = archived;

  return {
    projectRequirements: jest.fn().mockResolvedValue(mockProjectRequirementsData),
    projectRequirementsCount: jest.fn().mockResolvedValue(mockProjectRequirementCounts),
    createWorkItem: jest.fn().mockResolvedValue(mockCreateRequirement),
    namespaceWorkItemTypes: jest.fn().mockResolvedValue(mockWorkItemTypes),
    updateRequirement: jest.fn().mockResolvedValue(mockUpdateRequirementTitle),
    exportRequirement: jest.fn().mockResolvedValue(mockExportRequirement),
  };
};

const createMockApolloProvider = (handlers) => {
  Vue.use(VueApollo);

  requestHandlers = handlers;

  return createMockApollo(
    [
      [projectRequirements, handlers.projectRequirements],
      [projectRequirementsCount, handlers.projectRequirementsCount],
      [createWorkItemMutation, handlers.createWorkItem],
      [namespaceWorkItemTypesQuery, handlers.namespaceWorkItemTypes],
      [updateRequirement, handlers.updateRequirement],
      [exportRequirement, handlers.exportRequirement],
    ],
    {},
    {
      dataIdFromObject: (object) =>
        // eslint-disable-next-line no-underscore-dangle
        object.__typename === 'Requirement' ? object.iid : defaultDataIdFromObject(object),
    },
  );
};

const createComponentWithApollo = ({ props = {}, handlers = buildHandlers() } = {}) => {
  wrapper = shallowMountExtended(RequirementsRoot, {
    apolloProvider: createMockApolloProvider(handlers),
    propsData: {
      ...defaultProps,
      initialRequirementsCount: mockInitialRequirementCounts,
      ...props,
    },
    mocks: {
      $toast: {
        show: showToast,
      },
    },
    stubs: {
      RequirementItem,
      RequirementStatusBadge,
    },
  });
};

describe('RequirementsRoot', () => {
  let trackingSpy;

  const findRequirementEditForm = () => wrapper.findComponentByTestId('edit-form');
  const findRequirementsList = () => wrapper.findByTestId('requirements-list');
  const findExportRequirementsModal = () => wrapper.findComponent(ExportRequirementsModal);
  const findRequirementsTabs = () => wrapper.findComponent(RequirementsTabs);
  const findRequirementsEmptyState = () => wrapper.findComponent(RequirementsEmptyState);
  const findGlKeysetPagination = () => wrapper.findComponent(GlKeysetPagination);
  const findFilteredSearchBarRoot = () => wrapper.findComponent(FilteredSearchBarRoot);
  const findRequirementForm = () => wrapper.findComponent(RequirementForm);

  beforeEach(() => {
    createComponentWithApollo();
    trackingSpy = mockTracking('_category_', wrapper.element, jest.spyOn);
    trackingSpy.mockImplementation(() => {});
  });

  afterEach(() => {
    unmockTracking();
  });

  describe('computed', () => {
    describe('requirementsListEmpty', () => {
      it('does not show requirement list while loading', () => {
        createComponentWithApollo();
        expect(findRequirementsList().exists()).toBe(false);
      });

      it('does not show empty requirement list', async () => {
        createComponentWithApollo({ handlers: buildHandlers({ nodes: [] }) });
        await waitForPromises();

        expect(findRequirementsList().exists()).toBe(false);
      });

      describe('when filterBy value is 0', () => {
        beforeEach(async () => {
          createComponentWithApollo({
            props: {
              initialFilterBy: filterState.opened,
            },
            handlers: buildHandlers({ nodes: [], opened: 0 }),
          });
          await waitForPromises();
        });

        it('does not show', () => {
          expect(findRequirementsList().exists()).toBe(false);
        });
      });
    });

    describe('totalRequirementsForCurrentTab', () => {
      it('displays total requirements for current tab', async () => {
        createComponentWithApollo({
          props: {
            initialFilterBy: filterState.opened,
          },
          handlers: buildHandlers({ opened: mockRequirementsCount.OPENED }),
        });

        await waitForPromises();

        expect(findExportRequirementsModal().props('requirementCount')).toBe(
          mockRequirementsCount.OPENED,
        );
      });
    });

    describe('showEmptyState', () => {
      describe('when create form is visible', () => {
        beforeEach(() => {
          findRequirementsTabs().vm.$emit('click-new-requirement');
        });

        it('does not show empty state', () => {
          expect(findRequirementsEmptyState().exists()).toBe(false);
        });
      });
    });

    describe('Pagination', () => {
      it('renders pagination for multiple pages', async () => {
        createComponentWithApollo({
          handlers: buildHandlers({ pageInfo: mockPageInfo }),
        });

        await waitForPromises();
        expect(findGlKeysetPagination().exists()).toBe(true);
      });

      it('does not display pagination for one page', () => {
        createComponentWithApollo({
          handlers: buildHandlers({
            nodes: mockProjectRequirements.data.project.requirements.nodes[0],
            pageInfo: mockPageInfo,
            opened: 1,
            archived: mockRequirementsCount.ARCHIVED,
          }),
        });

        expect(findGlKeysetPagination().exists()).toBe(false);
      });

      it.each`
        hasPreviousPage | hasNextPage | isVisible
        ${true}         | ${false}    | ${true}
        ${false}        | ${true}     | ${true}
        ${false}        | ${false}    | ${false}
        ${false}        | ${false}    | ${false}
        ${false}        | ${false}    | ${false}
        ${true}         | ${true}     | ${true}
      `(
        'renders next previous pagination buttons on condition',
        async ({ hasPreviousPage, hasNextPage, isVisible }) => {
          createComponentWithApollo({
            handlers: buildHandlers({
              pageInfo: {
                ...mockPageInfo,
                hasPreviousPage,
                hasNextPage,
              },
            }),
          });

          await waitForPromises();

          expect(findGlKeysetPagination().exists()).toBe(isVisible);
        },
      );
    });
  });

  describe('methods', () => {
    describe('FilteredSearchBar', () => {
      it('renders search bar based on parameters', () => {
        createComponentWithApollo({
          props: {
            initialAuthorUsernames: ['root', 'john.doe'],
            initialStatus: 'satisfied',
            initialTextSearch: 'foo',
          },
        });

        expect(findFilteredSearchBarRoot().props('initialFilterValue')).toEqual(mockFilters);
      });
    });

    describe('updateUrl', () => {
      it('updates window URL based on search criteria', () => {
        createComponentWithApollo({
          props: {
            initialFilterBy: filterState.all,
            page: 2,
            initialAuthorUsernames: ['root', 'john.doe'],
            initialTextSearch: 'foo',
            initialSortBy: 'updated_asc',
            next: mockPageInfo.endCursor,
          },
          handlers: buildHandlers({
            pageInfo: mockPageInfo,
          }),
        });

        findFilteredSearchBarRoot().vm.$emit('on-sort', 'created_desc');

        expect(global.window.location.href).toBe(
          `${TEST_HOST}/?page=1&state=all&search=foo&sort=created_desc&author_username%5B%5D=root&author_username%5B%5D=john.doe`,
        );
      });
    });

    describe('exportCsv', () => {
      it('exports csv with graphql', () => {
        findExportRequirementsModal().vm.$emit('export');

        expect(requestHandlers.exportRequirement).toHaveBeenCalledWith({
          projectPath: 'gitlab-org/gitlab-shell',
          state: 'OPENED',
          authorUsername: [],
          search: '',
          sortBy: 'created_desc',
        });
      });

      it('shows alert on failed requests', () => {
        createComponentWithApollo({
          handlers: {
            ...buildHandlers(),
            exportRequirement: jest.fn().mockRejectedValue(new Error({})),
          },
        });

        return wrapper.vm.exportCsv().catch(() => {
          expect(createAlert).toHaveBeenCalledWith(
            expect.objectContaining({
              message: 'Something went wrong while exporting requirements',
              captureError: true,
            }),
          );
        });
      });
    });

    describe('updateRequirement', () => {
      it('updateRequirement with graphql mutation and variables', () => {
        findRequirementEditForm().vm.$emit('save', {
          iid: '1',
        });

        expect(requestHandlers.updateRequirement).toHaveBeenCalledWith({
          updateRequirementInput: {
            projectPath: 'gitlab-org/gitlab-shell',
            iid: '1',
          },
        });
      });

      it('updateRequirement with graphql mutation and variables if it is included in object param', () => {
        findRequirementEditForm().vm.$emit('save', {
          iid: '1',
          title: 'foo',
        });

        expect(requestHandlers.updateRequirement).toHaveBeenCalledWith({
          updateRequirementInput: {
            projectPath: 'gitlab-org/gitlab-shell',
            iid: '1',
            title: 'foo',
          },
        });
      });

      it('updateRequirement with graphql mutation and variables containing `description` if it is included in object param', () => {
        findRequirementEditForm().vm.$emit('save', {
          iid: '1',
          description: '_foo_',
        });

        expect(requestHandlers.updateRequirement).toHaveBeenCalledWith({
          updateRequirementInput: {
            projectPath: 'gitlab-org/gitlab-shell',
            iid: '1',
            description: '_foo_',
          },
        });
      });

      it('updateRequirement with graphql mutation and variables containing `state` if it is included in object param', () => {
        findRequirementEditForm().vm.$emit('save', {
          iid: '1',
          state: filterState.opened,
        });

        expect(requestHandlers.updateRequirement).toHaveBeenCalledWith({
          updateRequirementInput: {
            projectPath: 'gitlab-org/gitlab-shell',
            iid: '1',
            state: filterState.opened,
          },
        });
      });

      describe('when request fails', () => {
        beforeEach(() => {
          createComponentWithApollo({
            handlers: {
              ...buildHandlers(),
              updateRequirement: jest.fn().mockRejectedValue(new Error({})),
            },
          });
        });

        it('shows alert', () => {
          return wrapper.vm
            .updateRequirement(
              {
                iid: '1',
              },
              {
                errorFlashMessage: 'Something went wrong',
              },
            )
            .catch(() => {
              expect(createAlert).toHaveBeenCalledWith({
                message: 'Something went wrong',
                captureError: true,
              });
            });
        });
      });
    });

    describe('work item types', () => {
      it('disables saving until the requirement type ID has loaded', async () => {
        createComponentWithApollo({
          handlers: {
            ...buildHandlers(),
            namespaceWorkItemTypes: jest.fn().mockResolvedValue(mockWorkItemTypes),
          },
        });

        expect(findRequirementForm().props('saveDisabled')).toBe(true);

        await waitForPromises();

        expect(findRequirementForm().props('saveDisabled')).toBe(false);
        expect(findRequirementForm().props('requirementRequestActive')).toBe(false);
      });

      it('keeps saving disabled if the response has no Requirement type', async () => {
        const types = mockWorkItemTypes.data.namespace.workItemTypes;
        createComponentWithApollo({
          handlers: {
            ...buildHandlers(),
            namespaceWorkItemTypes: jest.fn().mockResolvedValue({
              data: {
                namespace: {
                  ...mockWorkItemTypes.data.namespace,
                  workItemTypes: {
                    ...types,
                    nodes: types.nodes.map((node) => ({ ...node, name: 'Task' })),
                  },
                },
              },
            }),
          },
        });
        await waitForPromises();

        expect(findRequirementForm().props('saveDisabled')).toBe(true);
        expect(findRequirementForm().props('requirementRequestActive')).toBe(false);
      });

      it('shows an alert and keeps saving disabled if the query fails', async () => {
        createComponentWithApollo({
          handlers: {
            ...buildHandlers(),
            namespaceWorkItemTypes: jest.fn().mockRejectedValue(new Error()),
          },
        });
        await waitForPromises();

        expect(createAlert).toHaveBeenCalledWith({
          message: 'Something went wrong when fetching work item types. Please try again',
          captureError: true,
          error: expect.any(Error),
        });
        expect(findRequirementForm().props('saveDisabled')).toBe(true);
        expect(findRequirementForm().props('requirementRequestActive')).toBe(false);
      });

      it('does not fetch work item types for users who cannot create requirements', async () => {
        createComponentWithApollo({ props: { canCreateRequirement: false } });
        await waitForPromises();

        expect(requestHandlers.namespaceWorkItemTypes).not.toHaveBeenCalled();
      });
    });

    describe('handleNewRequirementClick', () => {
      it('renders create drawer', async () => {
        await findRequirementsTabs().vm.$emit('click-new-requirement');

        expect(findRequirementsTabs().props('showCreateForm')).toBe(true);
      });
    });

    describe('handleShowRequirementClick', () => {
      it('renders create requirement drawer', async () => {
        await waitForPromises();

        await findRequirementsList()
          .findAllComponents(RequirementItem)
          .at(0)
          .vm.$emit('show-click', mockRequirementsOpen[0]);

        expect(findRequirementEditForm().props('drawerOpen')).toBe(true);
        expect(findRequirementEditForm().props('requirement')).toEqual(mockRequirementsOpen[0]);
      });
    });

    describe('handleNewRequirementSave', () => {
      it('sets `createRequirementRequestActive` prop to `true`', async () => {
        await waitForPromises();
        findRequirementForm().vm.$emit('save', { title: 'foo', description: '_bar_' });
        await nextTick();

        expect(findRequirementForm().props('requirementRequestActive')).toBe(true);
      });

      describe('when the requirement type ID has not loaded', () => {
        beforeEach(() => {
          createComponentWithApollo({
            handlers: {
              ...buildHandlers(),
              namespaceWorkItemTypes: jest.fn().mockReturnValue(new Promise(() => {})),
            },
          });
        });

        it('does not call the mutation or set the request as active', async () => {
          findRequirementForm().vm.$emit('save', { title: 'foo', description: '_bar_' });
          await nextTick();

          expect(requestHandlers.createWorkItem).not.toHaveBeenCalled();
          expect(findRequirementForm().props('requirementRequestActive')).toBe(false);
        });
      });

      it('calls `$apollo.mutate` with createWorkItem mutation and requirement work item type', async () => {
        await waitForPromises();
        findRequirementForm().vm.$emit('save', { title: 'foo', description: '_bar_' });

        expect(requestHandlers.createWorkItem).toHaveBeenCalledWith({
          input: {
            namespacePath: 'gitlab-org/gitlab-shell',
            workItemTypeId: 'gid://gitlab/WorkItems::Type/1',
            title: 'foo',
            descriptionWidget: { description: '_bar_' },
          },
        });
      });

      describe('when request is successful', () => {
        beforeEach(async () => {
          await waitForPromises();
          findRequirementForm().vm.$emit('save', { title: 'foo', description: '_bar_' });
          await waitForPromises();
        });

        it('sets `showRequirementCreateDrawer` and `createRequirementRequestActive` props to `false` and refetches requirements count and list', () => {
          expect(requestHandlers.projectRequirementsCount).toHaveBeenCalled();
          expect(requestHandlers.projectRequirements).toHaveBeenCalled();
          expect(findRequirementsTabs().props('showCreateForm')).toBe(false);
          expect(findRequirementForm().props('requirementRequestActive')).toBe(false);
        });

        it('calls `$toast.show` with string "Requirement added successfully"', () => {
          expect(showToast).toHaveBeenCalledWith('Requirement #1 has been added');
        });
      });

      describe('when `$apollo.mutate` request fails', () => {
        beforeEach(async () => {
          createComponentWithApollo({
            handlers: {
              ...buildHandlers(),
              createWorkItem: jest.fn().mockRejectedValue(new Error()),
            },
          });
          await waitForPromises();
        });

        it('sets `createRequirementRequestActive` prop to `false` and calls `createAlert`', async () => {
          findRequirementForm().vm.$emit('save', { title: 'foo', description: '_bar_' });
          await waitForPromises();

          expect(createAlert).toHaveBeenCalledWith({
            message: 'Something went wrong while creating a requirement.',
            captureError: true,
            error: expect.any(Error),
            parent: expect.any(Object),
          });
          expect(findRequirementForm().props('requirementRequestActive')).toBe(false);
        });
      });

      describe('when `workItemCreate` returns errors', () => {
        beforeEach(async () => {
          createComponentWithApollo({
            handlers: {
              ...buildHandlers(),
              createWorkItem: jest.fn().mockResolvedValue({
                data: { workItemCreate: { workItem: null, errors: ['Title is invalid', 'Spam'] } },
              }),
            },
          });
          await waitForPromises();
        });

        it('passes the server errors to `createAlert` as the captured error', async () => {
          findRequirementForm().vm.$emit('save', { title: 'foo', description: '_bar_' });
          await waitForPromises();

          expect(createAlert).toHaveBeenCalledWith(
            expect.objectContaining({
              captureError: true,
              error: new Error('Error creating a requirement Title is invalid, Spam'),
            }),
          );
          expect(showToast).not.toHaveBeenCalled();
        });
      });
    });

    describe('RequirementEditForm', () => {
      it('renders RequirementEditForm', async () => {
        findRequirementEditForm().vm.$emit('save', { title: 'foo' });
        await nextTick();

        expect(findRequirementEditForm().props('requirementRequestActive')).toBe(true);
      });

      it('updates requirement` with object containing `iid`, `title`', async () => {
        findRequirementEditForm().vm.$emit('save', {
          iid: '1',
          title: 'foo',
        });
        await waitForPromises();

        expect(requestHandlers.updateRequirement).toHaveBeenCalledWith(
          expect.objectContaining({
            updateRequirementInput: {
              iid: '1',
              title: 'foo',
              projectPath: 'gitlab-org/gitlab-shell',
            },
          }),
        );
      });

      it('disables edit mode and active mode after update', async () => {
        findRequirementEditForm().vm.$emit('save', {
          iid: '1',
          title: 'foo',
        });
        await waitForPromises();

        expect(findRequirementEditForm().props('enableRequirementEdit')).toBe(false);
        expect(findRequirementEditForm().props('requirementRequestActive')).toBe(false);
      });

      describe('when request is successful', () => {
        beforeEach(async () => {
          findRequirementEditForm().vm.$emit('save', {
            iid: '1',
            title: 'foo',
          });
          await waitForPromises();
        });

        it('calls `$toast.show` with string "Requirement updated successfully"', () => {
          expect(showToast).toHaveBeenCalledWith('Requirement REQ-1 has been updated');
        });
      });

      describe('when request fails', () => {
        beforeEach(() => {
          createComponentWithApollo({
            handlers: {
              ...buildHandlers(),
              updateRequirement: jest.fn().mockRejectedValue(new Error()),
            },
          });
        });

        it('disables active mode', () => {
          return wrapper.vm
            .handleUpdateRequirementSave({
              title: 'foo',
            })
            .catch(() => {
              expect(findRequirementEditForm().props('requirementRequestActive')).toBe(false);
            });
        });
      });
    });

    describe('Cancel new requirement', () => {
      it('closes requirement drawer', async () => {
        findRequirementsTabs().vm.$emit('click-new-requirement');
        await nextTick();

        findRequirementForm().vm.$emit('drawer-close');
        await nextTick();

        expect(findRequirementForm().props('drawerOpen')).toBe(false);
      });
    });

    describe('RequirementStateChange', () => {
      it('changes active state value to `iid` provided within object param', async () => {
        await waitForPromises();

        findRequirementsList()
          .findAllComponents(RequirementItem)
          .at(0)
          .vm.$emit('archive-click', { iid: '1' });
        await nextTick();

        expect(
          findRequirementsList()
            .findAllComponents(RequirementItem)
            .at(0)
            .props('stateChangeRequestActive'),
        ).toBe(true);
      });

      describe('when `params.state` is "OPENED"', () => {
        beforeEach(async () => {
          await waitForPromises();
          findRequirementsList()
            .findAllComponents(RequirementItem)
            .at(0)
            .vm.$emit('archive-click', { iid: '1', state: filterState.opened });
          await waitForPromises();
        });

        it('updates requirement with object containing params and errorFlashMessage', () => {
          expect(requestHandlers.updateRequirement).toHaveBeenCalledWith(
            expect.objectContaining({
              updateRequirementInput: {
                iid: '1',
                state: filterState.opened,
                projectPath: 'gitlab-org/gitlab-shell',
              },
            }),
          );
        });

        it('calls `$toast.show` with string "Requirement has been reopened"', () => {
          expect(showToast).toHaveBeenCalledWith('Requirement REQ-1 has been reopened');
        });
      });

      describe('when `params.state` is "ARCHIVED"', () => {
        beforeEach(async () => {
          await waitForPromises();
          findRequirementsList()
            .findAllComponents(RequirementItem)
            .at(0)
            .vm.$emit('archive-click', {
              iid: '1',
              state: filterState.archived,
            });
          await waitForPromises();
        });

        it('updates requirement with object containing params and errorFlashMessage', () => {
          expect(requestHandlers.updateRequirement).toHaveBeenCalledWith(
            expect.objectContaining({
              updateRequirementInput: {
                iid: '1',
                state: filterState.archived,
                projectPath: 'gitlab-org/gitlab-shell',
              },
            }),
          );
        });

        it('calls `$toast.show` with string "Requirement has been archived"', () => {
          expect(showToast).toHaveBeenCalledWith('Requirement REQ-1 has been archived');
        });
      });

      it('disables active state', async () => {
        await waitForPromises();

        findRequirementsList().findAllComponents(RequirementItem).at(0).vm.$emit('archive-click', {
          iid: '1',
          state: filterState.opened,
        });
        await waitForPromises();

        expect(
          findRequirementsList()
            .findAllComponents(RequirementItem)
            .at(0)
            .props('stateChangeRequestActive'),
        ).toBe(false);
      });

      describe('when request is successful', () => {
        beforeEach(async () => {
          await waitForPromises();
          findRequirementsList()
            .findAllComponents(RequirementItem)
            .at(0)
            .vm.$emit('archive-click', {
              iid: '1',
              state: filterState.opened,
            });
        });

        it('refetches requirementsCount query', () => {
          expect(requestHandlers.projectRequirementsCount).toHaveBeenCalled();
        });
      });
    });

    describe('UpdateRequirementDrawerClose', () => {
      it('closes drawer and disables active state', () => {
        findRequirementEditForm().vm.$emit('drawer-close');

        expect(findRequirementEditForm().props('enableRequirementEdit')).toBe(false);
        expect(findRequirementEditForm().props('drawerOpen')).toBe(false);
        expect(findRequirementEditForm().props('requirement')).toBe(null);
      });
    });

    describe('handleFilterRequirements', () => {
      it('updates props tied to requirements Graph query', async () => {
        createComponentWithApollo({
          handlers: buildHandlers({ pageInfo: mockPageInfo }),
        });
        await waitForPromises();

        findFilteredSearchBarRoot().vm.$emit('on-filter', mockFilters);
        await nextTick();

        const [author1, author2, status, search] =
          findFilteredSearchBarRoot().props('initialFilterValue');

        expect(author1).toEqual({ type: 'author', value: { data: 'root' } });
        expect(author2).toEqual({ type: 'author', value: { data: 'john.doe' } });
        expect(status).toEqual({ type: 'status', value: { data: 'satisfied' } });
        expect(search).toEqual({ type: 'filtered-search-term', value: { data: 'foo' } });

        expect(global.window.location.href).toBe(
          `${TEST_HOST}/?page=1&state=opened&search=foo&sort=created_desc&author_username%5B%5D=root&author_username%5B%5D=john.doe&status=satisfied`,
        );
        expect(trackingSpy).toHaveBeenCalledWith(undefined, 'filter', {
          property: JSON.stringify([
            { type: TOKEN_TYPE_AUTHOR, value: { data: 'root' } },
            { type: TOKEN_TYPE_AUTHOR, value: { data: 'john.doe' } },
            { type: TOKEN_TYPE_STATUS, value: { data: 'satisfied' } },
            { type: FILTERED_SEARCH_TERM, value: { data: 'foo' } },
          ]),
        });
      });

      describe('when passed filters param is empty', () => {
        let author1;
        let author2;
        let status;
        let search;

        beforeEach(() => {
          createComponentWithApollo({
            props: {
              initialAuthorUsernames: ['root', 'john.doe'],
              initialStatus: 'satisfied',
              initialTextSearch: 'foo',
            },
          });
          findFilteredSearchBarRoot().vm.$emit('on-filter', []);
          [author1, author2, status, search] =
            findFilteredSearchBarRoot().props('initialFilterValue');
        });

        it('updates props `textSearch` and `authorUsernames` with empty values', () => {
          expect(author1).toEqual({ type: 'author', value: { data: 'root' } });
          expect(author2).toEqual({ type: 'author', value: { data: 'john.doe' } });
          expect(status).toEqual({ type: 'status', value: { data: 'satisfied' } });
          expect(search).toEqual({ type: 'filtered-search-term', value: { data: 'foo' } });

          expect(trackingSpy).not.toHaveBeenCalled();
        });
      });
    });

    describe('handleSortRequirements', () => {
      it('updates props tied to requirements Graph query', async () => {
        createComponentWithApollo({
          handlers: buildHandlers({ pageInfo: mockPageInfo }),
        });
        await waitForPromises();

        findFilteredSearchBarRoot().vm.$emit('on-sort', 'updated_desc');
        await nextTick();

        expect(findFilteredSearchBarRoot().props('initialSortBy')).toBe('updated_desc');

        expect(global.window.location.href).toBe(
          `${TEST_HOST}/?page=1&state=opened&sort=updated_desc`,
        );
      });
    });

    describe('handlePageChange', () => {
      it('updates pagination based on selected next page', async () => {
        createComponentWithApollo({
          props: {
            page: 1,
          },
          handlers: buildHandlers({
            pageInfo: mockPageInfo,
          }),
        });

        await waitForPromises();

        findGlKeysetPagination().vm.$emit('next', 'next');
        await nextTick();

        expect(queryToObject(window.location.search)).toEqual({
          page: '2',
          state: 'opened',
          sort: 'created_desc',
          next: mockPageInfo.endCursor,
        });
        expect(trackingSpy).toHaveBeenCalledWith(undefined, 'click_navigation', {
          label: 'next',
        });
      });

      it('updates pagination based on selected page', async () => {
        createComponentWithApollo({
          props: {
            page: 1,
          },
          handlers: buildHandlers({
            pageInfo: mockPageInfo,
          }),
        });

        await waitForPromises();

        findGlKeysetPagination().vm.$emit('prev', 'prev');
        await nextTick();

        expect(queryToObject(window.location.search)).toEqual({
          page: '1',
          state: 'opened',
          sort: 'created_desc',
          prev: mockPageInfo.startCursor,
        });
        expect(trackingSpy).toHaveBeenCalledWith(undefined, 'click_navigation', {
          label: 'prev',
        });
      });
    });
  });

  describe('template', () => {
    it('renders component container element with class `requirements-list-container`', () => {
      expect(wrapper.classes()).toContain('requirements-list-container');
    });

    it('renders requirements-tabs component', () => {
      expect(findRequirementsTabs().exists()).toBe(true);
    });

    it('renders filtered-search-bar component', () => {
      expect(findFilteredSearchBarRoot().exists()).toBe(true);
      expect(findFilteredSearchBarRoot().props('searchInputPlaceholder')).toBe(
        'Search requirements',
      );
      expect(findFilteredSearchBarRoot().props('tokens')).toEqual([
        mockAuthorToken,
        mockStatusToken,
      ]);
      expect(findFilteredSearchBarRoot().props('recentSearchesStorageKey')).toBe('requirements');
    });

    describe('when query results are empty', () => {
      beforeEach(async () => {
        createComponentWithApollo({
          handlers: buildHandlers({ nodes: [], opened: 0 }),
        });
        await waitForPromises();
      });

      it('renders empty state', () => {
        expect(findRequirementsEmptyState().exists()).toBe(true);
      });
    });

    it('renders requirements-loading component while query results are still being loaded', () => {
      expect(wrapper.findComponent(RequirementsLoading).isVisible()).toBe(true);
    });

    it('renders requirement-create-form component', () => {
      expect(wrapper.find('requirement-create-form-stub').exists()).toBe(true);
    });

    it('renders requirement-edit-form component', () => {
      expect(findRequirementEditForm().exists()).toBe(true);
    });

    describe('when `showRequirementCreateDrawer` prop is `true`', () => {
      beforeEach(async () => {
        createComponentWithApollo({
          handlers: buildHandlers({ nodes: [] }),
        });
        await waitForPromises();
        findRequirementsTabs().vm.$emit('click-new-requirement');
        await nextTick();
      });

      it('does not render requirement-empty-state component', () => {
        expect(findRequirementsEmptyState().exists()).toBe(false);
      });
    });

    it('renders requirement items for all the requirements', async () => {
      createComponentWithApollo({
        handlers: buildHandlers({ pageInfo: mockPageInfo }),
      });
      await waitForPromises();
      expect(findRequirementsList().exists()).toBe(true);
      expect(findRequirementsList().findAllComponents(RequirementItem)).toHaveLength(1);
    });

    it('renders pagination controls', async () => {
      createComponentWithApollo({
        handlers: buildHandlers({ pageInfo: mockPageInfo }),
      });
      await waitForPromises();

      const pagination = findGlKeysetPagination();

      expect(pagination.exists()).toBe(true);
    });
  });

  describe('with apollo mock', () => {
    describe('when requirement is edited', () => {
      describe('when user changes the requirement\'s status to "FAILED" from "SUCCESS"', () => {
        const editRequirementToFailed = () => {
          findRequirementEditForm().vm.$emit('save', {
            description: mockProjectRequirementPassed.description,
            iid: mockProjectRequirementPassed.iid,
            title: mockProjectRequirementPassed.title,
            lastTestReportState: STATE_FAILED,
          });
        };

        it('calls `updateRequirement` mutation with correct parameters', () => {
          editRequirementToFailed();

          expect(requestHandlers.updateRequirement).toHaveBeenCalledWith({
            updateRequirementInput: {
              projectPath: 'gitlab-org/gitlab-shell',
              iid: mockProjectRequirementPassed.iid,
              lastTestReportState: STATE_FAILED,
              title: mockProjectRequirementPassed.title,
            },
          });
        });
      });

      describe('when user changes the title of a requirement', () => {
        const editRequirementTitle = () => {
          findRequirementEditForm().vm.$emit('save', {
            description: mockProjectRequirementPassed.description,
            iid: mockProjectRequirementPassed.iid,
            title: 'edited title',
            lastTestReportState: null,
          });
        };

        beforeEach(() => {
          createComponentWithApollo();
        });

        it('calls `updateRequirement` mutation with correct parameters without `lastTestReport`', () => {
          editRequirementTitle();

          expect(requestHandlers.updateRequirement).toHaveBeenCalledWith({
            updateRequirementInput: {
              projectPath: 'gitlab-org/gitlab-shell',
              iid: mockProjectRequirementPassed.iid,
              title: 'edited title',
            },
          });
        });

        it('renders the edited title', async () => {
          editRequirementTitle();
          await waitForPromises();

          expect(wrapper.find('.issue-title-text').text()).toContain('edited title');
        });
      });
    });
  });
});
