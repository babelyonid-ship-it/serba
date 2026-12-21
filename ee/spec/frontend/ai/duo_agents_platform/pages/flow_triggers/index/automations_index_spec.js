import {
  GlButton,
  GlEmptyState,
  GlExperimentBadge,
  GlKeysetPagination,
  GlSprintf,
} from '@gitlab/ui';
import VueApollo from 'vue-apollo';
import Vue, { nextTick } from 'vue';
import VueRouter from 'vue-router';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { createAlert } from '~/alert';
import IndexLayout from '~/vue_shared/components/index_layout.vue';
import ResourceListsEmptyState from '~/vue_shared/components/resource_lists/empty_state.vue';
import ResourceListsLoadingStateList from '~/vue_shared/components/resource_lists/loading_state_list.vue';
import EmptyResult from '~/vue_shared/components/empty_result.vue';
import ConfirmActionModal from '~/vue_shared/components/confirm_action_modal.vue';
import AutomationsIndex from 'ee/ai/duo_agents_platform/pages/flow_triggers/index/automations_index.vue';
import AutomationModal from 'ee/ai/duo_agents_platform/pages/flow_triggers/components/automation_modal.vue';
import AutomationDetailsPanel from 'ee/ai/duo_agents_platform/pages/flow_triggers/index/components/automation_details_panel.vue';
import AutomationRow from 'ee/ai/duo_agents_platform/pages/flow_triggers/index/components/automation_row.vue';
import AutomationsFilteredSearch from 'ee/ai/duo_agents_platform/pages/flow_triggers/index/components/automations_filtered_search.vue';
import getAiFlowTriggers from 'ee/ai/duo_agents_platform/graphql/queries/get_ai_flow_triggers.query.graphql';
import getAutomations from 'ee/ai/duo_agents_platform/graphql/queries/get_automations.query.graphql';
import getAutomationsCount from 'ee/ai/duo_agents_platform/graphql/queries/get_automations_count.query.graphql';
import AutomationsStats from 'ee/ai/duo_agents_platform/pages/flow_triggers/index/components/automations_stats.vue';
import ScheduledTriggersDisabledAlert from 'ee/ai/duo_agents_platform/components/common/scheduled_triggers_disabled_alert.vue';
import getAiFlowTriggerRunStats from 'ee/ai/duo_agents_platform/graphql/queries/get_ai_flow_trigger_run_stats.query.graphql';
import deleteAiFlowTriggerMutation from 'ee/ai/duo_agents_platform/graphql/mutations/delete_ai_flow_trigger.mutation.graphql';
import updateAiFlowTriggerMutation from 'ee/ai/duo_agents_platform/graphql/mutations/update_ai_flow_trigger.mutation.graphql';
import {
  FLOW_TRIGGERS_INDEX_ROUTE,
  FLOW_TRIGGERS_SHOW_ROUTE,
} from 'ee/ai/duo_agents_platform/router/constants';
import {
  DUO_AGENT_PLATFORM_POLLING_INTERVAL,
  FLOW_TRIGGER_TYPE_SCHEDULE,
} from 'ee/ai/duo_agents_platform/constants';
import {
  mockAiFlowTriggerRunStatsResponse,
  mockAutomationFactory,
  mockDeleteTriggerResponse,
  mockUpdateTriggerActiveResponse,
  mockUpdateTriggerActiveErrorResponse,
} from '../mocks';

Vue.use(VueApollo);
Vue.use(VueRouter);
jest.mock('~/alert');

const mockTrigger = mockAutomationFactory();

const pageInfo = {
  hasNextPage: true,
  hasPreviousPage: false,
  startCursor: 'start',
  endCursor: 'end',
  __typename: 'PageInfo',
};

const automationsResponse = (nodes = [mockTrigger]) => ({
  data: {
    project: {
      id: 'gid://gitlab/Project/1000000',
      aiFlowTriggers: { nodes, pageInfo, __typename: 'AiFlowTriggerConnection' },
      __typename: 'Project',
    },
  },
});

