import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlTabs, GlTab } from '@gitlab/ui';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import StateNavTabs from 'ee/ai/duo_agents_platform/components/catalog/state_nav_tabs.vue';
import AiCatalogListWrapper from 'ee/ai/catalog/components/ai_catalog_list_wrapper.vue';
import AiCatalogConfiguredItemsWrapper from 'ee/ai/duo_agents_platform/components/catalog/ai_catalog_configured_items_wrapper.vue';
import projectAiCatalogTabItemsQuery from 'ee/ai/duo_agents_platform/graphql/queries/get_project_catalog_items.query.graphql';
import projectAiCatalogItemsQuery from 'ee/ai/duo_agents_platform/graphql/queries/get_project_items.query.graphql';
import groupAiCatalogItemsQuery from 'ee/ai/duo_agents_platform/graphql/queries/get_group_catalog_items.query.graphql';
import aiCatalogConfiguredItemsQuery from 'ee/ai/catalog/graphql/queries/ai_catalog_configured_items.query.graphql';
import deleteAiCatalogItemConsumer from 'ee/ai/catalog/graphql/mutations/delete_ai_catalog_item_consumer.mutation.graphql';
import {
  mockAgentsWithConfig,
  mockFlowsWithConfigs,
  mockPageInfo,
  mockConfiguredItemsEmptyResponse,
  mockAiCatalogItemConsumerDeleteResponse,
  mockAiCatalogItemConsumerDeleteErrorResponse,
  withoutAuthorAvatar,
} from 'ee_jest/ai/catalog/mock_data';
import {
  AI_CATALOG_TYPE_AGENT,
  AI_CATALOG_TYPE_FLOW,
  AI_CATALOG_CONSUMER_KIND_DIRECT,
  AI_CATALOG_CONSUMER_KIND_INHERITANCE,
  TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_MANAGED,
  TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_CATALOG,
  TRACK_EVENT_TYPE_AGENT,
  TRACK_EVENT_TYPE_FLOW,
} from 'ee/ai/catalog/constants';
import { sprintf } from '~/locale';
import { AGENT_MESSAGES, FLOW_MESSAGES } from 'ee/ai/catalog/messages';
import { itemTypeDisabledAlertLink } from 'ee/ai/catalog/utils';
import {
  mockProjectAgentsResponse,
  mockProjectFlowsResponse,
  mockProjectCatalogTabAgentsResponse,
  mockProjectCatalogTabFlowsResponse,
  mockGroupCatalogAgentsResponse,
  mockGroupCatalogFlowsResponse,
  mockGroupItemConsumer,
} from '../../mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

