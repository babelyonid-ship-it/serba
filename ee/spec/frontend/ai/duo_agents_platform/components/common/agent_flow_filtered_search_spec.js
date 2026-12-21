import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlFilteredSearch } from '@gitlab/ui';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import AgentFlowFilteredSearch from 'ee/ai/duo_agents_platform/components/common/agent_flow_filtered_search.vue';
import SessionsScopeTagline from 'ee/ai/duo_agents_platform/components/common/sessions_scope_tagline.vue';
import MergeRequestToken from 'ee/ai/duo_agents_platform/components/common/merge_request_token.vue';
import FilteredSearchBar from '~/vue_shared/components/filtered_search_bar/filtered_search_bar_root.vue';
import RecentSearchesStorageKeys from 'ee/filtered_search/recent_searches_storage_keys';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import getFlowTypesQuery from 'ee/ai/duo_agents_platform/graphql/queries/get_flow_types.query.graphql';
import getSessionProjectsQuery from 'ee/ai/duo_agents_platform/graphql/queries/get_session_projects.query.graphql';
import getSessionsMergeRequest from 'ee/ai/duo_agents_platform/graphql/queries/get_sessions_merge_request.query.graphql';

Vue.use(VueApollo);

const mockFlowTypesNodes = [
  { id: '1', name: 'Code review', foundationalFlowReference: 'code_review/v1' },
  { id: '2', name: 'Convert to gitlab ci', foundationalFlowReference: 'convert_to_gitlab_ci' },
  { id: '3', name: 'Developer', foundationalFlowReference: 'developer/v1' },
  { id: '4', name: 'Fix pipeline', foundationalFlowReference: 'fix_pipeline/v1' },
  { id: '5', name: 'Issue to merge request', foundationalFlowReference: 'issue_to_merge_request' },
  { id: '6', name: 'Software development', foundationalFlowReference: 'software_development' },
];

const mockFlowTypesResponse = {
  data: {
    aiCatalogItems: {
      nodes: mockFlowTypesNodes,
    },
  },
};

const mockFlowTypesQueryHandler = jest.fn().mockResolvedValue(mockFlowTypesResponse);

const mockEmptyFlowTypesHandler = jest.fn().mockResolvedValue({
  data: { aiCatalogItems: { nodes: [] } },
});

const mockFlowTypesErrorHandler = jest
  .fn()
  .mockRejectedValue(new Error('Failed to fetch flow types'));

// In session-recency order, as the API returns them. Neither the names nor the
// ids run in that order, so an expectation below can only be met by keeping the
// API's order -- not by sorting on either field.
const mockSessionProjects = [
  {
    id: 'gid://gitlab/Project/8',
    nameWithNamespace: 'Group / Gamma',
    fullPath: 'group/gamma',
    webPath: '/group/gamma',
  },
  {
    id: 'gid://gitlab/Project/41',
    nameWithNamespace: 'Group / Alpha',
    fullPath: 'group/alpha',
    webPath: '/group/alpha',
  },
  {
    id: 'gid://gitlab/Project/15',
    nameWithNamespace: 'Group / Beta',
    fullPath: 'group/beta',
    webPath: '/group/beta',
  },
];

const mockSessionProjectsHandler = jest.fn().mockResolvedValue({
  data: { duoWorkflowRecentSessionProjects: mockSessionProjects },
});

const mockEmptySessionProjectsHandler = jest.fn().mockResolvedValue({
  data: { duoWorkflowRecentSessionProjects: [] },
});

const mergeRequestResponse = (mergeRequest) => ({
  data: { project: { id: 'gid://gitlab/Project/41', mergeRequest } },
});

const mockMergeRequestHandler = jest
  .fn()
  .mockResolvedValue(mergeRequestResponse({ id: 'gid://gitlab/MergeRequest/7' }));

const mockMissingMergeRequestHandler = jest.fn().mockResolvedValue(mergeRequestResponse(null));