const automationByIdResponse = (nodes) => ({
  data: {
    project: {
      id: 'gid://gitlab/Project/1000000',
      aiFlowTriggers: { nodes, __typename: 'AiFlowTriggerConnection' },
      __typename: 'Project',
    },
  },
});

const countResponse = (count, eventCount = 0) => ({
  data: {
    project: {
      id: 'gid://gitlab/Project/1000000',
      aiFlowTriggers: { count, __typename: 'AiFlowTriggerConnection' },
      eventAutomations: { count: eventCount, __typename: 'AiFlowTriggerConnection' },
      __typename: 'Project',
    },
  },
});

const defaultVariables = {
  projectPath: 'myProject',
  kind: 'SCHEDULED',
  active: null,
  eventType: null,
  lastRunStatus: null,
  search: null,
  sort: 'LAST_RUN_DESC',
  first: 20,
  last: null,
  after: null,
  before: null,
};

describe('AutomationsIndex', () => {
  let wrapper;
  let router;

  const mockToast = { show: jest.fn() };
  const queryHandler = jest.fn();
  const automationHandler = jest.fn();
  const countHandler = jest.fn();
  const statsHandler = jest.fn();
  const deleteHandler = jest.fn();
  const updateHandler = jest.fn();

  const findIndexLayout = () => wrapper.findComponent(IndexLayout);
  const findNewAutomationButton = () => wrapper.findComponentByTestId('new-automation-button');
  const findLoadingState = () => wrapper.findComponent(ResourceListsLoadingStateList);
  const findEmptyState = () => wrapper.findComponent(ResourceListsEmptyState);
  const findKindEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findKindEmptyStateButton = () => findKindEmptyState().findComponent(GlButton);
  const findBetaBadge = () => findKindEmptyState().findComponent(GlExperimentBadge);
  const findCannotCreateNote = () => wrapper.findByTestId('cannot-create-note');
  const findTriggersRenamedNote = () => wrapper.findByTestId('triggers-renamed-note');
  const findRows = () => wrapper.findAllComponents(AutomationRow);
  const findStats = () => wrapper.findComponent(AutomationsStats);
  const findConfirmModal = () => wrapper.findComponent(ConfirmActionModal);
  const findPanel = () => wrapper.findComponent(AutomationDetailsPanel);
  const findFilteredSearch = () => wrapper.findComponent(AutomationsFilteredSearch);
  const findEmptyResult = () => wrapper.findComponent(EmptyResult);
  const findPagination = () => wrapper.findComponent(GlKeysetPagination);
  const findModal = () => wrapper.findComponent(AutomationModal);
  const findScheduledTriggersDisabledAlert = () =>
    wrapper.findComponent(ScheduledTriggersDisabledAlert);

  const allAbilities = {
    createAiFlowTrigger: true,
    updateAiFlowTrigger: true,
    deleteAiFlowTrigger: true,
    readAiCatalogFlow: true,
    readAiCatalogThirdPartyFlow: true,
    createAiCatalogThirdPartyFlow: true,
  };

  const createComponent = async ({ glAbilities = allAbilities, query } = {}) => {
    if (query) await router.push({ query });
    wrapper = shallowMountExtended(AutomationsIndex, {
      router,
      attachTo: document.body,
      apolloProvider: createMockApollo([
        [getAutomations, queryHandler],
        [getAiFlowTriggers, automationHandler],
        [getAutomationsCount, countHandler],
        [getAiFlowTriggerRunStats, statsHandler],
        [deleteAiFlowTriggerMutation, deleteHandler],
        [updateAiFlowTriggerMutation, updateHandler],
      ]),
      provide: { projectPath: 'myProject', glAbilities },
      mocks: { $toast: mockToast },
      stubs: {
        IndexLayout: stubComponent(IndexLayout, {
          template: '<div><slot name="actions"></slot><slot></slot></div>',
        }),
        ResourceListsEmptyState,
        AutomationsStats,
        GlEmptyState,
        GlSprintf,
      },
    });
  };

  beforeEach(() => {
    router = new VueRouter({
      mode: 'abstract',
      routes: [
        { path: '/', name: FLOW_TRIGGERS_INDEX_ROUTE, component: AutomationsIndex },
        { path: '/:id(\\d+)', name: FLOW_TRIGGERS_SHOW_ROUTE, component: AutomationsIndex },
      ],
    });
    queryHandler.mockResolvedValue(automationsResponse());
    automationHandler.mockResolvedValue(automationByIdResponse([mockTrigger]));
    countHandler.mockResolvedValue(countResponse(1));
    statsHandler.mockResolvedValue(mockAiFlowTriggerRunStatsResponse());
    deleteHandler.mockResolvedValue(mockDeleteTriggerResponse);
    updateHandler.mockResolvedValue(mockUpdateTriggerActiveResponse);
  });

  it('renders the loading state while fetching', () => {
    createComponent();

    expect(findLoadingState().exists()).toBe(true);
    expect(findRows()).toHaveLength(0);
    expect(findStats().exists()).toBe(false);
  });

  it('renders a row for each automation', async () => {
    createComponent();
    await waitForPromises();

    expect(queryHandler).toHaveBeenCalledWith(defaultVariables);
    expect(findRows().at(0).props()).toEqual({
      automation: mockTrigger,
      isToggling: false,
      isSelected: false,
    });
    expect(findPanel().exists()).toBe(false);
    expect(findStats().exists()).toBe(true);
    expect(findEmptyState().exists()).toBe(false);
  });

  describe('when there are no automations', () => {
    beforeEach(async () => {
      countHandler.mockResolvedValue(countResponse(0));
      createComponent();
      await waitForPromises();
    });

    it('renders the empty state with a "New automation" button', () => {
      expect(findEmptyState().props()).toMatchObject({
        title: 'No automations yet',
        description:
          'Run a flow on a schedule, or run a flow or external agent when something happens in your project.',
      });
      expect(findStats().exists()).toBe(false);
      expect(findEmptyState().findComponent(GlButton).props('variant')).toBe('confirm');
      expect(findEmptyState().findComponent(GlButton).text()).toBe('New automation');
    });
  });

  it('reports a count query failure to Sentry', async () => {
    jest.spyOn(Sentry, 'captureException');
    const error = new Error();
    countHandler.mockRejectedValue(error);
    createComponent();
    await waitForPromises();

    expect(Sentry.captureException).toHaveBeenCalledWith(
      expect.objectContaining({ networkError: error }),
    );
  });

  describe('when the query fails', () => {
    beforeEach(async () => {
      queryHandler.mockRejectedValue(new Error());
      createComponent();
      await waitForPromises();
    });

    it('creates an alert', () => {
      expect(createAlert).toHaveBeenCalledWith({
        message: 'Failed to fetch automations',
        captureError: true,
        error: expect.any(Error),
      });
    });
  });

  describe('scheduled automations disabled alert', () => {
    describe('when one automation is scheduled', () => {
      beforeEach(async () => {
        queryHandler.mockResolvedValue(
          automationsResponse([
            mockAutomationFactory({ eventTypes: [FLOW_TRIGGER_TYPE_SCHEDULE.valueInt] }),
          ]),
        );
        await createComponent();
        await waitForPromises();
      });

      it('reports a schedule on the page', () => {
        expect(findScheduledTriggersDisabledAlert().props('scheduled')).toBe(true);
      });
    });

    describe('when nothing on the page is scheduled', () => {
      beforeEach(async () => {
        await createComponent();
        await waitForPromises();
      });

      it('reports no schedule', () => {
        expect(findScheduledTriggersDisabledAlert().props('scheduled')).toBe(false);
      });
    });
  });

  describe('polling', () => {
    const advancePollInterval = async () => {
      jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL);
      await waitForPromises();
    };

    it('polls while an automation is running, then stops once none are', async () => {
      queryHandler
        .mockResolvedValueOnce(automationsResponse([mockAutomationFactory({ runningCount: 1 })]))
        .mockResolvedValue(automationsResponse());
      createComponent();
      await waitForPromises();

      await advancePollInterval();
      await advancePollInterval();

      expect(queryHandler).toHaveBeenCalledTimes(2);
    });

    describe('when a poll fails', () => {
      beforeEach(async () => {
        queryHandler
          .mockResolvedValueOnce(automationsResponse([mockAutomationFactory({ runningCount: 1 })]))
          .mockRejectedValue(new Error());
        createComponent();
        await waitForPromises();

        await advancePollInterval();
        await advancePollInterval();
        await advancePollInterval();
      });

      it('stops polling', () => {
        expect(createAlert).toHaveBeenCalledTimes(1);
        expect(queryHandler).toHaveBeenCalledTimes(2);
      });
    });

    describe('when no automation is running', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();

        await advancePollInterval();
      });

      it('does not poll', () => {
        expect(queryHandler).toHaveBeenCalledTimes(1);
      });
    });
  });

  describe('page heading', () => {
    it('renders the title and description', () => {
      createComponent();

      expect(findIndexLayout().props()).toMatchObject({
        heading: 'Automations',
        description:
          'Run a flow on a schedule, or run a flow or external agent when something happens in your project.',
      });
    });
  });

  describe('"New automation" button', () => {
    it('renders beside the page title', () => {
      createComponent();

      expect(findNewAutomationButton().props('variant')).toBe('confirm');
      expect(findNewAutomationButton().text()).toBe('New automation');
    });

    it('opens the modal to create an automation', async () => {
      createComponent();
      expect(findModal().exists()).toBe(false);

      findNewAutomationButton().vm.$emit('click');
      await nextTick();

      expect(findModal().props('automation')).toBeNull();
    });

    it('does not render beside the title or in the empty state without the abilities', async () => {
      countHandler.mockResolvedValue(countResponse(0));
      createComponent({ glAbilities: {} });
      await waitForPromises();

      expect(findNewAutomationButton().exists()).toBe(false);
      expect(findEmptyState().findComponent(GlButton).exists()).toBe(false);
    });

    it('does not render without the ability to manage automations', async () => {
      countHandler.mockResolvedValue(countResponse(0));
      createComponent({
        glAbilities: {
          ...allAbilities,
          createAiFlowTrigger: false,
          updateAiFlowTrigger: false,
          deleteAiFlowTrigger: false,
        },
      });
      await waitForPromises();

      expect(findNewAutomationButton().exists()).toBe(false);
      expect(findEmptyState().findComponent(GlButton).exists()).toBe(false);
      expect(findCannotCreateNote().text()).toBe(
        'To create an automation, ask a user with the Maintainer or Owner role.',
      );
    });
  });

  describe('when a row asks to edit', () => {
    it('opens the modal with the automation, then closes it once hidden', async () => {
      createComponent();
      await waitForPromises();

      findRows().at(0).vm.$emit('edit', mockTrigger);
      await nextTick();

      expect(findModal().props('automation')).toEqual(mockTrigger);

      findModal().vm.$emit('saved');
      await waitForPromises();

      expect(queryHandler).toHaveBeenCalledTimes(2);
      expect(countHandler).toHaveBeenCalledTimes(2);

      findModal().vm.$emit('hidden');
      await nextTick();

      expect(findModal().exists()).toBe(false);
    });
  });

  describe('filters', () => {
    it('renders the filtered search with the defaults', async () => {
      createComponent();
      await waitForPromises();

      expect(findFilteredSearch().props()).toEqual({
        kind: 'scheduled',
        filters: {},
        sort: 'LAST_RUN_DESC',
      });
    });

    it('queries with the valid filters from the route query', async () => {
      await createComponent({
        query: {
          kind: 'event',
          status: 'off',
          event: 'mention',
          last_run: 'never',
          search: 'weekly',
          sort: 'TOTAL_RUNS_ASC',
        },
      });
      await waitForPromises();

      expect(queryHandler).toHaveBeenCalledWith({
        ...defaultVariables,
        kind: 'EVENT',
        active: false,
        eventType: 'MENTION',
        lastRunStatus: 'NEVER',
        search: 'weekly',
        sort: 'TOTAL_RUNS_ASC',
      });
    });

    it('does not offer skipped as a filter until the backend enum value is deployed', async () => {
      await createComponent({ query: { last_run: 'skipped' } });
      await waitForPromises();

      expect(queryHandler).toHaveBeenCalledWith(expect.objectContaining({ lastRunStatus: null }));
    });

    it('caps the search at the backend limit', async () => {
      await createComponent({ query: { search: 'a'.repeat(300) } });
      await waitForPromises();

      expect(queryHandler).toHaveBeenCalledWith({ ...defaultVariables, search: 'a'.repeat(255) });
    });

    it('ignores invalid values and the event for the scheduled kind', async () => {
      await createComponent({
        query: { kind: 'other', status: 'maybe', event: 'mention', last_run: 'BAD', sort: 'BAD' },
      });
      await waitForPromises();

      expect(queryHandler).toHaveBeenCalledWith(defaultVariables);
    });

    describe('when no automations match', () => {
      beforeEach(async () => {
        queryHandler.mockResolvedValue(automationsResponse([]));
        await createComponent({ query: { search: 'nothing' } });
        await waitForPromises();
      });

      it('renders the no results state', () => {
        expect(findEmptyResult().props('type')).toBe('filter');
        expect(findFilteredSearch().exists()).toBe(true);
        expect(findKindEmptyState().exists()).toBe(false);
      });
    });
  });

  describe('when the selected kind has no automations', () => {
    const createEmptyKind = async ({ kind, eventCount = 1, glAbilities = allAbilities }) => {
      queryHandler.mockResolvedValue(automationsResponse([]));
      countHandler.mockResolvedValue(countResponse(1, eventCount));
      await createComponent({ glAbilities, query: kind && { kind } });
      await waitForPromises();
    };

    describe('on the scheduled kind', () => {
      beforeEach(() => createEmptyKind({}));

      it('explains scheduled automations, marked as beta', () => {
        expect(findKindEmptyState().text()).toContain('Automate routine work on a schedule');
        expect(findKindEmptyState().props('description')).toBe(
          'Run a flow on a schedule, from every 15 minutes to monthly. Use scheduled automations for routine work like issue triage.',
        );
        expect(findBetaBadge().props('type')).toBe('beta');
        expect(findFilteredSearch().exists()).toBe(true);
      });

      it('flags the scheduled kind to the disabled-schedules alert', () => {
        expect(findScheduledTriggersDisabledAlert().props('scheduled')).toBe(true);
      });

      it('opens the modal with a schedule', async () => {
        findKindEmptyStateButton().vm.$emit('click');
        await nextTick();

        expect(findModal().props()).toMatchObject({ automation: null, startMode: 'scheduled' });
      });

      it('tells people looking for triggers where to find them', () => {
        expect(findTriggersRenamedNote().text()).toBe(
          "Looking for triggers? They're now called event-based automations. Find them under Event.",
        );
      });
    });

    describe('on the event kind', () => {
      beforeEach(() => createEmptyKind({ kind: 'event' }));

      it('explains event-based automations, without a beta badge or the triggers note', () => {
        expect(findKindEmptyState().text()).toContain('Automate work triggered by events');
        expect(findKindEmptyState().props('description')).toBe(
          'Run a flow or external agent when something happens, like when a user creates an issue or a pipeline fails.',
        );
        expect(findBetaBadge().exists()).toBe(false);
        expect(findTriggersRenamedNote().exists()).toBe(false);
        expect(findScheduledTriggersDisabledAlert().props('scheduled')).toBe(false);
      });

      it('opens the modal with an event', async () => {
        findKindEmptyStateButton().vm.$emit('click');
        await nextTick();

        expect(findModal().props('startMode')).toBe('event');
      });
    });

    describe('when the project has no event-based automations', () => {
      beforeEach(() => createEmptyKind({ eventCount: 0 }));

      it('does not show the triggers note', () => {
        expect(findTriggersRenamedNote().exists()).toBe(false);
      });
    });

    describe('without the ability to create automations', () => {
      beforeEach(() => createEmptyKind({ glAbilities: { readAiCatalogFlow: true } }));

      it('says who can create automations instead of offering to create one', () => {
        expect(findKindEmptyStateButton().exists()).toBe(false);
        expect(findCannotCreateNote().text()).toBe(
          'To create an automation, ask a user with the Maintainer or Owner role.',
        );
        expect(findTriggersRenamedNote().exists()).toBe(false);
      });
    });
  });

  describe('pagination', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
      findPagination().vm.$emit('next');
      await waitForPromises();
    });

    it('fetches the next page', () => {
      expect(findPagination().props()).toMatchObject({ hasNextPage: true, endCursor: 'end' });
      expect(queryHandler).toHaveBeenLastCalledWith({ ...defaultVariables, after: 'end' });
    });

    describe('when the filters change', () => {
      beforeEach(async () => {
        router.replace({ query: { status: 'on' } });
        await waitForPromises();
      });

      it('returns to the first page', () => {
        expect(queryHandler).toHaveBeenLastCalledWith({ ...defaultVariables, active: true });
        expect(queryHandler).toHaveBeenCalledTimes(3);
      });
    });

    describe('when a later page comes back empty', () => {
      beforeEach(async () => {
        queryHandler.mockResolvedValueOnce(automationsResponse([]));
        findPagination().vm.$emit('prev');
        await waitForPromises();
      });

      it('returns to the first page', () => {
        expect(queryHandler).toHaveBeenLastCalledWith(defaultVariables);
        expect(findRows()).toHaveLength(1);
      });
    });

    describe('when a details panel opens', () => {
      beforeEach(async () => {
        router.push({ name: FLOW_TRIGGERS_SHOW_ROUTE, params: { id: 1 } });
        await waitForPromises();
      });

      it('stays on the page', () => {
        expect(findPanel().exists()).toBe(true);
        expect(queryHandler).toHaveBeenCalledTimes(2);
      });
    });
  });

  describe('when an automation is toggled', () => {
    const toggle = async () => {
      createComponent();
      await waitForPromises();
      findRows().at(0).vm.$emit('toggle', { id: mockTrigger.id, active: false });
    };

    it('shows the loading state on the row, then a toast', async () => {
      await toggle();
      await Vue.nextTick();

      expect(findRows().at(0).props('isToggling')).toBe(true);

      await waitForPromises();

      expect(updateHandler).toHaveBeenCalledWith({ input: { id: mockTrigger.id, active: false } });
      expect(mockToast.show).toHaveBeenCalledWith('Automation turned off');
      expect(findRows().at(0).props('isToggling')).toBe(false);
      expect(queryHandler).toHaveBeenCalledTimes(1);
    });

    describe('when a status filter is set', () => {
      beforeEach(async () => {
        await createComponent({ query: { status: 'on' } });
        await waitForPromises();
        findRows().at(0).vm.$emit('toggle', { id: mockTrigger.id, active: false });
        await waitForPromises();
      });

      it('refetches the list', () => {
        expect(queryHandler).toHaveBeenCalledTimes(2);
      });
    });

    it('creates an alert with the returned errors', async () => {
      updateHandler.mockResolvedValue(mockUpdateTriggerActiveErrorResponse);
      await toggle();
      await waitForPromises();

      expect(createAlert).toHaveBeenCalledWith({ message: 'Trigger could not be updated' });
      expect(mockToast.show).not.toHaveBeenCalled();
      expect(findRows().at(0).props('isToggling')).toBe(false);
    });

    describe('when the request fails', () => {
      beforeEach(async () => {
        updateHandler.mockRejectedValue(new Error('Network error'));
        await toggle();
        await waitForPromises();
      });

      it('creates an alert with the generic message', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message: 'Failed to update automation.',
          error: expect.any(Error),
          captureError: true,
        });
      });
    });
  });

  describe('when an automation is deleted', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
      findRows().at(0).vm.$emit('delete', mockTrigger.id);
      await Vue.nextTick();
    });

    it('deletes the automation after confirmation and shows a toast', async () => {
      expect(findConfirmModal().props('title')).toBe('Delete automation');

      findConfirmModal().props('actionFn')();
      await waitForPromises();

      expect(deleteHandler).toHaveBeenCalledWith({ id: mockTrigger.id });
      expect(queryHandler).toHaveBeenCalledTimes(2);
      expect(countHandler).toHaveBeenCalledTimes(2);
      expect(statsHandler).toHaveBeenCalledTimes(2);
      expect(mockToast.show).toHaveBeenCalledWith('Automation deleted successfully.');
      expect(findConfirmModal().exists()).toBe(false);
    });

    describe('when the delete fails', () => {
      beforeEach(async () => {
        deleteHandler.mockRejectedValue(new Error());

        findConfirmModal().props('actionFn')();
        await waitForPromises();
      });

      it('creates an alert', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message: 'Failed to delete automation.',
          captureError: true,
          error: expect.any(Error),
        });
        expect(findConfirmModal().exists()).toBe(false);
      });
    });
  });

  describe('automation details panel', () => {
    const secondTrigger = mockAutomationFactory({
      id: 'gid://gitlab/Ai::FlowTrigger/2',
      description: 'Second trigger',
    });

    beforeEach(() => {
      queryHandler.mockResolvedValue(automationsResponse([mockTrigger, secondTrigger]));
      automationHandler.mockImplementation(({ ids }) =>
        Promise.resolve(
          automationByIdResponse([mockTrigger, secondTrigger].filter(({ id }) => ids.includes(id))),
        ),
      );
    });

    describe('when the route changes to another automation', () => {
      beforeEach(async () => {
        await router.push('/1?foo=bar');
        createComponent();
        await waitForPromises();
        router.push('/2?foo=bar');
        await waitForPromises();
      });

      it('opens the panel for that automation', () => {
        expect(findPanel().props('automation')).toEqual(secondTrigger);
        expect(findRows().at(0).props('isSelected')).toBe(false);
        expect(findRows().at(1).props('isSelected')).toBe(true);
      });

      it('removes the automation from the URL on close and focuses the row', async () => {
        const rowButton = document.createElement('button');
        rowButton.dataset.automationId = secondTrigger.id;
        findRows().at(1).element.appendChild(rowButton);

        findPanel().vm.$emit('close');
        await waitForPromises();

        expect(router.currentRoute.path).toBe('/');
        expect(router.currentRoute.query).toEqual({ foo: 'bar' });
        expect(findPanel().exists()).toBe(false);
        expect(document.activeElement).toBe(rowButton);
      });
    });

    describe('with a deep link to an automation', () => {
      beforeEach(async () => {
        await router.push('/2');
        createComponent();
        await waitForPromises();
      });

      it('opens the panel', () => {
        expect(findPanel().props('automation')).toEqual(secondTrigger);
      });

      it('requests the last run of the automation', () => {
        expect(automationHandler).toHaveBeenCalledWith(
          expect.objectContaining({ withLastRun: true }),
        );
      });

      describe('when the next page does not include the automation', () => {
        beforeEach(async () => {
          queryHandler.mockResolvedValue(
            automationsResponse([mockAutomationFactory({ id: 'gid://gitlab/Ai::FlowTrigger/3' })]),
          );
          findPagination().vm.$emit('next');
          await waitForPromises();
        });

        it('keeps the panel open', () => {
          expect(router.currentRoute.path).toBe('/2');
          expect(findPanel().props('automation')).toMatchObject({ id: secondTrigger.id });
        });
      });

      describe('when the automation is deleted', () => {
        beforeEach(async () => {
          queryHandler.mockResolvedValue(automationsResponse());
          findRows().at(1).vm.$emit('delete', secondTrigger.id);
          await nextTick();
          findConfirmModal().props('actionFn')();
          await waitForPromises();
        });

        it('removes the automation from the URL', () => {
          expect(router.currentRoute.path).toBe('/');
        });
      });
    });

    describe('with a deep link to an unknown automation', () => {
      beforeEach(async () => {
        await router.push('/999');
        createComponent();
        await waitForPromises();
      });

      it('removes the automation from the URL', () => {
        expect(router.currentRoute.path).toBe('/');
        expect(findPanel().exists()).toBe(false);
      });
    });
  });
});