describe('StateNavTabs', () => {
  let wrapper;
  let mockApollo;

  const { bindInternalEventDocument } = useMockInternalEventsTracking();

  let mockRoute;
  let mockRouter;

  const mockToast = { show: jest.fn() };

  const mockProjectId = 1;
  const mockRootGroupId = 10000;
  const mockProjectPath = 'test-group/test-project';
  const mockGroupPath = 'test-group';
  const mockGroupId = 20000;

  const setupRouteMock = (initialQuery = {}) => {
    // eslint-disable-next-line no-restricted-properties
    mockRoute = Vue.observable({ query: { ...initialQuery } });
    mockRouter = {
      push: jest.fn(({ query }) => {
        mockRoute.query = { ...query };
      }),
      replace: jest.fn(),
    };
  };

  const TYPE_CONFIGS = [
    {
      label: 'agents',
      itemType: AI_CATALOG_TYPE_AGENT,
      projectQuery: projectAiCatalogItemsQuery,
      catalogQuery: projectAiCatalogTabItemsQuery,
      projectQueryResponse: mockProjectAgentsResponse,
      catalogQueryResponse: mockProjectCatalogTabAgentsResponse,
      groupQueryResponse: mockGroupCatalogAgentsResponse,
      items: mockAgentsWithConfig,
      explorePathKey: 'exploreAiCatalogAgentsPath',
      explorePath: '/explore/ai-catalog/agents',
      managedTestId: 'managed-agents-list',
      catalogTestId: 'catalog-agents-list',
      trackLabel: TRACK_EVENT_TYPE_AGENT,
      emptyStateTitle: 'Use agents in your project.',
      emptyStateDescription: 'Use agents to automate tasks and answer questions.',
      groupEmptyStateTitle: 'Use agents in your group.',
      groupDisabledToast: 'Agent disabled in this group.',
      disableErrorTitle: 'Failed to disable agent',
      itemTypes: ['AGENT', 'THIRD_PARTY_FLOW'],
      messages: AGENT_MESSAGES,
    },
    {
      label: 'flows',
      itemType: AI_CATALOG_TYPE_FLOW,
      projectQuery: projectAiCatalogItemsQuery,
      catalogQuery: projectAiCatalogTabItemsQuery,
      projectQueryResponse: mockProjectFlowsResponse,
      catalogQueryResponse: mockProjectCatalogTabFlowsResponse,
      groupQueryResponse: mockGroupCatalogFlowsResponse,
      items: mockFlowsWithConfigs,
      explorePathKey: 'exploreAiCatalogFlowsPath',
      explorePath: '/explore/ai-catalog/flows',
      managedTestId: 'managed-flows-list',
      catalogTestId: 'catalog-flows-list',
      trackLabel: TRACK_EVENT_TYPE_FLOW,
      emptyStateTitle: 'Use flows in your project.',
      emptyStateDescription: 'Flows use multiple agents to complete tasks automatically.',
      groupEmptyStateTitle: 'Use flows in your group.',
      groupDisabledToast: 'Flow disabled in this group.',
      disableErrorTitle: 'Failed to disable flow',
      itemTypes: ['FLOW'],
      messages: FLOW_MESSAGES,
    },
  ];

  describe.each(TYPE_CONFIGS)('with $label itemType', (config) => {
    let mockProjectQueryHandler;
    let mockCatalogQueryHandler;
    let mockGroupQueryHandler;
    let mockConfiguredItemsQueryHandler;
    let mockDeleteItemConsumerHandler;

    const defaultEmptyState = {
      title: config.emptyStateTitle,
      description: config.emptyStateDescription,
      buttonText: 'Explore the AI Catalog',
      buttonHref: null,
    };

    const createComponent = ({
      provide = {},
      routeQuery = {},
      glFeatures = {},
      groupQueryHandler = jest.fn().mockResolvedValue(config.groupQueryResponse),
      deleteItemConsumerHandler = jest
        .fn()
        .mockResolvedValue(mockAiCatalogItemConsumerDeleteResponse),
    } = {}) => {
      setupRouteMock(routeQuery);
      mockProjectQueryHandler = jest.fn().mockResolvedValue(config.projectQueryResponse);
      mockCatalogQueryHandler = jest.fn().mockResolvedValue(config.catalogQueryResponse);
      mockGroupQueryHandler = groupQueryHandler;
      mockDeleteItemConsumerHandler = deleteItemConsumerHandler;
      mockConfiguredItemsQueryHandler = jest
        .fn()
        .mockResolvedValue(mockConfiguredItemsEmptyResponse);

      mockApollo = createMockApollo([
        [aiCatalogConfiguredItemsQuery, mockConfiguredItemsQueryHandler],
        [config.projectQuery, mockProjectQueryHandler],
        [config.catalogQuery, mockCatalogQueryHandler],
        [groupAiCatalogItemsQuery, mockGroupQueryHandler],
        [deleteAiCatalogItemConsumer, mockDeleteItemConsumerHandler],
      ]);

      wrapper = shallowMountExtended(StateNavTabs, {
        apolloProvider: mockApollo,
        propsData: { itemType: config.itemType },
        provide: {
          isProjectNamespace: true,
          projectId: mockProjectId,
          projectPath: mockProjectPath,
          [config.explorePathKey]: config.explorePath,
          rootGroupId: mockRootGroupId,
          glFeatures: {
            aiCatalogThirdPartyFlows: config.itemType === AI_CATALOG_TYPE_AGENT,
            ...glFeatures,
          },
          ...provide,
        },
        mocks: { $route: mockRoute, $router: mockRouter, $toast: mockToast },
        stubs: {
          GlTab: stubComponent(GlTab, { template: '<div><slot name="title" /><slot /></div>' }),
        },
      });
    };

    const findConfiguredItemsWrapper = () => wrapper.findComponent(AiCatalogConfiguredItemsWrapper);
    const findManagedList = () => wrapper.findComponentByTestId(config.managedTestId);
    const findCatalogList = () => wrapper.findComponentByTestId(config.catalogTestId);
    // The group list is the root element, so findComponentByTestId would resolve to StateNavTabs itself.
    const findGroupCatalogList = () => wrapper.findComponent(AiCatalogListWrapper);
    const findTabs = () => wrapper.findComponent(GlTabs);
    const findAllTabs = () => wrapper.findAllComponents(GlTab);

    describe('Enabled tab (project namespace)', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders AiCatalogConfiguredItemsWrapper with correct props', () => {
        expect(findConfiguredItemsWrapper().props()).toMatchObject({
          emptyState: {
            title: config.emptyStateTitle,
            description: config.emptyStateDescription,
            buttonText: 'Explore the AI Catalog',
            buttonHref: null,
          },
          itemTypes: config.itemTypes,
        });
      });

      it('passes project disable confirm copy in the item type config', () => {
        expect(
          findConfiguredItemsWrapper().props('itemTypeConfig').disableActionItem,
        ).toMatchObject({
          text: 'Disable',
          confirmTitle: sprintf(config.messages.disable.confirmTitleTemplate, {
            namespaceType: 'project',
          }),
          confirmMessage: config.messages.disable.confirmMessageProject,
        });
      });

      describe('when empty state button is clicked', () => {
        it('switches to the Catalog tab', async () => {
          findConfiguredItemsWrapper().vm.$emit('empty-state-click');
          await nextTick();

          expect(findTabs().props('value')).toBe(2);
        });
      });

      it('re-emits errors from the wrapper', () => {
        const error = { title: 'Error title', errors: ['Something went wrong'] };
        findConfiguredItemsWrapper().vm.$emit('error', error);

        expect(wrapper.emitted('error')).toEqual([[error]]);
      });
    });

    describe('free-tier credits empty state', () => {
      if (config.itemType === AI_CATALOG_TYPE_AGENT) {
        it('shows credits copy and a Buy credits primary CTA for users who can purchase', () => {
          createComponent({
            provide: {
              onFreePlan: true,
              canPurchaseCredits: true,
              buyCreditsPath: '/buy-credits',
              learnAboutCreditsPath: '/docs/credits',
            },
          });

          expect(findConfiguredItemsWrapper().props('emptyState')).toEqual({
            title: 'Automate tasks with agents',
            description:
              "Buy credits to start using agents or browse the AI Catalog to see what's available.",
            primaryButtonText: 'Buy credits',
            primaryButtonHref: '/buy-credits',
            primaryButtonTrackingLabel: 'buy_credits',
            buttonText: 'Explore the AI Catalog',
            buttonHref: null,
            buttonTrackingLabel: 'explore_ai_catalog',
            trackingEvent: 'click_ai_agents_empty_state_cta',
          });
        });

        it('shows a Learn about credits primary CTA for users who cannot purchase', () => {
          createComponent({
            provide: {
              onFreePlan: true,
              canPurchaseCredits: false,
              buyCreditsPath: '/buy-credits',
              learnAboutCreditsPath: '/docs/credits',
            },
          });

          expect(findConfiguredItemsWrapper().props('emptyState')).toMatchObject({
            description:
              "Agents run on credits. Ask your group Owner to buy credits, or browse the AI Catalog to see what's available.",
            primaryButtonText: 'Learn about credits',
            primaryButtonHref: '/docs/credits',
            primaryButtonTrackingLabel: 'learn_about_credits',
          });
        });
      } else {
        it('keeps the default empty state on a free plan for non-agent item types', () => {
          createComponent({
            provide: {
              onFreePlan: true,
              canPurchaseCredits: true,
              buyCreditsPath: '/buy-credits',
              learnAboutCreditsPath: '/docs/credits',
            },
          });

          expect(findConfiguredItemsWrapper().props('emptyState')).toEqual(defaultEmptyState);
        });
      }

      it('keeps the default empty state for paid namespaces', () => {
        createComponent({ provide: { onFreePlan: false } });

        expect(findConfiguredItemsWrapper().props('emptyState')).toEqual(defaultEmptyState);
      });
    });

    describe('Managed tab', () => {
      const baseVariables = {
        projectPath: mockProjectPath,
        allAvailable: false,
        search: '',
        projectId: `gid://gitlab/Project/${mockProjectId}`,
        groupId: `gid://gitlab/Group/${mockRootGroupId}`,
        after: null,
        before: null,
        first: 20,
        last: null,
      };

      beforeEach(() => {
        createComponent();
        findTabs().vm.$emit('input', 1);
      });

      describe('personal project (no rootGroupId)', () => {
        describe('when rootGroupId is null', () => {
          it('does not throw an error and skips the query', async () => {
            createComponent({ provide: { rootGroupId: null } });
            expect(() => findTabs().vm.$emit('input', 1)).not.toThrow();
            await waitForPromises();

            expect(mockProjectQueryHandler).not.toHaveBeenCalled();
          });
        });
      });

      it('shows loading state initially then renders items', async () => {
        expect(findManagedList().props('isLoading')).toBe(true);

        await waitForPromises();

        expect(findManagedList().props('items')).toMatchObject(
          config.items.map((item) => withoutAuthorAvatar(item)),
        );
        expect(findManagedList().props('isLoading')).toBe(false);
      });

      it('passes empty state props to the list', async () => {
        await waitForPromises();

        expect(findManagedList().props('emptyState')).toEqual(defaultEmptyState);
      });

      it('passes pageInfo to the list', async () => {
        await waitForPromises();

        expect(findManagedList().props('pageInfo')).toMatchObject(mockPageInfo);
      });

      describe('when empty state click is emitted', () => {
        it('switches to Catalog tab', async () => {
          await waitForPromises();
          findManagedList().vm.$emit('empty-state-click');
          await nextTick();

          expect(findTabs().props('value')).toBe(2);
        });
      });

      describe('pagination', () => {
        beforeEach(() => waitForPromises());

        it('refetches with next-page cursor', async () => {
          findManagedList().vm.$emit('next-page');
          await nextTick();

          expect(mockProjectQueryHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({
              ...baseVariables,
              after: mockPageInfo.endCursor,
              before: null,
              first: 20,
              last: null,
            }),
          );
        });

        it('refetches with prev-page cursor', async () => {
          findManagedList().vm.$emit('prev-page');
          await nextTick();

          expect(mockProjectQueryHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({
              ...baseVariables,
              before: mockPageInfo.startCursor,
              after: null,
              first: null,
              last: 20,
            }),
          );
        });
      });

      describe('search', () => {
        beforeEach(() => waitForPromises());

        describe('when filter is submitted', () => {
          it('refetches with search term', async () => {
            findManagedList().vm.$emit('filter', { search: 'test item' });
            await nextTick();

            expect(mockProjectQueryHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({ search: 'test item' }),
            );
          });
        });

        describe('when filter is emitted with empty search', () => {
          it('refetches with empty search', async () => {
            findManagedList().vm.$emit('filter', { search: 'test item' });
            await nextTick();

            findManagedList().vm.$emit('filter', {});
            await nextTick();

            expect(mockProjectQueryHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({ search: '' }),
            );
          });
        });

        describe('when switching tabs', () => {
          it('preserves search term', async () => {
            findManagedList().vm.$emit('filter', { search: 'persisted search' });
            await nextTick();

            findAllTabs().at(0).vm.$emit('click');
            await nextTick();

            expect(mockProjectQueryHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({ search: 'persisted search' }),
            );
          });
        });

        it.each`
          description              | filters                    | expectedSearch
          ${'filter is submitted'} | ${{ search: 'test item' }} | ${'test item'}
          ${'search is cleared'}   | ${{}}                      | ${''}
        `('resets pagination for $description', async ({ filters, expectedSearch }) => {
          findManagedList().vm.$emit('next-page');
          await nextTick();

          findManagedList().vm.$emit('filter', filters);
          await nextTick();

          expect(mockProjectQueryHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({
              after: null,
              before: null,
              first: 20,
              last: null,
              search: expectedSearch,
            }),
          );
        });
      });

      describe('sort', () => {
        beforeEach(() => waitForPromises());

        it('passes sort: null to managed query by default (catalog priority)', () => {
          expect(mockProjectQueryHandler).toHaveBeenCalledWith(
            expect.objectContaining({ sort: null }),
          );
        });

        it('passes empty initialSortBy prop to managed list by default', () => {
          expect(findManagedList().props('initialSortBy')).toBe('');
        });

        describe('when sort emits USAGE_COUNT_DESC', () => {
          it('refetches with USAGE_COUNT_DESC', async () => {
            findManagedList().vm.$emit('sort', 'USAGE_COUNT_DESC');
            await nextTick();

            expect(mockProjectQueryHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({ sort: 'USAGE_COUNT_DESC' }),
            );
          });
        });

        describe('when sort emits USAGE_COUNT_ASC', () => {
          it('refetches with USAGE_COUNT_ASC', async () => {
            findManagedList().vm.$emit('sort', 'USAGE_COUNT_ASC');
            await nextTick();

            expect(mockProjectQueryHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({ sort: 'USAGE_COUNT_ASC' }),
            );
          });
        });

        describe('when sort emits CATALOG_PRIORITY', () => {
          it('resets to CATALOG_PRIORITY and null sort', async () => {
            findManagedList().vm.$emit('sort', 'USAGE_COUNT_DESC');
            await nextTick();

            mockProjectQueryHandler.mockClear();

            findManagedList().vm.$emit('sort', 'CATALOG_PRIORITY');
            await nextTick();

            expect(findManagedList().props('initialSortBy')).toBe('');
            expect(mockProjectQueryHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({ sort: null }),
            );
          });
        });

        describe('when sort is emitted', () => {
          it('resets pagination', async () => {
            findManagedList().vm.$emit('next-page');
            await nextTick();

            findManagedList().vm.$emit('sort', 'STAR_COUNT_DESC');
            await nextTick();

            expect(mockProjectQueryHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({
                after: null,
                before: null,
                first: 20,
                last: null,
                sort: 'STAR_COUNT_DESC',
              }),
            );
          });
        });
      });
    });

    describe('Catalog tab', () => {
      it('renders the catalog list', async () => {
        createComponent();
        findTabs().vm.$emit('input', 2);
        await waitForPromises();

        expect(findCatalogList().exists()).toBe(true);
      });

      it('fetches catalog items', async () => {
        createComponent();
        findTabs().vm.$emit('input', 2);
        await waitForPromises();

        expect(mockCatalogQueryHandler).toHaveBeenCalled();
      });

      it('scopes the catalog query to the current project', async () => {
        createComponent();
        findTabs().vm.$emit('input', 2);
        await waitForPromises();

        expect(mockCatalogQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({ projectPath: mockProjectPath }),
        );
      });

      describe('when catalog query fails', () => {
        it('emits an error', async () => {
          createComponent();
          mockCatalogQueryHandler.mockRejectedValueOnce(new Error('Query failed'));
          findTabs().vm.$emit('input', 2);
          await waitForPromises();

          expect(wrapper.emitted('error')).toEqual([
            [{ errors: [config.messages.index.errorMessage] }],
          ]);
        });
      });

      describe('sort', () => {
        beforeEach(async () => {
          createComponent();
          findTabs().vm.$emit('input', 2);
          await waitForPromises();
        });

        it('passes sort: null to catalog query by default (catalog priority)', () => {
          expect(mockCatalogQueryHandler).toHaveBeenCalledWith(
            expect.objectContaining({ sort: null }),
          );
        });

        it('passes empty initialSortBy prop to catalog list by default', () => {
          expect(findCatalogList().props('initialSortBy')).toBe('');
        });

        describe('when sort emits STAR_COUNT_DESC', () => {
          it('refetches with STAR_COUNT_DESC', async () => {
            findCatalogList().vm.$emit('sort', 'STAR_COUNT_DESC');
            await nextTick();

            expect(mockCatalogQueryHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({ sort: 'STAR_COUNT_DESC' }),
            );
          });
        });

        describe('when sort emits STAR_COUNT_ASC', () => {
          it('refetches with STAR_COUNT_ASC', async () => {
            findCatalogList().vm.$emit('sort', 'STAR_COUNT_ASC');
            await nextTick();

            expect(mockCatalogQueryHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({ sort: 'STAR_COUNT_ASC' }),
            );
          });
        });

        describe('when sort emits CATALOG_PRIORITY', () => {
          it('resets to CATALOG_PRIORITY and null sort', async () => {
            findCatalogList().vm.$emit('sort', 'STAR_COUNT_DESC');
            await nextTick();

            mockCatalogQueryHandler.mockClear();

            findCatalogList().vm.$emit('sort', 'CATALOG_PRIORITY');
            await nextTick();

            expect(findCatalogList().props('initialSortBy')).toBe('');
            expect(mockCatalogQueryHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({ sort: null }),
            );
          });
        });

        describe('when sort is emitted', () => {
          it('resets pagination', async () => {
            findCatalogList().vm.$emit('next-page');
            await nextTick();

            findCatalogList().vm.$emit('sort', 'STAR_COUNT_DESC');
            await nextTick();

            expect(mockCatalogQueryHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({
                after: null,
                before: null,
                first: 20,
                last: null,
                sort: 'STAR_COUNT_DESC',
              }),
            );
          });
        });
      });
    });

    describe('URL tab state', () => {
      describe('when no tab query param is present', () => {
        it('initializes the Enabled tab', () => {
          createComponent();

          expect(findTabs().props('value')).toBe(0);
        });
      });

      it('initializes the Managed tab from ?tab=managed', () => {
        createComponent({ routeQuery: { tab: 'managed' } });

        expect(findTabs().props('value')).toBe(1);
      });

      it('initializes the Catalog tab from ?tab=catalog', () => {
        createComponent({ routeQuery: { tab: 'catalog' } });

        expect(findTabs().props('value')).toBe(2);
      });

      describe('when ?tab= is an unknown value', () => {
        it('falls back to the Enabled tab', () => {
          createComponent({ routeQuery: { tab: 'bogus' } });

          expect(findTabs().props('value')).toBe(0);
        });
      });

      describe('when not in project namespace', () => {
        it('does not write tab query', async () => {
          createComponent({ provide: { isProjectNamespace: false } });
          await nextTick();

          expect(mockRouter.push).not.toHaveBeenCalled();
        });
      });

      describe('when the Managed tab is activated', () => {
        it('pushes ?tab=managed', () => {
          createComponent();
          findTabs().vm.$emit('input', 1);

          expect(mockRouter.push).toHaveBeenCalledWith({ query: { tab: 'managed' } });
        });
      });

      describe('when the Catalog tab is activated', () => {
        it('pushes ?tab=catalog', () => {
          createComponent();
          findTabs().vm.$emit('input', 2);

          expect(mockRouter.push).toHaveBeenCalledWith({ query: { tab: 'catalog' } });
        });
      });

      describe('when the Enabled tab is activated from another tab', () => {
        it('removes the tab query', () => {
          createComponent({ routeQuery: { tab: 'managed' } });
          findTabs().vm.$emit('input', 0);

          expect(mockRouter.push).toHaveBeenCalledWith({ query: {} });
        });
      });

      describe('when the active tab is re-clicked', () => {
        it('does not push', () => {
          createComponent({ routeQuery: { tab: 'managed' } });
          findTabs().vm.$emit('input', 1);

          expect(mockRouter.push).not.toHaveBeenCalled();
        });
      });

      it('reactively follows external changes to $route.query.tab', async () => {
        createComponent();
        mockRoute.query = { tab: 'catalog' };
        await nextTick();

        expect(findTabs().props('value')).toBe(2);
      });
    });

    describe('when custom item type is deactivated in duo settings', () => {
      const duoSettingPath = '/groups/gitlab-duo/-/edit#js-gitlab-duo-settings';

      beforeEach(() => {
        createComponent({
          provide: {
            duoSettings: {
              duoCustomAgentsEnabled: false,
              duoCustomFlowsEnabled: false,
              duoExternalAgentsEnabled: true,
              duoSettingsPath: duoSettingPath,
            },
          },
        });
      });

      it('passes disabledItemTypeMessages prop to Enabled and Managed tabs', () => {
        expect(findConfiguredItemsWrapper().props('disabledItemTypeMessages')).toEqual([
          itemTypeDisabledAlertLink(config.messages.index.itemTypeDisabledAlert, duoSettingPath),
        ]);

        expect(findManagedList().props('disabledItemTypeMessages')).toEqual([
          itemTypeDisabledAlertLink(config.messages.index.itemTypeDisabledAlert, duoSettingPath),
        ]);
      });
    });

    describe('tracking', () => {
      describe('Managed tab', () => {
        it(`tracks ${TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_MANAGED} on click`, () => {
          createComponent();
          const { trackEventSpy } = bindInternalEventDocument(wrapper.element);
          findAllTabs().at(1).vm.$emit('click');

          expect(trackEventSpy).toHaveBeenCalledWith(
            TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_MANAGED,
            { label: config.trackLabel },
            undefined,
          );
        });

        it(`does not re-track ${TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_MANAGED} if already active`, async () => {
          createComponent({ routeQuery: { tab: 'managed' } });
          await nextTick();
          const { trackEventSpy } = bindInternalEventDocument(wrapper.element);
          findAllTabs().at(1).vm.$emit('click');

          expect(trackEventSpy).not.toHaveBeenCalledWith(
            TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_MANAGED,
            { label: config.trackLabel },
            undefined,
          );
        });
      });

      describe('Catalog tab', () => {
        it(`tracks ${TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_CATALOG} on click`, () => {
          createComponent();
          const { trackEventSpy } = bindInternalEventDocument(wrapper.element);
          findAllTabs().at(2).vm.$emit('click');

          expect(trackEventSpy).toHaveBeenCalledWith(
            TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_CATALOG,
            { label: config.trackLabel },
            undefined,
          );
        });

        it(`does not re-track ${TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_CATALOG} if already active`, async () => {
          createComponent({ routeQuery: { tab: 'catalog' } });
          await nextTick();
          const { trackEventSpy } = bindInternalEventDocument(wrapper.element);
          findAllTabs().at(2).vm.$emit('click');

          expect(trackEventSpy).not.toHaveBeenCalledWith(
            TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_CATALOG,
            { label: config.trackLabel },
            undefined,
          );
        });
      });
    });

    describe('group namespace', () => {
      beforeEach(() => {
        createComponent({ provide: { isProjectNamespace: false, isGroupNamespace: true } });
      });

      it('does not render tabs', () => {
        expect(findTabs().exists()).toBe(false);
      });

      it('renders configured items wrapper without tabs', () => {
        expect(findConfiguredItemsWrapper().exists()).toBe(true);
      });

      it('passes group disable confirm copy in the item type config', () => {
        expect(
          findConfiguredItemsWrapper().props('itemTypeConfig').disableActionItem,
        ).toMatchObject({
          confirmTitle: sprintf(config.messages.disable.confirmTitleTemplate, {
            namespaceType: 'group',
          }),
          confirmMessage: config.messages.disable.confirmMessageGroup,
        });
      });

      it('passes explore href to the configured items wrapper', () => {
        expect(findConfiguredItemsWrapper().props('emptyState').buttonHref).toBe(
          config.explorePath,
        );
      });

      it('passes group-specific empty state title', () => {
        expect(findConfiguredItemsWrapper().props('emptyState').title).toBe(
          config.groupEmptyStateTitle,
        );
      });

      it('does not render the group catalog list', () => {
        expect(findGroupCatalogList().exists()).toBe(false);
      });

      it('does not fetch group catalog items', async () => {
        await waitForPromises();

        expect(mockGroupQueryHandler).not.toHaveBeenCalled();
      });
    });

    describe('group namespace with aiCatalogGroupInheritedConsumers enabled', () => {
      const createGroupComponent = ({ groupQueryHandler, deleteItemConsumerHandler } = {}) =>
        createComponent({
          groupQueryHandler,
          deleteItemConsumerHandler,
          provide: {
            isProjectNamespace: false,
            isGroupNamespace: true,
            groupPath: mockGroupPath,
            groupId: mockGroupId,
            projectId: null,
            projectPath: null,
          },
          glFeatures: { aiCatalogGroupInheritedConsumers: true },
        });

      it('renders the group catalog list instead of the configured items wrapper', () => {
        createGroupComponent();

        expect(findGroupCatalogList().exists()).toBe(true);
        expect(findConfiguredItemsWrapper().exists()).toBe(false);
        expect(findTabs().exists()).toBe(false);
      });

      it('shows loading state initially then renders items', async () => {
        createGroupComponent();

        expect(findGroupCatalogList().props('isLoading')).toBe(true);

        await waitForPromises();

        expect(findGroupCatalogList().props()).toMatchObject({
          isLoading: false,
          pageInfo: mockPageInfo,
        });
        expect(findGroupCatalogList().props('items')).toHaveLength(
          config.groupQueryResponse.data.group.aiCatalogItems.nodes.length,
        );
      });

      it('passes configurationForGroup to the list as itemConsumer', async () => {
        createGroupComponent();
        await waitForPromises();

        findGroupCatalogList()
          .props('items')
          .forEach((item) => {
            expect(item.itemConsumer).toEqual(mockGroupItemConsumer);
            expect(item).not.toHaveProperty('configurationForGroup');
          });
      });

      it('fetches group catalog items scoped to the group', async () => {
        createGroupComponent();
        await waitForPromises();

        expect(mockGroupQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            groupPath: mockGroupPath,
            groupId: `gid://gitlab/Group/${mockGroupId}`,
            itemTypes: config.itemTypes,
            search: '',
            sort: null,
            first: 20,
          }),
        );
      });

      it('does not fetch project queries', async () => {
        createGroupComponent();
        await waitForPromises();

        expect(mockProjectQueryHandler).not.toHaveBeenCalled();
        expect(mockCatalogQueryHandler).not.toHaveBeenCalled();
      });

      describe('when group catalog query fails', () => {
        it('shows error message', async () => {
          createGroupComponent({
            groupQueryHandler: jest.fn().mockRejectedValue(new Error('Query failed')),
          });
          await waitForPromises();

          expect(wrapper.emitted('error')).toEqual([
            [{ errors: [config.messages.index.errorMessage] }],
          ]);
        });
      });

      describe('when filter is submitted', () => {
        it('refetches with search term', async () => {
          createGroupComponent();
          await waitForPromises();

          findGroupCatalogList().vm.$emit('filter', { search: 'test item' });
          await waitForPromises();

          expect(mockGroupQueryHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ search: 'test item' }),
          );
        });
      });

      describe('when enablement filter is submitted', () => {
        it('refetches with enabledBy', async () => {
          createGroupComponent();
          await waitForPromises();

          findGroupCatalogList().vm.$emit('filter', { 'enabled-by': ['INHERITANCE'] });
          await waitForPromises();

          expect(mockGroupQueryHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ enabledBy: ['INHERITANCE'] }),
          );
          expect(findGroupCatalogList().props('enabledBy')).toEqual(['INHERITANCE']);
        });
      });

      describe('when enablement filter is removed', () => {
        it('clears enabledBy', async () => {
          createGroupComponent();
          await waitForPromises();

          findGroupCatalogList().vm.$emit('filter', { 'enabled-by': ['INHERITANCE'] });
          await waitForPromises();
          findGroupCatalogList().vm.$emit('filter', {});
          await waitForPromises();

          expect(mockGroupQueryHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ enabledBy: null }),
          );
        });
      });

      describe('when sort is emitted', () => {
        it('refetches with sort value', async () => {
          createGroupComponent();
          await waitForPromises();

          findGroupCatalogList().vm.$emit('sort', 'STAR_COUNT_DESC');
          await waitForPromises();

          expect(mockGroupQueryHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ sort: 'STAR_COUNT_DESC' }),
          );
        });
      });

      it('refetches with next-page cursor', async () => {
        createGroupComponent();
        await waitForPromises();

        findGroupCatalogList().vm.$emit('next-page');
        await waitForPromises();

        expect(mockGroupQueryHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({ after: mockPageInfo.endCursor, before: null }),
        );
      });

      it('refetches with prev-page cursor', async () => {
        createGroupComponent();
        await waitForPromises();

        findGroupCatalogList().vm.$emit('prev-page');
        await nextTick();

        expect(mockGroupQueryHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({
            before: mockPageInfo.startCursor,
            after: null,
          }),
        );
      });

      describe('disabling an item', () => {
        const disableFirstItem = () => {
          const [item] = findGroupCatalogList().props('items');
          return findGroupCatalogList().props('disableFn')(item);
        };

        describe('when the mutation succeeds', () => {
          beforeEach(async () => {
            createGroupComponent();
            await waitForPromises();
            await disableFirstItem();
            await waitForPromises();
          });

          it('calls the delete consumer mutation with the item consumer id', () => {
            expect(mockDeleteItemConsumerHandler).toHaveBeenCalledWith({
              id: 'gid://gitlab/Ai::Catalog::ItemConsumer/1',
            });
          });

          it('shows a success toast', () => {
            expect(mockToast.show).toHaveBeenCalledWith(config.groupDisabledToast);
          });

          it('refetches the group catalog items', () => {
            expect(mockGroupQueryHandler).toHaveBeenCalledTimes(2);
          });

          it('does not emit an error', () => {
            expect(wrapper.emitted('error')).toBeUndefined();
          });
        });

        describe('when the mutation returns errors', () => {
          beforeEach(async () => {
            createGroupComponent({
              deleteItemConsumerHandler: jest
                .fn()
                .mockResolvedValue(mockAiCatalogItemConsumerDeleteErrorResponse),
            });
            await waitForPromises();
            await disableFirstItem();
          });

          it('emits the errors', () => {
            expect(wrapper.emitted('error')).toEqual([
              [
                {
                  title: config.disableErrorTitle,
                  errors: ['You do not have permission to disable this item.'],
                },
              ],
            ]);
          });

          it('does not show a toast', () => {
            expect(mockToast.show).not.toHaveBeenCalled();
          });
        });

        describe('when the mutation fails', () => {
          beforeEach(async () => {
            createGroupComponent({
              deleteItemConsumerHandler: jest.fn().mockRejectedValue(new Error('Request failed')),
            });
            await waitForPromises();
            await disableFirstItem();
          });

          it('emits the error message', () => {
            expect(wrapper.emitted('error')).toEqual([
              [{ title: config.disableErrorTitle, errors: ['Request failed'] }],
            ]);
          });

          it('does not show a toast', () => {
            expect(mockToast.show).not.toHaveBeenCalled();
          });

          it('reports the error to Sentry', () => {
            expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
          });
        });
      });
    });
  });

  describe('AGENT-specific behavior', () => {
    const directConsumer = { consumerKind: AI_CATALOG_CONSUMER_KIND_DIRECT };

    let mockProjectAgentsQueryHandler;
    let mockCatalogAgentsQueryHandler;
    let mockConfiguredItemsQueryHandler;

    const createAgentComponent = ({ provide = {} } = {}) => {
      setupRouteMock();
      mockProjectAgentsQueryHandler = jest.fn().mockResolvedValue(mockProjectAgentsResponse);
      mockCatalogAgentsQueryHandler = jest
        .fn()
        .mockResolvedValue(mockProjectCatalogTabAgentsResponse);
      mockConfiguredItemsQueryHandler = jest
        .fn()
        .mockResolvedValue(mockConfiguredItemsEmptyResponse);

      mockApollo = createMockApollo([
        [aiCatalogConfiguredItemsQuery, mockConfiguredItemsQueryHandler],
        [projectAiCatalogTabItemsQuery, mockCatalogAgentsQueryHandler],
        [projectAiCatalogItemsQuery, mockProjectAgentsQueryHandler],
      ]);

      wrapper = shallowMountExtended(StateNavTabs, {
        apolloProvider: mockApollo,
        propsData: { itemType: AI_CATALOG_TYPE_AGENT },
        provide: {
          isProjectNamespace: true,
          projectId: mockProjectId,
          projectPath: mockProjectPath,
          exploreAiCatalogAgentsPath: '/explore/ai-catalog/agents',
          rootGroupId: mockRootGroupId,
          glFeatures: { aiCatalogThirdPartyFlows: true },
          ...provide,
        },
        mocks: { $route: mockRoute, $router: mockRouter },
        stubs: {
          GlTab: stubComponent(GlTab, { template: '<div><slot name="title" /><slot /></div>' }),
        },
      });
    };

    const findTabs = () => wrapper.findComponent(GlTabs);
    const findManagedList = () => wrapper.findComponentByTestId('managed-agents-list');

    describe('itemTypes query variable', () => {
      describe('when feature flag is enabled', () => {
        it('includes AGENT and THIRD_PARTY_FLOW', async () => {
          createAgentComponent({ provide: { glFeatures: { aiCatalogThirdPartyFlows: true } } });
          findTabs().vm.$emit('input', 1);
          await waitForPromises();

          expect(mockProjectAgentsQueryHandler).toHaveBeenCalledWith(
            expect.objectContaining({ itemTypes: ['AGENT', 'THIRD_PARTY_FLOW'] }),
          );
        });
      });

      describe('when feature flag is disabled', () => {
        it('only includes AGENT', async () => {
          createAgentComponent({ provide: { glFeatures: { aiCatalogThirdPartyFlows: false } } });
          findTabs().vm.$emit('input', 1);
          await waitForPromises();

          expect(mockProjectAgentsQueryHandler).toHaveBeenCalledWith(
            expect.objectContaining({ itemTypes: ['AGENT'] }),
          );
        });
      });

      it('includes itemTypes in catalog query', async () => {
        createAgentComponent({ provide: { glFeatures: { aiCatalogThirdPartyFlows: true } } });
        findTabs().vm.$emit('input', 2);
        await waitForPromises();

        expect(mockCatalogAgentsQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({ itemTypes: ['AGENT', 'THIRD_PARTY_FLOW'] }),
        );
      });
    });

    describe('isUpdateAvailable calculation', () => {
      beforeEach(async () => {
        createAgentComponent();
        findTabs().vm.$emit('input', 1);
        await nextTick();
        await waitForPromises();
      });

      describe('when latest and pinned versions differ', () => {
        it('marks item as update available', () => {
          expect(findManagedList().props('items')[0].isUpdateAvailable).toBe(true);
        });
      });

      describe('when latest and pinned versions match', () => {
        it('marks item as not update available', () => {
          expect(findManagedList().props('items')[1].isUpdateAvailable).toBe(false);
        });
      });

      it('computes isUpdateAvailable for all items in the list', () => {
        const items = findManagedList().props('items');
        items.forEach((item) => {
          expect(item).toHaveProperty('isUpdateAvailable');
        });
      });
    });

    describe('showActionItem', () => {
      describe('when user lacks adminAiCatalogItemConsumer permission', () => {
        it('returns false', () => {
          createAgentComponent({ provide: { glAbilities: { adminAiCatalogItemConsumer: false } } });
          const { showActionItem } = wrapper.vm.itemTypeConfigEnabled.disableActionItem;

          expect(showActionItem({ foundational: false, itemConsumer: directConsumer })).toBe(false);
        });
      });

      it('returns false for foundational items even if user has permission', () => {
        createAgentComponent({ provide: { glAbilities: { adminAiCatalogItemConsumer: true } } });
        const { showActionItem } = wrapper.vm.itemTypeConfigEnabled.disableActionItem;

        expect(showActionItem({ foundational: true, itemConsumer: directConsumer })).toBe(false);
      });

      describe('when user has permission and item is not foundational', () => {
        it('returns true', () => {
          createAgentComponent({ provide: { glAbilities: { adminAiCatalogItemConsumer: true } } });
          const { showActionItem } = wrapper.vm.itemTypeConfigEnabled.disableActionItem;

          expect(showActionItem({ foundational: false, itemConsumer: directConsumer })).toBe(true);
        });
      });
    });
  });

  describe('FLOW-specific behavior', () => {
    const directConsumer = { consumerKind: AI_CATALOG_CONSUMER_KIND_DIRECT };
    const groupConsumer = { consumerKind: AI_CATALOG_CONSUMER_KIND_INHERITANCE };

    let mockProjectFlowsQueryHandler;
    let mockCatalogFlowsQueryHandler;
    let mockConfiguredItemsQueryHandler;

    const createFlowComponent = ({ provide = {} } = {}) => {
      setupRouteMock();
      mockProjectFlowsQueryHandler = jest.fn().mockResolvedValue(mockProjectFlowsResponse);
      mockCatalogFlowsQueryHandler = jest
        .fn()
        .mockResolvedValue(mockProjectCatalogTabFlowsResponse);
      mockConfiguredItemsQueryHandler = jest
        .fn()
        .mockResolvedValue(mockConfiguredItemsEmptyResponse);

      mockApollo = createMockApollo([
        [aiCatalogConfiguredItemsQuery, mockConfiguredItemsQueryHandler],
        [projectAiCatalogTabItemsQuery, mockCatalogFlowsQueryHandler],
        [projectAiCatalogItemsQuery, mockProjectFlowsQueryHandler],
      ]);

      wrapper = shallowMountExtended(StateNavTabs, {
        apolloProvider: mockApollo,
        propsData: { itemType: AI_CATALOG_TYPE_FLOW },
        provide: {
          isProjectNamespace: true,
          projectId: mockProjectId,
          projectPath: mockProjectPath,
          exploreAiCatalogFlowsPath: '/explore/ai-catalog/flows',
          rootGroupId: mockRootGroupId,
          ...provide,
        },
        mocks: { $route: mockRoute, $router: mockRouter },
        stubs: {
          GlTab: stubComponent(GlTab, { template: '<div><slot name="title" /><slot /></div>' }),
        },
      });
    };

    const findTabs = () => wrapper.findComponent(GlTabs);

    describe('itemTypes query variable', () => {
      it('includes itemTypes in managed query', async () => {
        createFlowComponent();
        findTabs().vm.$emit('input', 1);
        await waitForPromises();

        expect(mockProjectFlowsQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({ itemTypes: ['FLOW'] }),
        );
      });

      it('includes itemTypes in catalog query', async () => {
        createFlowComponent();
        findTabs().vm.$emit('input', 2);
        await waitForPromises();

        expect(mockCatalogFlowsQueryHandler).toHaveBeenCalledWith(
          expect.objectContaining({ itemTypes: ['FLOW'] }),
        );
      });
    });

    describe('showActionItem', () => {
      describe('when user lacks adminAiCatalogItemConsumer permission', () => {
        it('returns false', () => {
          createFlowComponent({ provide: { glAbilities: { adminAiCatalogItemConsumer: false } } });
          const { showActionItem } = wrapper.vm.itemTypeConfigEnabled.disableActionItem;

          expect(showActionItem({ foundational: false, itemConsumer: directConsumer })).toBe(false);
        });
      });

      describe('when user has permission', () => {
        it('returns true for foundational items at the project level', () => {
          createFlowComponent({ provide: { glAbilities: { adminAiCatalogItemConsumer: true } } });
          const { showActionItem } = wrapper.vm.itemTypeConfigEnabled.disableActionItem;

          expect(
            showActionItem({
              itemType: AI_CATALOG_TYPE_FLOW,
              foundational: true,
              itemConsumer: directConsumer,
            }),
          ).toBe(true);
        });
      });

      it('returns false for foundational items at the group level even if user has permission', () => {
        createFlowComponent({
          provide: {
            isProjectNamespace: false,
            isGroupNamespace: true,
            glAbilities: { adminAiCatalogItemConsumer: true },
          },
        });
        const { showActionItem } = wrapper.vm.itemTypeConfigEnabled.disableActionItem;

        expect(
          showActionItem({
            itemType: AI_CATALOG_TYPE_FLOW,
            foundational: true,
            itemConsumer: groupConsumer,
          }),
        ).toBe(false);
      });

      it('returns true for non-foundational items at the group level if user has permission', () => {
        createFlowComponent({
          provide: {
            isProjectNamespace: false,
            isGroupNamespace: true,
            glAbilities: { adminAiCatalogItemConsumer: true },
          },
        });
        const { showActionItem } = wrapper.vm.itemTypeConfigEnabled.disableActionItem;

        expect(showActionItem({ foundational: false, itemConsumer: groupConsumer })).toBe(true);
      });

      it('returns true for non-foundational items if user has permission', () => {
        createFlowComponent({ provide: { glAbilities: { adminAiCatalogItemConsumer: true } } });
        const { showActionItem } = wrapper.vm.itemTypeConfigEnabled.disableActionItem;

        expect(showActionItem({ foundational: false, itemConsumer: directConsumer })).toBe(true);
      });

      describe.each`
        namespace    | provide                                                  | consumerKind                            | expected
        ${'project'} | ${{ isProjectNamespace: true }}                          | ${AI_CATALOG_CONSUMER_KIND_DIRECT}      | ${true}
        ${'project'} | ${{ isProjectNamespace: true }}                          | ${AI_CATALOG_CONSUMER_KIND_INHERITANCE} | ${false}
        ${'group'}   | ${{ isProjectNamespace: false, isGroupNamespace: true }} | ${AI_CATALOG_CONSUMER_KIND_INHERITANCE} | ${true}
        ${'group'}   | ${{ isProjectNamespace: false, isGroupNamespace: true }} | ${AI_CATALOG_CONSUMER_KIND_DIRECT}      | ${false}
      `('in a $namespace namespace', ({ provide, consumerKind, expected }) => {
        beforeEach(() => {
          createFlowComponent({
            provide: { ...provide, glAbilities: { adminAiCatalogItemConsumer: true } },
          });
        });

        it(`returns ${expected} if consumerKind is ${consumerKind}`, () => {
          const { showActionItem } = wrapper.vm.itemTypeConfigEnabled.disableActionItem;

          expect(showActionItem({ foundational: false, itemConsumer: { consumerKind } })).toBe(
            expected,
          );
        });
      });

      describe('when the item has no consumer', () => {
        it('returns false', () => {
          createFlowComponent({ provide: { glAbilities: { adminAiCatalogItemConsumer: true } } });
          const { showActionItem } = wrapper.vm.itemTypeConfigEnabled.disableActionItem;

          expect(showActionItem({ foundational: false, itemConsumer: null })).toBe(false);
        });
      });
    });
  });
});
