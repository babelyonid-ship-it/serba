import { shallowMount } from '@vue/test-utils';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import ProjectAgentsPlatformIndex from 'ee/ai/duo_agents_platform/namespace/project/project_agents_platform_index.vue';
import getProjectAgentFlows from 'ee/ai/duo_agents_platform/graphql/queries/get_agent_flows.query.graphql';
import getSessionsMergeRequest from 'ee/ai/duo_agents_platform/graphql/queries/get_sessions_merge_request.query.graphql';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import DuoAgentsPlatformIndex from 'ee/ai/duo_agents_platform/pages/index/duo_agents_platform_index.vue';
import { createAlert } from '~/alert';
import { mockAgentFlowsResponse } from 'ee_jest/ai/mocks';
import {
  saveSessionsQueryVariables,
  getSessionsQueryVariables,
} from 'ee/ai/duo_agents_platform/utils/sessions_query_state';

Vue.use(VueApollo);
jest.mock('~/alert');
jest.mock('ee/ai/duo_agents_platform/utils/sessions_query_state');

describe('ProjectAgentsPlatformIndex', () => {
  let wrapper;
  const projectPath = 'some/project/path';

  const getAgentFlowsHandler = jest.fn();
  const getSessionsMergeRequestHandler = jest.fn();
  const handlers = [
    [getProjectAgentFlows, getAgentFlowsHandler],
    [getSessionsMergeRequest, getSessionsMergeRequestHandler],
  ];

  const mergeRequestResponse = (mergeRequest) => ({
    data: { project: { id: 'gid://gitlab/Project/1', mergeRequest } },
  });

  const createWrapper = ({ glFeatures = {}, mocks } = {}) => {
    wrapper = shallowMount(ProjectAgentsPlatformIndex, {
      apolloProvider: createMockApollo(handlers),
      provide: {
        projectPath,
        glFeatures,
      },
      mocks,
    });

    return waitForPromises();
  };

  const findIndexComponent = () => wrapper.findComponent(DuoAgentsPlatformIndex);

  const applyFilters = (filters, sort = 'UPDATED_DESC') =>
    findIndexComponent().vm.$emit('query-variables-updated', { sort, pagination: {}, filters });

  beforeEach(() => {
    getAgentFlowsHandler.mockResolvedValue(mockAgentFlowsResponse);
    getSessionsMergeRequestHandler.mockResolvedValue(
      mergeRequestResponse({ id: 'gid://gitlab/MergeRequest/7' }),
    );
    getSessionsQueryVariables.mockReturnValue(null);
  });

  it('passes correct props to DuoAgentsPlatformIndex', async () => {
    await createWrapper();

    expect(findIndexComponent().props()).toMatchObject({
      initialSort: 'UPDATED_DESC',
      hasInitialWorkflows: expect.any(Boolean),
      isLoadingWorkflows: expect.any(Boolean),
      workflows: expect.any(Array),
      workflowsPageInfo: expect.any(Object),
      scopedProjectPath: projectPath,
    });
  });

  describe('Apollo queries', () => {
    describe('workflows query', () => {
      describe('when loading', () => {
        it('passes isLoadingWorkflows as true', () => {
          // not awaiting simulates loading
          createWrapper();
          expect(findIndexComponent().props('isLoadingWorkflows')).toBe(true);
        });
      });

      describe('on successful fetch', () => {
        beforeEach(async () => {
          await createWrapper();
        });

        it('fetches workflows data', () => {
          expect(getAgentFlowsHandler).toHaveBeenCalledTimes(1);
          expect(getAgentFlowsHandler).toHaveBeenCalledWith({
            projectPath,
            after: null,
            before: null,
            first: 20,
            last: null,
            type: 'non_foundational_chat_agents',
            sort: 'UPDATED_DESC',
          });
        });

        it('passes workflows to DuoAgentsPlatformIndex component', () => {
          const expectedWorkflows =
            mockAgentFlowsResponse.data.project.duoWorkflowWorkflows.edges.map((w) => w.node);

          expect(findIndexComponent().props('workflows')).toEqual(expectedWorkflows);
        });

        it('passes workflowsPageInfo to DuoAgentsPlatformIndex component', () => {
          const expectedPageInfo =
            mockAgentFlowsResponse.data.project.duoWorkflowWorkflows.pageInfo;

          expect(findIndexComponent().props('workflowsPageInfo')).toEqual(expectedPageInfo);
        });
      });

      describe('when a user-selected flow-type filter is applied', () => {
        beforeEach(async () => {
          await createWrapper();
          findIndexComponent().vm.$emit('query-variables-updated', {
            sort: 'UPDATED_DESC',
            pagination: { before: null, after: null, first: 20, last: null },
            filters: { type: 'chat' },
            updatedAfter: null,
          });
          await waitForPromises();
        });

        it('overrides the default non_foundational_chat_agents type', () => {
          expect(getAgentFlowsHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ type: 'chat' }),
          );
        });
      });

      describe('when workflows query fails', () => {
        const errorMessage = 'Network error';

        beforeEach(async () => {
          getAgentFlowsHandler.mockRejectedValue(new Error(errorMessage));
          await createWrapper();
        });

        it('calls createAlert with the error message', () => {
          expect(createAlert).toHaveBeenCalledWith({
            message: errorMessage,
            captureError: true,
          });
        });

        it('passes empty array to DuoAgentsPlatformIndex component', () => {
          expect(findIndexComponent().props('workflows')).toEqual([]);
        });
      });

      describe('when workflows query fails without error message', () => {
        beforeEach(async () => {
          getAgentFlowsHandler.mockRejectedValue(new Error());
          await createWrapper();
        });

        it('calls createAlert with default error message', () => {
          expect(createAlert).toHaveBeenCalledWith({
            message: 'Failed to fetch workflows',
            captureError: true,
          });
        });
      });

      describe('when workflows query returns empty edges', () => {
        beforeEach(async () => {
          getAgentFlowsHandler.mockResolvedValue({
            data: {
              project: {
                id: 'gid://gitlab/Project/1',
                duoWorkflowWorkflows: {
                  pageInfo: {
                    startCursor: null,
                    endCursor: null,
                    hasNextPage: false,
                    hasPreviousPage: false,
                  },
                  edges: [],
                },
              },
            },
          });
          await createWrapper();
        });

        it('passes empty array to DuoAgentsPlatformIndex component', () => {
          expect(findIndexComponent().props('workflows')).toEqual([]);
        });

        it('passes correct page info to DuoAgentsPlatformIndex component', () => {
          const expectedPageInfo = {
            startCursor: null,
            endCursor: null,
            hasNextPage: false,
            hasPreviousPage: false,
          };
          expect(findIndexComponent().props('workflowsPageInfo')).toEqual(expectedPageInfo);
        });
      });
    });
  });

  describe('filter hint', () => {
    describe('when filtering by a merge request that exists', () => {
      beforeEach(async () => {
        getSessionsMergeRequestHandler.mockResolvedValue(
          mergeRequestResponse({ id: 'gid://gitlab/MergeRequest/7' }),
        );
        await createWrapper();
        applyFilters({ mergeRequestIid: '42' });
        await waitForPromises();
      });

      it('passes no hint', () => {
        expect(findIndexComponent().props('filterHint')).toBe('');
      });
    });

    describe('when filtering by a merge request that cannot be found', () => {
      beforeEach(async () => {
        getSessionsMergeRequestHandler.mockResolvedValue(mergeRequestResponse(null));
        await createWrapper();
        applyFilters({ mergeRequestIid: '42' });
        await waitForPromises();
      });

      it('says the merge request cannot be found', () => {
        expect(findIndexComponent().props('filterHint')).toBe(
          "Merge request !42 can't be found in this project.",
        );
      });
    });

    describe('when the merge request lookup fails', () => {
      beforeEach(async () => {
        getSessionsMergeRequestHandler.mockRejectedValue(new Error('Network error'));
        await createWrapper();
        applyFilters({ mergeRequestIid: '42' });
        await waitForPromises();
      });

      it('passes no hint', () => {
        expect(findIndexComponent().props('filterHint')).toBe('');
      });
    });

    describe('when filtering by a non-numeric merge request', () => {
      beforeEach(async () => {
        await createWrapper();
        await waitForPromises();
        getAgentFlowsHandler.mockClear();
        applyFilters({ mergeRequestIid: 'abc', search: 'needle' });
        await waitForPromises();
      });

      it('asks for a number', () => {
        expect(findIndexComponent().props('filterHint')).toBe(
          'Enter a number for a merge request, like 123.',
        );
      });

      it('passes no workflows or page info', () => {
        expect(findIndexComponent().props()).toMatchObject({
          workflows: [],
          workflowsPageInfo: {},
        });
      });

      it('never sends the non-numeric merge request to the API', () => {
        expect(getAgentFlowsHandler).not.toHaveBeenCalledWith(
          expect.objectContaining({ mergeRequestIid: 'abc' }),
        );
      });

      it('does not look up the merge request', () => {
        expect(getSessionsMergeRequestHandler).not.toHaveBeenCalled();
      });

      describe('and other variables change', () => {
        beforeEach(async () => {
          getAgentFlowsHandler.mockClear();
          applyFilters({ mergeRequestIid: 'abc', search: 'needle' }, 'CREATED_ASC');
          await waitForPromises();
        });

        it('does not query workflows again', () => {
          expect(getAgentFlowsHandler).not.toHaveBeenCalled();
        });
      });

      describe('and then a numeric merge request is applied', () => {
        beforeEach(async () => {
          applyFilters({ mergeRequestIid: '42' });
          await waitForPromises();
        });

        it('passes the workflows again', () => {
          expect(findIndexComponent().props('workflows')).toEqual(
            mockAgentFlowsResponse.data.project.duoWorkflowWorkflows.edges.map((w) => w.node),
          );
        });
      });
    });

    describe('when a non-numeric merge request is restored', () => {
      beforeEach(async () => {
        getSessionsQueryVariables.mockReturnValue({
          sort: 'UPDATED_DESC',
          filters: { mergeRequestIid: 'abc', search: 'needle' },
        });
        await createWrapper();
        await waitForPromises();
      });

      it('drops the merge request from the initial filters', () => {
        expect(findIndexComponent().props('initialFilters')).toEqual({ search: 'needle' });
      });

      it('queries workflows with the other filters', () => {
        expect(getAgentFlowsHandler).toHaveBeenCalledTimes(1);
        expect(getAgentFlowsHandler).toHaveBeenCalledWith(
          expect.objectContaining({ search: 'needle' }),
        );
      });

      it('queries workflows without the merge request', () => {
        expect(getAgentFlowsHandler).toHaveBeenCalledWith(
          expect.not.objectContaining({ mergeRequestIid: expect.anything() }),
        );
      });

      it('passes no hint', () => {
        expect(findIndexComponent().props('filterHint')).toBe('');
      });
    });
  });

  describe('merge request IID URL param', () => {
    let router;

    const createWithQuery = (query, { glFeatures = { sessionsMergeRequestFilter: true } } = {}) => {
      router = { replace: jest.fn() };
      return createWrapper({ glFeatures, mocks: { $route: { query }, $router: router } });
    };

    beforeEach(() => {
      getSessionsQueryVariables.mockReturnValue({
        sort: 'CREATED_ASC',
        pagination: {},
        filters: { statusGroup: 'ACTIVE' },
      });
    });

    describe.each(['42', '!42', '#42'])('when the URL has merge_request_iid=%s', (value) => {
      beforeEach(async () => {
        await createWithQuery({ merge_request_iid: value });
      });

      it('applies the merge request filter instead of the saved filters', () => {
        expect(findIndexComponent().props('initialFilters')).toEqual({ mergeRequestIid: '42' });
      });

      it('searches for the merge request', () => {
        expect(getAgentFlowsHandler).toHaveBeenCalledWith(
          expect.objectContaining({ mergeRequestIid: '42', sort: 'UPDATED_DESC' }),
        );
      });

      it('shows the search bar even before any session loads', () => {
        expect(findIndexComponent().props('hasInitialWorkflows')).toBe(true);
      });
    });

    describe('with the merge request filter disabled', () => {
      describe('when the URL has merge_request_iid', () => {
        beforeEach(async () => {
          await createWithQuery(
            { merge_request_iid: '42' },
            { glFeatures: { sessionsMergeRequestFilter: false } },
          );
        });

        it('restores the saved filters', () => {
          expect(findIndexComponent().props('initialFilters')).toEqual({ statusGroup: 'ACTIVE' });
        });

        it('does not search for the merge request', () => {
          expect(getAgentFlowsHandler).toHaveBeenCalledWith(
            expect.not.objectContaining({ mergeRequestIid: expect.anything() }),
          );
        });
      });

      describe('when filters change', () => {
        beforeEach(async () => {
          await createWithQuery(
            { merge_request_iid: '42', other: 'kept' },
            { glFeatures: { sessionsMergeRequestFilter: false } },
          );
          applyFilters({ statusGroup: 'ACTIVE' });
        });

        it('removes the ignored param from the URL', () => {
          expect(router.replace).toHaveBeenCalledWith({ query: { other: 'kept' } });
        });
      });
    });

    describe('when returning to a URL whose merge request matches the saved filters', () => {
      beforeEach(async () => {
        getSessionsQueryVariables.mockReturnValue({
          sort: 'CREATED_ASC',
          pagination: { first: 20, after: 'cursor' },
          filters: { mergeRequestIid: '42', statusGroup: 'ACTIVE' },
        });
        await createWithQuery({ merge_request_iid: '42' });
      });

      it('restores the saved filters', () => {
        expect(findIndexComponent().props('initialFilters')).toEqual({
          mergeRequestIid: '42',
          statusGroup: 'ACTIVE',
        });
      });

      it('restores the saved sort and page', () => {
        expect(getAgentFlowsHandler).toHaveBeenCalledWith(
          expect.objectContaining({ sort: 'CREATED_ASC', first: 20, after: 'cursor' }),
        );
      });
    });

    describe('when the URL has a non-numeric merge_request_iid', () => {
      beforeEach(async () => {
        await createWithQuery({ merge_request_iid: 'abc' });
      });

      it('asks for a number', () => {
        expect(findIndexComponent().props('filterHint')).toBe(
          'Enter a number for a merge request, like 123.',
        );
      });

      it('does not query workflows', () => {
        expect(getAgentFlowsHandler).not.toHaveBeenCalled();
      });

      it('shows the search bar', () => {
        expect(findIndexComponent().props('hasInitialWorkflows')).toBe(true);
      });
    });

    describe('when the URL has no merge_request_iid', () => {
      beforeEach(async () => {
        await createWithQuery({});
      });

      it('restores the saved filters', () => {
        expect(findIndexComponent().props('initialFilters')).toEqual({ statusGroup: 'ACTIVE' });
      });
    });

    describe('when the merge request filter is removed', () => {
      beforeEach(async () => {
        await createWithQuery({ merge_request_iid: '42', other: 'kept' });
        applyFilters({});
      });

      it('removes the param from the URL', () => {
        expect(router.replace).toHaveBeenCalledWith({ query: { other: 'kept' } });
      });
    });

    describe('when the merge request filter changes', () => {
      beforeEach(async () => {
        await createWithQuery({ merge_request_iid: '42' });
        applyFilters({ mergeRequestIid: '7' });
      });

      it('removes the param from the URL', () => {
        expect(router.replace).toHaveBeenCalledWith({ query: {} });
      });
    });

    describe('when a merge request is chosen without the param in the URL', () => {
      beforeEach(async () => {
        await createWithQuery({ other: 'kept' });
        applyFilters({ mergeRequestIid: '7' });
      });

      it('does not add the param to the URL', () => {
        expect(router.replace).not.toHaveBeenCalled();
      });
    });

    describe('when the merge request filter is unchanged', () => {
      beforeEach(async () => {
        await createWithQuery({ merge_request_iid: '!42' });
        applyFilters({ mergeRequestIid: '42', statusGroup: 'ACTIVE' });
      });

      it('leaves the URL alone', () => {
        expect(router.replace).not.toHaveBeenCalled();
      });
    });
  });

  describe('pagination state preservation', () => {
    describe('when a previous mount saved variables for this project', () => {
      beforeEach(async () => {
        getSessionsQueryVariables.mockReturnValue({
          sort: 'CREATED_ASC',
          pagination: { first: null, after: null, before: 'cursor123', last: 20 },
          filters: { statusGroup: 'ACTIVE' },
        });

        await createWrapper();
      });

      it('looks up the saved variables using the project path', () => {
        expect(getSessionsQueryVariables).toHaveBeenCalledWith('some/project/path');
      });

      it('queries using the saved sort, pagination and filters', () => {
        expect(getAgentFlowsHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            sort: 'CREATED_ASC',
            first: null,
            after: null,
            before: 'cursor123',
            last: 20,
            statusGroup: 'ACTIVE',
          }),
        );
      });

      it('passes the saved filters down so the search bar shows them', () => {
        expect(findIndexComponent().props('initialFilters')).toEqual({ statusGroup: 'ACTIVE' });
      });
    });

    describe('when the saved filters include a merge request', () => {
      beforeEach(async () => {
        getSessionsQueryVariables.mockReturnValue({
          sort: 'UPDATED_DESC',
          filters: { mergeRequestIid: '42' },
        });

        await createWrapper();
      });

      it('passes the saved mergeRequestIid through to the query variables', () => {
        expect(getAgentFlowsHandler).toHaveBeenCalledWith(
          expect.objectContaining({ mergeRequestIid: '42' }),
        );
      });

      it('looks up the merge request', () => {
        expect(getSessionsMergeRequestHandler).toHaveBeenCalledWith({ projectPath, iid: '42' });
      });
    });

    describe('when nothing was saved for this project', () => {
      beforeEach(async () => {
        await createWrapper();
      });

      it('does not look up a merge request', () => {
        expect(getSessionsMergeRequestHandler).not.toHaveBeenCalled();
      });

      it('queries using the default sort and first page', () => {
        expect(getAgentFlowsHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            sort: 'UPDATED_DESC',
            first: 20,
            after: null,
            before: null,
            last: null,
          }),
        );
      });
    });

    describe('when query variables are updated', () => {
      beforeEach(async () => {
        await createWrapper();

        findIndexComponent().vm.$emit('query-variables-updated', {
          sort: 'CREATED_ASC',
          pagination: { first: null, after: null, before: 'cursor456', last: 20 },
          filters: { statusGroup: 'FINISHED' },
          updatedAfter: null,
        });
        await waitForPromises();
      });

      it('saves them against the project path so a later mount can restore them', () => {
        expect(saveSessionsQueryVariables).toHaveBeenCalledWith('some/project/path', {
          sort: 'CREATED_ASC',
          pagination: { first: null, after: null, before: 'cursor456', last: 20 },
          filters: { statusGroup: 'FINISHED' },
        });
      });
    });
  });

  describe('merge request filter feature flag', () => {
    describe('with sessionsMergeRequestFilter enabled', () => {
      beforeEach(() => createWrapper({ glFeatures: { sessionsMergeRequestFilter: true } }));

      it('shows the merge request filter', () => {
        expect(findIndexComponent().props('showMergeRequestFilter')).toBe(true);
      });
    });

    describe('with sessionsMergeRequestFilter disabled', () => {
      beforeEach(() => createWrapper({ glFeatures: { sessionsMergeRequestFilter: false } }));

      it('hides the merge request filter', () => {
        expect(findIndexComponent().props('showMergeRequestFilter')).toBe(false);
      });
    });
  });
});