describe('AgentFlowFilteredSearch', () => {
  let wrapper;

  const defaultProps = {
    hasInitialWorkflows: true,
    initialSort: 'UPDATED_DESC',
  };

  const findFilteredSearchBar = () => wrapper.findComponent(FilteredSearchBar);
  const findTimeRangeDropdown = () => wrapper.findComponentByTestId('time-range-filter');
  const findTagline = () => wrapper.findComponent(SessionsScopeTagline);
  const projectToken = { type: 'flow-project', value: { data: 'gid://gitlab/Project/41' } };
  const searchTerm = { type: 'filtered-search-term', value: { data: 'soft devel' } };
  const filter = async (tokens) => {
    findFilteredSearchBar().vm.$emit('on-filter', tokens);
    await nextTick();
  };

  const expectSearchVariablesUpdatedEvent = (expectedPayload) => {
    const emittedEvents = wrapper.emitted('search-variables-updated');
    expect(emittedEvents).toHaveLength(1);
    expect(emittedEvents[0]).toEqual([expectedPayload]);
  };

  const createWrapper = ({
    props = {},
    provide = {},
    apolloHandlers = [
      [getFlowTypesQuery, mockFlowTypesQueryHandler],
      [getSessionProjectsQuery, mockSessionProjectsHandler],
    ],
    mountFn = shallowMountExtended,
  } = {}) => {
    const apolloProvider = createMockApollo([...apolloHandlers]);

    wrapper = mountFn(AgentFlowFilteredSearch, {
      apolloProvider,
      propsData: { ...defaultProps, ...props },
      provide,
    });

    return waitForPromises();
  };

  afterEach(() => {
    jest.clearAllMocks();
  });

  describe('when component is mounted', () => {
    beforeEach(async () => {
      await createWrapper();
    });

    it('renders the filtered search bar with correct props', () => {
      expect(findFilteredSearchBar().exists()).toBe(true);
      expect(findFilteredSearchBar().props()).toMatchObject({
        namespace: 'duo-agents-platform',
        searchInputPlaceholder: 'Search for a session',
        syncFilterAndSort: true,
        termsAsTokens: true,
        initialSortBy: 'UPDATED_DESC',
        initialFilterValue: [],
      });
    });

    it('uses a registered recent searches storage key', () => {
      const key = findFilteredSearchBar().props('recentSearchesStorageKey');

      expect(RecentSearchesStorageKeys[key]).toBeDefined();
    });

    it('renders the time range filter', () => {
      expect(findTimeRangeDropdown().exists()).toBe(true);
    });

    it('selects the default time range', () => {
      expect(findTimeRangeDropdown().props('selected')).toBe('all');
    });

    it('renders the filtered search bar with sort options', () => {
      expect(findFilteredSearchBar().props('sortOptions')).toEqual([
        {
          id: 1,
          title: 'Created date',
          sortDirection: {
            descending: 'CREATED_DESC',
            ascending: 'CREATED_ASC',
          },
        },
        {
          id: 2,
          title: 'Updated date',
          sortDirection: {
            descending: 'UPDATED_DESC',
            ascending: 'UPDATED_ASC',
          },
        },
      ]);
    });
  });

  describe('when flow types are available', () => {
    beforeEach(async () => {
      await createWrapper();
    });

    it('renders the filtered search bar with filter tokens', () => {
      const tokens = findFilteredSearchBar().props('tokens');

      expect(tokens).toHaveLength(2);

      expect(tokens[0]).toMatchObject({
        type: 'flow-name',
        title: 'Flow',
        icon: 'flow-ai',
        unique: true,
      });
      expect(tokens[0].options).toEqual(
        mockFlowTypesNodes.map((node) => ({
          value: node.foundationalFlowReference,
          title: node.name,
        })),
      );

      expect(tokens[1]).toMatchObject({
        type: 'flow-status-group',
        title: 'Status',
        icon: 'status',
        unique: true,
      });
      expect(tokens[1].options).toEqual([
        { value: 'ACTIVE', title: 'Active' },
        { value: 'PAUSED', title: 'Paused' },
        { value: 'AWAITING_INPUT', title: 'Awaiting input' },
        { value: 'COMPLETED', title: 'Finished' },
        { value: 'FAILED', title: 'Failed' },
        { value: 'CANCELED', title: 'Canceled' },
      ]);
    });
  });

  describe('when showProjectFilter is false', () => {
    beforeEach(async () => {
      await createWrapper();
    });

    it('does not query session projects', () => {
      expect(mockSessionProjectsHandler).not.toHaveBeenCalled();
    });

    it('does not render the project token', () => {
      const types = findFilteredSearchBar()
        .props('tokens')
        .map(({ type }) => type);

      expect(types).not.toContain('flow-project');
    });
  });

  describe('when showProjectFilter is true', () => {
    const findProjectToken = () =>
      findFilteredSearchBar()
        .props('tokens')
        .find(({ type }) => type === 'flow-project');

    describe('and the user has sessions in several projects', () => {
      beforeEach(async () => {
        await createWrapper({ props: { showProjectFilter: true } });
      });

      it('renders the project token with one option per session project', () => {
        expect(findProjectToken()).toMatchObject({
          type: 'flow-project',
          title: 'Project',
          icon: 'project',
          unique: true,
          options: [
            { value: 'gid://gitlab/Project/8', title: 'Group / Gamma' },
            { value: 'gid://gitlab/Project/41', title: 'Group / Alpha' },
            { value: 'gid://gitlab/Project/15', title: 'Group / Beta' },
          ],
        });
      });
    });

    describe('and one of those projects is the one being viewed', () => {
      beforeEach(async () => {
        await createWrapper({
          props: { showProjectFilter: true },
          provide: { currentProjectId: 'gid://gitlab/Project/41' },
        });
      });

      it('sorts the current project first, keeping the order of the rest', () => {
        expect(findProjectToken().options).toEqual([
          { value: 'gid://gitlab/Project/41', title: 'Group / Alpha' },
          { value: 'gid://gitlab/Project/8', title: 'Group / Gamma' },
          { value: 'gid://gitlab/Project/15', title: 'Group / Beta' },
        ]);
      });
    });

    describe('and the user has no session projects', () => {
      beforeEach(async () => {
        await createWrapper({
          props: { showProjectFilter: true },
          apolloHandlers: [
            [getFlowTypesQuery, mockFlowTypesQueryHandler],
            [getSessionProjectsQuery, mockEmptySessionProjectsHandler],
          ],
        });
      });

      it('does not render the project token', () => {
        expect(findProjectToken()).toBeUndefined();
      });
    });
  });

  describe.each`
    description                  | apolloHandlers
    ${'no flow types available'} | ${[[getFlowTypesQuery, mockEmptyFlowTypesHandler]]}
    ${'flow types query fails'}  | ${[[getFlowTypesQuery, mockFlowTypesErrorHandler]]}
  `('when there are $description', ({ apolloHandlers }) => {
    beforeEach(async () => {
      await createWrapper({ apolloHandlers });
    });

    it('does not render the flow token', () => {
      const tokens = findFilteredSearchBar().props('tokens');

      expect(tokens).toHaveLength(1);
      expect(tokens[0]).toMatchObject({
        type: 'flow-status-group',
        title: 'Status',
        icon: 'status',
        unique: true,
      });
    });
  });

  describe('when hasInitialWorkflows is false', () => {
    beforeEach(async () => {
      await createWrapper({ props: { hasInitialWorkflows: false } });
    });

    it('does not render the filtered search bar', () => {
      expect(findFilteredSearchBar().exists()).toBe(false);
    });
  });

  describe('when showTimeRangeFilter is false', () => {
    beforeEach(async () => {
      await createWrapper({ props: { showTimeRangeFilter: false } });
    });

    it('does not render the time range filter', () => {
      expect(findTimeRangeDropdown().exists()).toBe(false);
    });

    describe('and initialFilters has an updatedAfter value', () => {
      beforeEach(async () => {
        await createWrapper({
          props: {
            showTimeRangeFilter: false,
            initialFilters: { updatedAfter: '2020-01-01T00:00:00.000Z' },
          },
        });
        findFilteredSearchBar().vm.$emit('on-sort', 'UPDATED_DESC');
      });

      it('emits search-variables-updated with a non-null updatedAfter', () => {
        expectSearchVariablesUpdatedEvent({
          sort: 'UPDATED_DESC',
          filters: {},
          updatedAfter: '2020-06-06T00:00:00.000Z',
        });
      });
    });
  });

  describe('when on-sort is triggered', () => {
    beforeEach(async () => {
      await createWrapper();
      findFilteredSearchBar().vm.$emit('on-sort', 'UPDATED_DESC');
    });

    it('emits search-variables-updated event', () => {
      expectSearchVariablesUpdatedEvent({
        sort: 'UPDATED_DESC',
        filters: {},
        updatedAfter: null,
      });
    });
  });

  describe('when filtering', () => {
    beforeEach(async () => {
      await createWrapper();
    });

    describe('with valid flow-name token', () => {
      beforeEach(() => {
        findFilteredSearchBar().vm.$emit('on-filter', [
          { type: 'flow-name', value: { data: 'convert_to_gitlab_ci' } },
        ]);
      });

      it('emits search-variables-updated event with processed filter parameters', () => {
        expectSearchVariablesUpdatedEvent({
          sort: 'UPDATED_DESC',
          filters: { type: 'convert_to_gitlab_ci' },
          updatedAfter: null,
        });
      });
    });

    describe('with valid flow-project token', () => {
      beforeEach(() => {
        findFilteredSearchBar().vm.$emit('on-filter', [
          { type: 'flow-project', value: { data: 'gid://gitlab/Project/41' } },
        ]);
      });

      it('emits search-variables-updated event with processed filter parameters', () => {
        expectSearchVariablesUpdatedEvent({
          sort: 'UPDATED_DESC',
          filters: { projectId: 'gid://gitlab/Project/41' },
          updatedAfter: null,
        });
      });
    });

    describe('with valid flow-status-group token', () => {
      beforeEach(() => {
        findFilteredSearchBar().vm.$emit('on-filter', [
          { type: 'flow-status-group', value: { data: 'PAUSED' } },
        ]);
      });

      it('emits search-variables-updated event with processed filter parameters', () => {
        expectSearchVariablesUpdatedEvent({
          sort: 'UPDATED_DESC',
          filters: { statusGroup: 'PAUSED' },
          updatedAfter: null,
        });
      });
    });

    describe('with free text search term', () => {
      beforeEach(() => {
        findFilteredSearchBar().vm.$emit('on-filter', [
          { type: 'filtered-search-term', value: { data: 'software dev' } },
        ]);
      });

      it('emits search-variables-updated event with processed filter parameters', () => {
        expectSearchVariablesUpdatedEvent({
          sort: 'UPDATED_DESC',
          filters: { search: 'software dev' },
          updatedAfter: null,
        });
      });
    });

    describe('when filters are cleared', () => {
      beforeEach(() => {
        findFilteredSearchBar().vm.$emit('on-filter', []);
      });

      it('emits search-variables-updated event with empty filters', () => {
        expectSearchVariablesUpdatedEvent({
          sort: 'UPDATED_DESC',
          filters: {},
          updatedAfter: null,
        });
      });
    });
  });

  describe('selected project tagline', () => {
    const create = (options = {}) =>
      createWrapper({
        props: { showProjectFilter: true, showSelectedProjectTagline: true },
        ...options,
      });

    describe('when a project filter is selected', () => {
      beforeEach(async () => {
        await create();
        await filter([projectToken]);
      });

      it('names the project and links to it', () => {
        expect(findTagline().props()).toMatchObject({
          projectName: 'Group / Alpha',
          projectWebPath: '/group/alpha',
          showSearchWindowNotice: false,
        });
      });

      describe('when the project filter is removed', () => {
        beforeEach(async () => {
          await filter([]);
        });

        it('hides the tagline', () => {
          expect(findTagline().exists()).toBe(false);
        });
      });
    });

    describe('when the project is not in the session projects', () => {
      beforeEach(async () => {
        await create();
        await filter([{ type: 'flow-project', value: { data: 'gid://gitlab/Project/999' } }]);
      });

      it('does not show the tagline', () => {
        expect(findTagline().exists()).toBe(false);
      });
    });

    describe('when showSelectedProjectTagline is false', () => {
      beforeEach(async () => {
        await create({ props: { showProjectFilter: true } });
        await filter([projectToken]);
      });

      it('does not show the tagline', () => {
        expect(findTagline().exists()).toBe(false);
      });
    });

    describe('with the 30-day search notice', () => {
      beforeEach(async () => {
        await create();
        await filter([projectToken, searchTerm]);
      });

      it('shows the project and the notice together', () => {
        expect(findTagline().props()).toMatchObject({
          projectName: 'Group / Alpha',
          showSearchWindowNotice: true,
        });
      });
    });
  });

  describe('merge request filter', () => {
    const findMergeRequestToken = () =>
      findFilteredSearchBar()
        .props('tokens')
        .find(({ type }) => type === 'flow-merge-request');
    const filterByMergeRequest = (data) =>
      findFilteredSearchBar().vm.$emit('on-filter', [
        { type: 'flow-merge-request', value: { data } },
      ]);

    describe('when showMergeRequestFilter is false', () => {
      beforeEach(async () => {
        await createWrapper({ props: { initialFilters: { mergeRequestIid: '42' } } });
      });

      it('does not render the merge request token', () => {
        expect(findMergeRequestToken()).toBeUndefined();
      });

      describe('when filtering by a merge request', () => {
        beforeEach(() => {
          filterByMergeRequest('42');
        });

        it('does not emit mergeRequestIid', () => {
          expectSearchVariablesUpdatedEvent({
            sort: 'UPDATED_DESC',
            filters: {},
            updatedAfter: null,
          });
        });
      });
    });

    describe('when showMergeRequestFilter is true', () => {
      beforeEach(async () => {
        await createWrapper({
          props: { showMergeRequestFilter: true },
          provide: { projectPath: 'group/project' },
        });
      });

      it('scopes recent searches to the project', () => {
        expect(findFilteredSearchBar().props('namespace')).toBe(
          'duo-agents-platform-group/project',
        );
      });

      it('renders a searchable merge request token for the project', () => {
        expect(findMergeRequestToken()).toMatchObject({
          type: 'flow-merge-request',
          title: 'Merge request',
          icon: 'merge-request',
          token: MergeRequestToken,
          unique: true,
          fullPath: 'group/project',
        });
      });

      describe.each(['42', '!42', '#42', ' !42 ', ' 42'])('when filtering by "%s"', (value) => {
        beforeEach(() => {
          filterByMergeRequest(value);
        });

        it('emits mergeRequestIid 42', () => {
          expectSearchVariablesUpdatedEvent({
            sort: 'UPDATED_DESC',
            filters: { mergeRequestIid: '42' },
            updatedAfter: null,
          });
        });
      });

      describe.each([
        ['abc', 'abc'],
        ['!', '!'],
        ['!!42', '!!42'],
        ['#!42', '#!42'],
        [' 4 2 ', '4 2'],
        ['-1', '-1'],
      ])('when filtering by the non-numeric value "%s"', (value, mergeRequestIid) => {
        beforeEach(() => {
          filterByMergeRequest(value);
        });

        it('emits the trimmed value', () => {
          expectSearchVariablesUpdatedEvent({
            sort: 'UPDATED_DESC',
            filters: { mergeRequestIid },
            updatedAfter: null,
          });
        });
      });

      describe('when filtering by an empty value', () => {
        beforeEach(() => {
          filterByMergeRequest(' ');
        });

        it('drops the value', () => {
          expectSearchVariablesUpdatedEvent({
            sort: 'UPDATED_DESC',
            filters: {},
            updatedAfter: null,
          });
        });
      });

      describe('when filtering by status and merge request', () => {
        beforeEach(() => {
          findFilteredSearchBar().vm.$emit('on-filter', [
            { type: 'flow-status-group', value: { data: 'PAUSED' } },
            { type: 'flow-merge-request', value: { data: '!7' } },
          ]);
        });

        it('keeps both filters', () => {
          expectSearchVariablesUpdatedEvent({
            sort: 'UPDATED_DESC',
            filters: { statusGroup: 'PAUSED', mergeRequestIid: '7' },
            updatedAfter: null,
          });
        });
      });
    });

    describe('when filters are restored with a mergeRequestIid', () => {
      beforeEach(async () => {
        await createWrapper({
          props: { showMergeRequestFilter: true, initialFilters: { mergeRequestIid: '42' } },
        });
      });

      it('seeds the search bar with a merge request token', () => {
        expect(findFilteredSearchBar().props('initialFilterValue')).toEqual([
          { type: 'flow-merge-request', value: { data: '42', operator: '=' } },
        ]);
      });
    });
  });

  describe('search window notice', () => {
    const isSearchWindowNoticeShown = () =>
      findTagline().exists() && findTagline().props('showSearchWindowNotice');

    describe('when filtering from the search bar', () => {
      beforeEach(async () => {
        await createWrapper({ props: { showProjectFilter: true } });
      });

      describe('with a project filter and a search term', () => {
        beforeEach(async () => {
          await filter([projectToken, searchTerm]);
        });

        it('tells the user search only covers the last 30 days', () => {
          expect(isSearchWindowNoticeShown()).toBe(true);
        });

        describe('when the search term is cleared', () => {
          beforeEach(async () => {
            await filter([projectToken]);
          });

          it('hides the notice', () => {
            expect(isSearchWindowNoticeShown()).toBe(false);
          });
        });
      });

      describe('with only a search term', () => {
        beforeEach(async () => {
          await filter([searchTerm]);
        });

        it('hides the notice', () => {
          expect(isSearchWindowNoticeShown()).toBe(false);
        });
      });

      describe('with only a project filter', () => {
        beforeEach(async () => {
          await filter([projectToken]);
        });

        it('hides the notice', () => {
          expect(isSearchWindowNoticeShown()).toBe(false);
        });
      });
    });

    describe('when filters are restored from a previous visit', () => {
      beforeEach(async () => {
        await createWrapper({
          props: {
            showProjectFilter: true,
            initialFilters: { projectId: 'gid://gitlab/Project/41', search: 'soft devel' },
          },
        });
      });

      it('shows the notice', () => {
        expect(isSearchWindowNoticeShown()).toBe(true);
      });
    });
  });

  describe('when filters are restored from a previous visit', () => {
    const savedFilters = {
      type: 'convert_to_gitlab_ci',
      projectId: 'gid://gitlab/Project/41',
      statusGroup: 'PAUSED',
      search: 'software dev',
    };

    beforeEach(async () => {
      await createWrapper({
        props: {
          initialFilters: { ...savedFilters, updatedAfter: '2020-01-01T00:00:00.000Z' },
        },
      });
    });

    it('seeds the search bar with a token for each saved filter', () => {
      expect(findFilteredSearchBar().props('initialFilterValue')).toEqual([
        { type: 'flow-name', value: { data: 'convert_to_gitlab_ci', operator: '=' } },
        { type: 'flow-project', value: { data: 'gid://gitlab/Project/41', operator: '=' } },
        { type: 'flow-status-group', value: { data: 'PAUSED', operator: '=' } },
        { type: 'filtered-search-term', value: { data: 'software dev' } },
      ]);
    });

    it('selects the time range implied by the saved filters', () => {
      expect(findTimeRangeDropdown().props('selected')).toBe('available');
    });

    describe('and then only the sort is changed', () => {
      beforeEach(() => {
        findFilteredSearchBar().vm.$emit('on-sort', 'CREATED_ASC');
      });

      it('keeps the restored filters and recomputes updatedAfter', () => {
        expectSearchVariablesUpdatedEvent({
          sort: 'CREATED_ASC',
          filters: savedFilters,
          updatedAfter: '2020-06-06T00:00:00.000Z',
        });
      });
    });
  });

  describe('time range filter', () => {
    beforeEach(async () => {
      await createWrapper();
    });

    describe('when time range is set to "all"', () => {
      beforeEach(() => {
        findTimeRangeDropdown().vm.$emit('select', 'all');
      });

      it('emits search-variables-updated event with updatedAfter as null', () => {
        expectSearchVariablesUpdatedEvent({
          sort: 'UPDATED_DESC',
          filters: {},
          updatedAfter: null,
        });
      });
    });

    describe('when time range is set to "available"', () => {
      beforeEach(() => {
        findTimeRangeDropdown().vm.$emit('select', 'available');
      });

      it('emits search-variables-updated event with updatedAfter set to 30 days ago', () => {
        expectSearchVariablesUpdatedEvent({
          sort: 'UPDATED_DESC',
          filters: {},
          updatedAfter: '2020-06-06T00:00:00.000Z',
        });
      });
    });
  });

  describe('side panel merge request filter', () => {
    const findMergeRequestToken = () =>
      findFilteredSearchBar()
        .props('tokens')
        .find(({ type }) => type === 'flow-merge-request');
    const mergeRequestToken = (data) => ({ type: 'flow-merge-request', value: { data } });
    const lastSearchVariables = () => wrapper.emitted('search-variables-updated').at(-1)[0];
    const createSidePanelWrapper = (mergeRequestHandler = mockMergeRequestHandler) =>
      createWrapper({
        props: {
          showProjectFilter: true,
          showSelectedProjectTagline: true,
          showMergeRequestFilter: true,
        },
        apolloHandlers: [
          [getFlowTypesQuery, mockFlowTypesQueryHandler],
          [getSessionProjectsQuery, mockSessionProjectsHandler],
          [getSessionsMergeRequest, mergeRequestHandler],
        ],
      });

    describe('when no project is selected', () => {
      beforeEach(async () => {
        await createSidePanelWrapper();
      });

      it('offers the merge request token with no search path', () => {
        expect(findMergeRequestToken()).toMatchObject({
          token: MergeRequestToken,
          fullPath: '',
        });
      });

      it('keeps recent searches apart from the user Sessions page', () => {
        expect(findFilteredSearchBar().props('namespace')).toBe(
          'duo-agents-platform-user-merge-request',
        );
      });

      it('shows no tagline', () => {
        expect(findTagline().exists()).toBe(false);
      });
    });

    describe('when a project is selected', () => {
      beforeEach(async () => {
        await createSidePanelWrapper();
        await filter([projectToken]);
      });

      it('offers a merge request token that searches the selected project', () => {
        expect(findMergeRequestToken()).toMatchObject({
          token: MergeRequestToken,
          fullPath: 'group/alpha',
        });
      });

      it('does not look up a merge request', () => {
        expect(mockMergeRequestHandler).not.toHaveBeenCalled();
      });
    });

    describe('when a project is chosen but not yet searched', () => {
      beforeEach(async () => {
        await createSidePanelWrapper();
        findFilteredSearchBar().vm.$emit('on-input', [projectToken]);
        await nextTick();
      });

      it('offers a merge request token that searches that project', () => {
        expect(findMergeRequestToken()).toMatchObject({ fullPath: 'group/alpha' });
      });

      it('does not emit any filters yet', () => {
        expect(wrapper.emitted('search-variables-updated')).toBeUndefined();
      });
    });

    describe('when filtering by a project and a merge request', () => {
      beforeEach(async () => {
        await createSidePanelWrapper();
        await filter([projectToken, mergeRequestToken('!7')]);
        await waitForPromises();
      });

      it('looks up the merge request in the selected project', () => {
        expect(mockMergeRequestHandler).toHaveBeenCalledWith({
          projectPath: 'group/alpha',
          iid: '7',
        });
      });

      it('emits the merge request IID with the project', () => {
        expect(lastSearchVariables().filters).toEqual({
          projectId: 'gid://gitlab/Project/41',
          mergeRequestIid: '7',
        });
      });

      it('shows no hint', () => {
        expect(findTagline().props('hint')).toBe('');
      });
    });

    describe('when the merge request is not in the selected project', () => {
      beforeEach(async () => {
        await createSidePanelWrapper(mockMissingMergeRequestHandler);
        await filter([projectToken, mergeRequestToken('!7')]);
        await waitForPromises();
      });

      it('says it cannot be found', () => {
        expect(findTagline().props('hint')).toBe(
          "Merge request !7 can't be found in this project.",
        );
      });
    });

    describe('when the merge request lookup fails', () => {
      beforeEach(async () => {
        await createSidePanelWrapper(jest.fn().mockRejectedValue(new Error('Network error')));
        await filter([projectToken, mergeRequestToken('!7')]);
        await waitForPromises();
      });

      it('shows no hint', () => {
        expect(findTagline().props('hint')).toBe('');
      });
    });

    describe('while the merge request is looked up', () => {
      beforeEach(async () => {
        await createSidePanelWrapper(jest.fn(() => new Promise(() => {})));
        await filter([projectToken, mergeRequestToken('!7')]);
      });

      it('shows no hint yet', () => {
        expect(findTagline().props('hint')).toBe('');
      });
    });

    describe('when filtering by a merge request without a project', () => {
      beforeEach(async () => {
        await createSidePanelWrapper();
        await filter([mergeRequestToken('!7')]);
      });

      it('does not emit the merge request IID', () => {
        expect(lastSearchVariables().filters).toEqual({});
      });

      it('keeps the merge request token so it can be removed', () => {
        expect(findMergeRequestToken()).toMatchObject({ fullPath: '' });
      });

      it('asks for a project', () => {
        expect(findTagline().props()).toMatchObject({
          projectName: '',
          hint: 'Select a project to filter by merge request.',
        });
      });
    });

    describe('when filtering by a project and a non-numeric merge request', () => {
      beforeEach(async () => {
        await createSidePanelWrapper();
        await filter([projectToken, mergeRequestToken('abc')]);
      });

      it('emits the value so the inbox can hide the results', () => {
        expect(lastSearchVariables().filters).toEqual({
          projectId: 'gid://gitlab/Project/41',
          mergeRequestIid: 'abc',
        });
      });

      it('does not look up a merge request', () => {
        expect(mockMergeRequestHandler).not.toHaveBeenCalled();
      });

      it('asks for a number', () => {
        expect(findTagline().props('hint')).toBe('Enter a number for a merge request, like 123.');
      });
    });

    describe('when the merge request filter is disabled', () => {
      beforeEach(async () => {
        await createWrapper({
          props: {
            showProjectFilter: true,
            showSelectedProjectTagline: true,
            showMergeRequestFilter: false,
          },
          apolloHandlers: [
            [getFlowTypesQuery, mockFlowTypesQueryHandler],
            [getSessionProjectsQuery, mockSessionProjectsHandler],
            [getSessionsMergeRequest, mockMergeRequestHandler],
          ],
        });
        await filter([projectToken, mergeRequestToken('abc')]);
      });

      it('shows no hint', () => {
        expect(findTagline().props('hint')).toBe('');
      });
    });
  });

  describe('when the project page filters by a merge request', () => {
    beforeEach(async () => {
      await createWrapper({
        props: { showMergeRequestFilter: true },
        provide: { projectPath: 'group/project' },
      });
      await filter([{ type: 'flow-merge-request', value: { data: '!7' } }]);
    });

    it('leaves the hint to the page', () => {
      expect(findTagline().exists()).toBe(false);
    });
  });

  describe('filter tracking', () => {
    const { bindInternalEventDocument } = useMockInternalEventsTracking();
    let trackEventSpy;

    const createTrackedWrapper = async (options) => {
      await createWrapper(options);
      ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));
    };
    const trackedCall = (properties) => ['apply_filter_on_agent_sessions', properties, undefined];
    const activeStatus = { type: 'flow-status-group', value: { data: 'ACTIVE' } };
    const pausedStatus = { type: 'flow-status-group', value: { data: 'PAUSED' } };
    const readmeSearch = { type: 'filtered-search-term', value: { data: 'readme' } };
    const codeReviewFlow = { type: 'flow-name', value: { data: 'code_review' } };

    describe('when applying every filter', () => {
      beforeEach(async () => {
        await createTrackedWrapper({ props: { showMergeRequestFilter: true } });
        findFilteredSearchBar().vm.$emit('on-filter', [
          codeReviewFlow,
          { type: 'flow-project', value: { data: 'gid://gitlab/Project/1' } },
          activeStatus,
          { type: 'flow-merge-request', value: { data: '!7' } },
          readmeSearch,
        ]);
      });

      it('tracks each filter', () => {
        expect(trackEventSpy.mock.calls).toEqual([
          trackedCall({ label: 'flow' }),
          trackedCall({ label: 'project' }),
          trackedCall({ label: 'status' }),
          trackedCall({ label: 'merge_request' }),
          trackedCall({ label: 'search' }),
        ]);
      });
    });

    describe.each`
      scenario                     | tokens                                          | expectedCalls
      ${'adding a filter'}         | ${[activeStatus, readmeSearch, codeReviewFlow]} | ${[trackedCall({ label: 'flow' })]}
      ${'changing a filter value'} | ${[pausedStatus, readmeSearch]}                 | ${[trackedCall({ label: 'status' })]}
      ${'removing one filter'}     | ${[activeStatus]}                               | ${[]}
      ${'clearing the filters'}    | ${[]}                                           | ${[]}
    `('when $scenario', ({ tokens, expectedCalls }) => {
      beforeEach(async () => {
        await createTrackedWrapper({
          props: { initialFilters: { statusGroup: 'ACTIVE', search: 'readme' } },
        });
        findFilteredSearchBar().vm.$emit('on-filter', tokens);
      });

      it('tracks only the added or changed filters', () => {
        expect(trackEventSpy.mock.calls).toEqual(expectedCalls);
      });
    });

    describe.each`
      scenario                                                         | props
      ${'the merge request filter is hidden'}                          | ${{}}
      ${'the side panel filters by a merge request without a project'} | ${{ showProjectFilter: true, showMergeRequestFilter: true }}
    `('when $scenario', ({ props }) => {
      beforeEach(async () => {
        await createTrackedWrapper({ props });
        findFilteredSearchBar().vm.$emit('on-filter', [
          { type: 'flow-merge-request', value: { data: '!7' } },
        ]);
      });

      it('does not track the merge request filter, which is not applied', () => {
        expect(trackEventSpy).not.toHaveBeenCalled();
      });
    });

    describe.each(['all', 'available'])('when the time range is set to "%s"', (value) => {
      beforeEach(async () => {
        await createTrackedWrapper();
        findTimeRangeDropdown().vm.$emit('select', value);
      });

      it('tracks the time range', () => {
        expect(trackEventSpy.mock.calls).toEqual([
          trackedCall({ label: 'time_range', property: value }),
        ]);
      });
    });
  });

  describe('when the side panel saves a project filter to recent searches', () => {
    const findGlFilteredSearch = () => wrapper.findComponent(GlFilteredSearch);

    beforeEach(async () => {
      await createWrapper({ props: { showProjectFilter: true }, mountFn: mountExtended });
      findGlFilteredSearch().vm.$emit('input', [
        { type: 'flow-project', value: { data: 'gid://gitlab/Project/41', operator: '=' } },
      ]);
      findGlFilteredSearch().vm.$emit('submit');
      await waitForPromises();
      wrapper.destroy();
    });

    afterEach(() => {
      localStorage.clear();
    });

    describe('and a search bar without the project filter is mounted', () => {
      beforeEach(async () => {
        await createWrapper({ props: { showProjectFilter: false }, mountFn: mountExtended });
      });

      it('does not show the project filter in recent searches', () => {
        const historyTokenTypes = findGlFilteredSearch()
          .props('historyItems')
          .flat()
          .map(({ type }) => type);

        expect(historyTokenTypes).not.toContain('flow-project');
      });
    });
  });
});
