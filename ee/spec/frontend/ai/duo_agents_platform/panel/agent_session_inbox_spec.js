import Vue from 'vue';
import Visibility from 'visibilityjs';
import VueApollo from 'vue-apollo';
import { GlButton, GlEmptyState, GlTab, GlTabs } from '@gitlab/ui';
import AgentSessionInbox from 'ee/ai/duo_agents_platform/panel/agent_session_inbox.vue';
import getUserAgentFlowInboxQuery from 'ee/ai/duo_agents_platform/graphql/queries/get_user_agent_flow_inbox.query.graphql';
import AgentFlowFilteredSearch from 'ee/ai/duo_agents_platform/components/common/agent_flow_filtered_search.vue';
import AgentSessionInboxTab from 'ee/ai/duo_agents_platform/panel/agent_session_inbox_tab.vue';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import { stubComponent, RENDER_ALL_SLOTS_TEMPLATE } from 'helpers/stub_component';
import {
  DEFAULT_AGENT_PLATFORM_PAGINATION_VARIABLES,
  INBOX_TAB_ALL,
} from 'ee/ai/duo_agents_platform/constants';
import {
  getSessionsQueryVariables,
  saveSessionsQueryVariables,
} from 'ee/ai/duo_agents_platform/utils/sessions_query_state';
import { buildInboxResponse, mockInboxEdges, mockInboxPageInfo } from '../../mocks';

Vue.use(VueApollo);
jest.mock('~/alert');
jest.mock('ee/ai/duo_agents_platform/utils/sessions_query_state');

describe('AgentSessionInbox', () => {
  let wrapper;
  const getInboxHandler = jest.fn();

  const createWrapper = ({ glFeatures = {} } = {}) => {
    wrapper = shallowMountExtended(AgentSessionInbox, {
      provide: { glFeatures },
      apolloProvider: createMockApollo([[getUserAgentFlowInboxQuery, getInboxHandler]]),
      // GlTab stubbed so #title slots render; GlEmptyState stubbed with all slots to reach #actions.
      stubs: {
        GlTab: stubComponent(GlTab, { template: '<div><slot name="title" /><slot /></div>' }),
        GlEmptyState: stubComponent(GlEmptyState, { template: RENDER_ALL_SLOTS_TEMPLATE }),
        // Rendered for real so the tab's slots resolve; its own spec covers its branches.
        AgentSessionInboxTab: stubComponent(AgentSessionInboxTab, {
          template: RENDER_ALL_SLOTS_TEMPLATE,
        }),
      },
    });
    return waitForPromises();
  };

  const findTabs = () => wrapper.findComponent(GlTabs);
  const findFilteredSearch = () => wrapper.findComponent(AgentFlowFilteredSearch);
  const findAllTab = () => wrapper.findComponentByTestId('all-tab');
  const findDecisionTab = () => wrapper.findComponentByTestId('needs-decision-tab');
  const findDecisionEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findViewAllSessionsButton = () => wrapper.findComponent(GlButton);
  const findDecisionTabBadge = () => wrapper.findByTestId('needs-decision-tab-badge');

  beforeEach(() => {
    getInboxHandler.mockResolvedValue(buildInboxResponse());
    getSessionsQueryVariables.mockReturnValue(null);
  });

  it('renders `Needs a decision` and `All` tabs', async () => {
    await createWrapper();

    expect(findTabs().exists()).toBe(true);
    expect(wrapper.text()).toContain('Needs a decision');
    expect(wrapper.text()).toContain('All');
  });

  it('opens on the All tab', async () => {
    await createWrapper();

    expect(findTabs().props('value')).toBe(INBOX_TAB_ALL);
  });

  describe('retention period', () => {
    beforeEach(() => createWrapper());

    it('marks both tabs as limited to the 30-day retention period', () => {
      expect(findDecisionTab().props('limitedToRetentionPeriod')).toBe(true);
      expect(findAllTab().props('limitedToRetentionPeriod')).toBe(true);
    });
  });

  it('sets pollInterval: 10000 on the inbox smart query', () => {
    expect(AgentSessionInbox.apollo.inbox.pollInterval).toBe(10000);
  });

  describe('polling by tab visibility', () => {
    // setupQueryPollingByVisibility registers one Visibility.change callback per mount.
    const setTabHidden = (hidden) => {
      jest.spyOn(Visibility, 'hidden').mockReturnValue(hidden);
      const [onVisibilityChange] = Visibility.change.mock.calls.at(-1);
      onVisibilityChange();
    };

    beforeEach(() => {
      jest.spyOn(Visibility, 'change');
      jest.spyOn(Visibility, 'unbind');
      return createWrapper();
    });

    describe('when the tab is visible', () => {
      it('keeps polling', async () => {
        jest.advanceTimersByTime(10000);
        await waitForPromises();

        expect(getInboxHandler).toHaveBeenCalledTimes(2);
      });
    });

    describe('when the tab becomes hidden', () => {
      beforeEach(async () => {
        setTabHidden(true);
        jest.advanceTimersByTime(60000);
        await waitForPromises();
      });

      it('stops polling', () => {
        expect(getInboxHandler).toHaveBeenCalledTimes(1);
      });

      describe('and the tab becomes visible again', () => {
        beforeEach(async () => {
          setTabHidden(false);
          jest.advanceTimersByTime(10000);
          await waitForPromises();
        });

        it('resumes polling', () => {
          expect(getInboxHandler).toHaveBeenCalledTimes(2);
        });
      });
    });

    describe('when destroyed', () => {
      let listenerId;

      beforeEach(() => {
        [{ value: listenerId }] = Visibility.change.mock.results;
        wrapper.destroy();
      });

      it('unbinds the visibility listener', () => {
        expect(Visibility.unbind).toHaveBeenCalledWith(listenerId);
      });
    });
  });

  it('offers the project filter, since the inbox spans every project', async () => {
    await createWrapper();

    expect(findFilteredSearch().props('showProjectFilter')).toBe(true);
  });

  describe('selected project tagline', () => {
    beforeEach(async () => {
      await createWrapper();
    });

    it('names the selected project, since the filter alone is easy to miss in the panel', () => {
      expect(findFilteredSearch().props('showSelectedProjectTagline')).toBe(true);
    });
  });

  describe('merge request filter feature flag', () => {
    describe('with sessionsPanelMergeRequestFilter enabled', () => {
      beforeEach(async () => {
        await createWrapper({ glFeatures: { sessionsPanelMergeRequestFilter: true } });
      });

      it('offers the merge request filter', () => {
        expect(findFilteredSearch().props('showMergeRequestFilter')).toBe(true);
      });
    });

    describe('with sessionsPanelMergeRequestFilter disabled', () => {
      beforeEach(async () => {
        await createWrapper({ glFeatures: { sessionsPanelMergeRequestFilter: false } });
      });

      it('hides the merge request filter', () => {
        expect(findFilteredSearch().props('showMergeRequestFilter')).toBe(false);
      });
    });
  });

  it('passes type: non_foundational_chat_agents, which keeps chat threads out of both tabs', async () => {
    await createWrapper();

    expect(getInboxHandler).toHaveBeenCalledWith(
      expect.objectContaining({ type: 'non_foundational_chat_agents' }),
    );
  });

  it('hides the time range filter on the filtered search', async () => {
    await createWrapper();

    expect(findFilteredSearch().props('showTimeRangeFilter')).toBe(false);
  });

  it('scopes the first query to available sessions', async () => {
    await createWrapper();

    expect(getInboxHandler).toHaveBeenCalledWith(
      expect.objectContaining({ updatedAfter: '2020-06-06T00:00:00.000Z' }),
    );
  });

  it('keeps the query scoped to available sessions regardless of what the filtered search emits', async () => {
    await createWrapper();
    getInboxHandler.mockClear();

    await findFilteredSearch().vm.$emit('search-variables-updated', {
      sort: 'UPDATED_DESC',
      filters: { search: 'foo' },
      updatedAfter: null,
    });
    await waitForPromises();

    expect(getInboxHandler).toHaveBeenCalledWith(
      expect.objectContaining({ search: 'foo', updatedAfter: '2020-06-06T00:00:00.000Z' }),
    );
  });

  describe('while the query is in flight', () => {
    beforeEach(() => {
      // Never resolves, so the loading state does not depend on test timing.
      getInboxHandler.mockReturnValue(new Promise(() => {}));
      createWrapper();
    });

    it('marks both tabs as loading', () => {
      expect(findDecisionTab().props('loading')).toBe(true);
      expect(findAllTab().props('loading')).toBe(true);
    });

    it('renders no decision badge', () => {
      expect(findDecisionTabBadge().exists()).toBe(false);
    });
  });

  describe('tab count badges', () => {
    const overflow = `${DEFAULT_AGENT_PLATFORM_PAGINATION_VARIABLES.first}+`;

    describe('when neither connection has a further page', () => {
      beforeEach(() => createWrapper());

      it('shows the loaded edge count on the decision tab', () => {
        expect(findDecisionTabBadge().text()).toBe(String(mockInboxEdges.length));
      });
    });

    describe('when both connections report a further page', () => {
      beforeEach(() => {
        getInboxHandler.mockResolvedValue(
          buildInboxResponse({
            needsDecisionPageInfo: { ...mockInboxPageInfo, hasNextPage: true },
            allPageInfo: { ...mockInboxPageInfo, hasNextPage: true },
          }),
        );
        return createWrapper();
      });

      it('shows an overflow count on the decision badge', () => {
        expect(findDecisionTabBadge().text()).toBe(overflow);
      });
    });

    describe('when both connections are on their last page', () => {
      beforeEach(() => {
        getInboxHandler.mockResolvedValue(
          buildInboxResponse({
            needsDecisionPageInfo: { ...mockInboxPageInfo, hasPreviousPage: true },
            allPageInfo: { ...mockInboxPageInfo, hasPreviousPage: true },
          }),
        );
        return createWrapper();
      });

      it("keeps the overflow count, rather than shrinking to the last page's row count", () => {
        expect(findDecisionTabBadge().text()).toBe(overflow);
      });
    });
  });

  describe('when a filter is active and nothing needs a decision', () => {
    beforeEach(async () => {
      getInboxHandler.mockResolvedValue(buildInboxResponse({ needsDecisionEdges: [] }));
      await createWrapper();
      await findFilteredSearch().vm.$emit('search-variables-updated', {
        sort: 'UPDATED_DESC',
        filters: { search: 'nothing matches this' },
        updatedAfter: null,
      });
      await waitForPromises();
    });

    it('defers to the list so the copy is about the search, not an empty inbox', () => {
      expect(findDecisionTab().props('showEmptyState')).toBe(false);
      expect(findDecisionTab().props('workflows')).toEqual([]);
    });
  });

  describe('pagination on the decision tab', () => {
    beforeEach(() => {
      getInboxHandler.mockResolvedValue(
        buildInboxResponse({
          needsDecisionPageInfo: {
            ...mockInboxPageInfo,
            hasNextPage: true,
            endCursor: 'decision-cursor',
          },
        }),
      );
      return createWrapper();
    });

    it('passes the alias page info through to the list', () => {
      expect(findDecisionTab().props('pageInfo')).toMatchObject({
        hasNextPage: true,
        endCursor: 'decision-cursor',
      });
    });

    it('pages the decision alias on its own cursors, leaving the All tab alone', async () => {
      await findDecisionTab().vm.$emit('next-page');
      await waitForPromises();

      expect(getInboxHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({
          needsDecisionAfter: 'decision-cursor',
          needsDecisionFirst: 20,
          needsDecisionBefore: null,
          needsDecisionLast: null,
          allAfter: null,
          allFirst: 20,
        }),
      );
    });

    it('pages backwards on its own cursors', async () => {
      await findDecisionTab().vm.$emit('prev-page');
      await waitForPromises();

      expect(getInboxHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({
          needsDecisionBefore: mockInboxPageInfo.startCursor,
          needsDecisionLast: 20,
          needsDecisionAfter: null,
          needsDecisionFirst: null,
        }),
      );
    });
  });

  describe('when no session needs a decision', () => {
    const { bindInternalEventDocument } = useMockInternalEventsTracking();

    beforeEach(() => {
      getInboxHandler.mockResolvedValue(buildInboxResponse({ needsDecisionEdges: [] }));
      return createWrapper();
    });

    it('renders the dedicated empty state rather than a no-results message, even though the implicit updatedAfter is set', () => {
      expect(findDecisionTab().props('showEmptyState')).toBe(true);
      expect(findDecisionEmptyState().props()).toMatchObject({
        description: 'When an agent needs a decision from you, it shows up here.',
        svgPath: expect.stringContaining('empty-session-inbox-md'),
        svgHeight: 72,
        compact: false,
        contentClass: 'gl-text-balance',
      });
    });

    it('renders a panel-sized heading below the panel title', () => {
      const heading = findDecisionEmptyState().find('h4');

      expect(heading.text()).toBe('Nothing needs you right now');
      expect(heading.classes()).toContain('gl-heading-4');
    });

    it('offers a View all sessions action', () => {
      expect(findViewAllSessionsButton().text()).toBe('View all sessions');
    });

    it('switches to the All tab from the empty state', async () => {
      await findViewAllSessionsButton().vm.$emit('click');

      expect(findTabs().props('value')).toBe(1);
    });

    it('tracks the `View all sessions` click', async () => {
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      await findViewAllSessionsButton().vm.$emit('click');

      expect(trackEventSpy).toHaveBeenCalledWith(
        'click_view_all_sessions_in_agent_session_inbox',
        {},
        undefined,
      );
    });
  });

  describe('when the search bar emits new search variables', () => {
    beforeEach(async () => {
      await createWrapper();
      await findFilteredSearch().vm.$emit('search-variables-updated', {
        sort: 'CREATED_ASC',
        filters: { statusGroup: 'PAUSED' },
        updatedAfter: null,
      });
      await waitForPromises();
    });

    it('requeries with the new sort and filters', () => {
      expect(getInboxHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({ sort: 'CREATED_ASC', statusGroup: 'PAUSED' }),
      );
    });
  });

  describe('when the search bar filters by project', () => {
    beforeEach(async () => {
      await createWrapper();
      await findFilteredSearch().vm.$emit('search-variables-updated', {
        sort: 'UPDATED_DESC',
        filters: { projectId: 'gid://gitlab/Project/1' },
        updatedAfter: null,
      });
      await waitForPromises();
    });

    it('requeries both tabs scoped to that project', () => {
      expect(getInboxHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({ projectId: 'gid://gitlab/Project/1' }),
      );
    });
  });

  describe('when the search bar filters by project and merge request', () => {
    beforeEach(async () => {
      await createWrapper();
      await findFilteredSearch().vm.$emit('search-variables-updated', {
        sort: 'UPDATED_DESC',
        filters: { projectId: 'gid://gitlab/Project/1', mergeRequestIid: '7' },
        updatedAfter: null,
      });
      await waitForPromises();
    });

    it('requeries both tabs scoped to that merge request', () => {
      expect(getInboxHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({ projectId: 'gid://gitlab/Project/1', mergeRequestIid: '7' }),
      );
    });
  });

  describe('when the search bar filters by a non-numeric merge request', () => {
    beforeEach(async () => {
      await createWrapper();
      getInboxHandler.mockClear();
      await findFilteredSearch().vm.$emit('search-variables-updated', {
        sort: 'UPDATED_DESC',
        filters: { projectId: 'gid://gitlab/Project/1', mergeRequestIid: 'xyz', search: 'needle' },
        updatedAfter: null,
      });
      await waitForPromises();
    });

    it('shows no sessions in either tab', () => {
      expect(findAllTab().props('workflows')).toEqual([]);
      expect(findDecisionTab().props('workflows')).toEqual([]);
    });

    it('does not query again', () => {
      expect(getInboxHandler).not.toHaveBeenCalled();
    });

    describe('and then a numeric merge request is applied', () => {
      beforeEach(async () => {
        await findFilteredSearch().vm.$emit('search-variables-updated', {
          sort: 'UPDATED_DESC',
          filters: { projectId: 'gid://gitlab/Project/1', mergeRequestIid: '7' },
          updatedAfter: null,
        });
        await waitForPromises();
      });

      it('shows sessions again', () => {
        expect(findAllTab().props('workflows')).not.toHaveLength(0);
      });
    });
  });

  describe('pagination on the All tab', () => {
    describe('when next-page is emitted', () => {
      beforeEach(async () => {
        getInboxHandler.mockResolvedValue(
          buildInboxResponse({
            needsDecisionEdges: [],
            allPageInfo: { ...mockInboxPageInfo, hasNextPage: true, endCursor: 'cursor123' },
          }),
        );
        await createWrapper();
        await findAllTab().vm.$emit('next-page');
        await waitForPromises();
      });

      it('requeries with the forward cursor', () => {
        expect(getInboxHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({
            allAfter: 'cursor123',
            allFirst: 20,
            allBefore: null,
            allLast: null,
          }),
        );
      });
    });

    describe('when prev-page is emitted', () => {
      beforeEach(async () => {
        getInboxHandler.mockResolvedValue(
          buildInboxResponse({
            needsDecisionEdges: [],
            allPageInfo: { ...mockInboxPageInfo, hasPreviousPage: true, startCursor: 'cursor456' },
          }),
        );
        await createWrapper();
        await findAllTab().vm.$emit('prev-page');
        await waitForPromises();
      });

      it('requeries with the backward cursor', () => {
        expect(getInboxHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({
            allBefore: 'cursor456',
            allLast: 20,
            allAfter: null,
            allFirst: null,
          }),
        );
      });
    });
  });

  describe('when the tab changes after paginating', () => {
    beforeEach(async () => {
      getInboxHandler.mockResolvedValue(
        buildInboxResponse({
          needsDecisionEdges: [],
          allPageInfo: { ...mockInboxPageInfo, hasNextPage: true, endCursor: 'cursor123' },
        }),
      );
      await createWrapper();
      await findAllTab().vm.$emit('next-page');
      await waitForPromises();
      await findTabs().vm.$emit('input', 0);
      // A search update forces a cache miss so the reset cursor is observable in the variables.
      await findFilteredSearch().vm.$emit('search-variables-updated', {
        sort: 'CREATED_ASC',
        filters: {},
        updatedAfter: null,
      });
      await waitForPromises();
    });

    it('resets pagination on both tabs to the first page', () => {
      expect(getInboxHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({
          sort: 'CREATED_ASC',
          allAfter: null,
          allBefore: null,
          allFirst: 20,
          allLast: null,
          needsDecisionAfter: null,
          needsDecisionBefore: null,
          needsDecisionFirst: 20,
          needsDecisionLast: null,
        }),
      );
    });
  });

  describe('when a filter is applied and then the next page is requested', () => {
    beforeEach(async () => {
      getInboxHandler.mockResolvedValue(
        buildInboxResponse({
          needsDecisionEdges: [],
          allPageInfo: { ...mockInboxPageInfo, hasNextPage: true, endCursor: 'cursor789' },
        }),
      );
      await createWrapper();
      await findFilteredSearch().vm.$emit('search-variables-updated', {
        sort: 'CREATED_ASC',
        filters: { statusGroup: 'PAUSED' },
        updatedAfter: null,
      });
      await waitForPromises();
      await findAllTab().vm.$emit('next-page');
      await waitForPromises();
    });

    it('keeps the sort, the filters and the chat exclusion on the paged request', () => {
      expect(getInboxHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({
          sort: 'CREATED_ASC',
          statusGroup: 'PAUSED',
          type: 'non_foundational_chat_agents',
          allAfter: 'cursor789',
          allFirst: 20,
        }),
      );
    });
  });

  describe('when the query returns sessions', () => {
    beforeEach(() => createWrapper());

    it('lists the needsDecision edges on the decision tab', () => {
      expect(findDecisionTab().props('workflows')).toEqual(mockInboxEdges.map((edge) => edge.node));
    });

    it('lists the all edges on the All tab', () => {
      expect(findAllTab().props('workflows')).toEqual(mockInboxEdges.map((edge) => edge.node));
    });
  });

  describe('CLI sessions in the decision tab', () => {
    const awaitingNode = {
      ...mockInboxEdges[0].node,
      status: 'INPUT_REQUIRED',
      humanStatus: 'input required',
    };
    const idleCliEdge = {
      node: {
        ...awaitingNode,
        id: 'gid://gitlab/DuoWorkflow::Workflow/cli',
        sourceType: 'DUO_CLI_INTERACTIVE',
      },
    };
    const webEdge = {
      node: {
        ...awaitingNode,
        id: 'gid://gitlab/DuoWorkflow::Workflow/web',
        sourceType: null,
      },
    };
    const headlessRunEdge = {
      node: {
        ...awaitingNode,
        id: 'gid://gitlab/DuoWorkflow::Workflow/cli-run',
        sourceType: 'DUO_CLI_RUN',
      },
    };
    const cliApprovalEdge = {
      node: {
        ...awaitingNode,
        id: 'gid://gitlab/DuoWorkflow::Workflow/cli-approval',
        sourceType: 'DUO_CLI_INTERACTIVE',
        status: 'TOOL_CALL_APPROVAL_REQUIRED',
        humanStatus: 'tool call approval required',
      },
    };

    describe('the first request', () => {
      beforeEach(() => createWrapper());

      it('asks the server to leave interactive CLI and IDE source types out of the decision tab', () => {
        expect(getInboxHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            needsDecisionExcludeSourceTypes: [
              'DUO_CLI_INTERACTIVE',
              'DUO_CLI_ACP',
              'IDE_EXTENSION',
            ],
          }),
        );
      });

      it('sends no exclusion for the All tab', () => {
        const requestedVariables = getInboxHandler.mock.calls[0][0];

        expect(requestedVariables).not.toHaveProperty('allExcludeSourceTypes');
        expect(requestedVariables).not.toHaveProperty('excludeSourceTypes');
      });

      // `excludeTypes` matches `workflow_definition`, which CLI and web Duo Developer
      // sessions share, and `environment: WEB` would hide blocked IDE sessions, so
      // neither may be used to filter the query.
      it('adds no excludeTypes or environment argument', () => {
        const requestedVariables = getInboxHandler.mock.calls[0][0];

        expect(requestedVariables).not.toHaveProperty('excludeTypes');
        expect(requestedVariables).not.toHaveProperty('environment');
      });
    });

    describe('a page the server filtered', () => {
      beforeEach(() => {
        getInboxHandler.mockResolvedValue(
          buildInboxResponse({
            needsDecisionEdges: [webEdge, headlessRunEdge, cliApprovalEdge],
            allEdges: [idleCliEdge, webEdge, headlessRunEdge, cliApprovalEdge],
          }),
        );
        return createWrapper();
      });

      it('renders the decision tab rows as returned', () => {
        expect(findDecisionTab().props('workflows')).toEqual([
          webEdge.node,
          headlessRunEdge.node,
          cliApprovalEdge.node,
        ]);
      });

      it('badges the decision tab with the row count', () => {
        expect(findDecisionTabBadge().text()).toBe('3');
      });

      it('still includes the idle CLI row on the All tab', () => {
        expect(findAllTab().props('workflows')).toEqual([
          idleCliEdge.node,
          webEdge.node,
          headlessRunEdge.node,
          cliApprovalEdge.node,
        ]);
      });
    });
  });

  describe('saved session state', () => {
    const SAVED_KEY = 'user-inbox';
    const savedState = {
      sort: 'CREATED_ASC',
      filters: { statusGroup: 'AWAITING_INPUT', search: 'foo' },
      activeTab: 0,
      allPagination: { first: 20, after: 'all-cursor', last: null, before: null },
      needsDecisionPagination: { first: 20, after: 'decision-cursor', last: null, before: null },
      hasInitialWorkflows: true,
    };
    const defaultPagination = { first: 20, after: null, last: null, before: null };

    describe('when nothing is saved', () => {
      beforeEach(() => createWrapper());

      it('reads the inbox key', () => {
        expect(getSessionsQueryVariables).toHaveBeenCalledWith(SAVED_KEY);
        expect(getSessionsQueryVariables).not.toHaveBeenCalledWith('user');
      });

      it('starts from the defaults', () => {
        expect(findTabs().props('value')).toBe(1);
        expect(findFilteredSearch().props('initialSort')).toBe('UPDATED_DESC');
        expect(findFilteredSearch().props('initialFilters')).toEqual({});
        expect(getInboxHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            sort: 'UPDATED_DESC',
            allAfter: null,
            needsDecisionAfter: null,
          }),
        );
      });
    });

    describe('when state is saved', () => {
      beforeEach(() => {
        getSessionsQueryVariables.mockReturnValue({
          ...savedState,
          filters: { ...savedState.filters, updatedAfter: '1999-01-01T00:00:00.000Z' },
        });
        return createWrapper();
      });

      it('queries with the saved sort, filters and pagination', () => {
        expect(getInboxHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            sort: 'CREATED_ASC',
            statusGroup: 'AWAITING_INPUT',
            search: 'foo',
            allAfter: 'all-cursor',
            needsDecisionAfter: 'decision-cursor',
          }),
        );
      });

      it('restores the active tab', () => {
        expect(findTabs().props('value')).toBe(0);
      });

      it('initialises the search bar from the saved sort and filters', () => {
        expect(findFilteredSearch().props('initialSort')).toBe('CREATED_ASC');
        expect(findFilteredSearch().props('initialFilters')).toEqual(savedState.filters);
      });

      it('recomputes the retention cutoff instead of restoring it', () => {
        expect(getInboxHandler).toHaveBeenCalledWith(
          expect.objectContaining({ updatedAfter: '2020-06-06T00:00:00.000Z' }),
        );
      });
    });

    describe('when the restored `Needs a decision` page is empty', () => {
      beforeEach(() => {
        getSessionsQueryVariables.mockReturnValue({ ...savedState, filters: {} });
        getInboxHandler.mockResolvedValue(
          buildInboxResponse({
            needsDecisionEdges: [],
            needsDecisionPageInfo: { ...mockInboxPageInfo, hasPreviousPage: true },
          }),
        );
        return createWrapper();
      });

      it('does not ask the tab for the empty state, so the user can page back', () => {
        expect(findDecisionTab().props('showEmptyState')).toBe(false);
      });
    });

    describe('when the saved filters carry no `updatedAfter`', () => {
      beforeEach(() => {
        getSessionsQueryVariables.mockReturnValue(savedState);
        return createWrapper();
      });

      it('passes the saved filters without `updatedAfter` to the search bar', () => {
        expect(findFilteredSearch().props('initialFilters')).toEqual(savedState.filters);
        expect(findFilteredSearch().props('initialFilters')).not.toHaveProperty('updatedAfter');
      });
    });

    describe('`hasInitialWorkflows`', () => {
      beforeEach(() => {
        getInboxHandler.mockResolvedValue(
          buildInboxResponse({ needsDecisionEdges: [], allEdges: [] }),
        );
      });

      describe('and the flag was saved as true', () => {
        beforeEach(() => {
          getSessionsQueryVariables.mockReturnValue(savedState);
          return createWrapper();
        });

        it('keeps the search bar available', () => {
          expect(findFilteredSearch().props('hasInitialWorkflows')).toBe(true);
        });
      });

      describe('and nothing was saved', () => {
        beforeEach(() => createWrapper());

        it('hides the search bar', () => {
          expect(findFilteredSearch().props('hasInitialWorkflows')).toBe(false);
        });
      });
    });

    describe('saving', () => {
      const emptyFiltersState = {
        sort: 'UPDATED_DESC',
        filters: {},
        activeTab: 1,
        allPagination: defaultPagination,
        needsDecisionPagination: defaultPagination,
        hasInitialWorkflows: true,
      };

      const lastSaved = () => saveSessionsQueryVariables.mock.calls.at(-1);

      beforeEach(() => {
        getInboxHandler.mockResolvedValue(
          buildInboxResponse({
            allPageInfo: { ...mockInboxPageInfo, hasNextPage: true, endCursor: 'all-next' },
            needsDecisionPageInfo: {
              ...mockInboxPageInfo,
              hasNextPage: true,
              endCursor: 'decision-next',
            },
          }),
        );
        return createWrapper();
      });

      it('saves once `hasInitialWorkflows` flips to true', () => {
        expect(lastSaved()).toEqual([SAVED_KEY, emptyFiltersState]);
      });

      describe('after the search variables change', () => {
        beforeEach(async () => {
          findFilteredSearch().vm.$emit('search-variables-updated', {
            sort: 'CREATED_ASC',
            filters: { search: 'foo' },
            updatedAfter: null,
          });
          await waitForPromises();
        });

        it('saves without `updatedAfter`', () => {
          expect(lastSaved()).toEqual([
            SAVED_KEY,
            { ...emptyFiltersState, sort: 'CREATED_ASC', filters: { search: 'foo' } },
          ]);
        });
      });

      describe('after the tab changes', () => {
        beforeEach(async () => {
          findTabs().vm.$emit('input', 0);
          await waitForPromises();
        });

        it('saves the new tab', () => {
          expect(lastSaved()).toEqual([SAVED_KEY, { ...emptyFiltersState, activeTab: 0 }]);
        });
      });

      describe('after paging the `All` tab', () => {
        beforeEach(async () => {
          findAllTab().vm.$emit('next-page');
          await waitForPromises();
        });

        it('saves the new pagination', () => {
          expect(lastSaved()).toEqual([
            SAVED_KEY,
            {
              ...emptyFiltersState,
              allPagination: { after: 'all-next', before: null, first: 20, last: null },
            },
          ]);
        });
      });

      describe('after paging the `Needs a decision` tab', () => {
        beforeEach(async () => {
          findDecisionTab().vm.$emit('next-page');
          await waitForPromises();
        });

        it('saves the new pagination', () => {
          expect(lastSaved()).toEqual([
            SAVED_KEY,
            {
              ...emptyFiltersState,
              needsDecisionPagination: {
                after: 'decision-next',
                before: null,
                first: 20,
                last: null,
              },
            },
          ]);
        });
      });

      it('only uses the inbox key', () => {
        expect(saveSessionsQueryVariables.mock.calls.every(([key]) => key === SAVED_KEY)).toBe(
          true,
        );
      });
    });

    describe('when the restored tab is selected again', () => {
      beforeEach(async () => {
        getSessionsQueryVariables.mockReturnValue(savedState);
        await createWrapper();
        getInboxHandler.mockClear();
        await findTabs().vm.$emit('input', savedState.activeTab);
        await waitForPromises();
      });

      it('keeps the restored pagination', () => {
        expect(findTabs().props('value')).toBe(0);
        expect(getInboxHandler).not.toHaveBeenCalled();
      });
    });

    describe('when a different tab is selected', () => {
      beforeEach(async () => {
        getSessionsQueryVariables.mockReturnValue(savedState);
        await createWrapper();
        await findTabs().vm.$emit('input', INBOX_TAB_ALL);
        await waitForPromises();
      });

      it('resets pagination on both tabs', () => {
        expect(getInboxHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({ allAfter: null, needsDecisionAfter: null }),
        );
      });
    });
  });
});
