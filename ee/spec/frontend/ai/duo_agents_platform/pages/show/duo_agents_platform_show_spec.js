import Vue, { nextTick, reactive } from 'vue';
import VueApollo from 'vue-apollo';
import { ApolloClient } from '@apollo/client/core';
import { createMockSubscription } from 'mock-apollo-client';

import DuoAgentsPlatformShow from 'ee/ai/duo_agents_platform/pages/show/duo_agents_platform_show.vue';
import AgentFlowDetails from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_details.vue';
import AgentFlowCancelationModal from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_cancelation_modal.vue';
import {
  AGENT_PLATFORM_STATUS_FINISHED,
  DUO_AGENT_PLATFORM_MESSAGES_PAGE_SIZE,
  DUO_AGENT_PLATFORM_POLLING_INTERVAL,
  DUO_AGENT_PLATFORM_SUBSCRIBED_POLLING_INTERVAL,
} from 'ee/ai/duo_agents_platform/constants';
import { DUO_WORKFLOW_STATUS_RUNNING } from 'ee/ai/constants';
import { getAgentFlow } from 'ee/ai/duo_agents_platform/graphql/queries/get_agent_flow.query.graphql';
import getAgentFlowLinkedItems from 'ee/ai/duo_agents_platform/graphql/queries/get_agent_flow_linked_items.query.graphql';
import getAgentFlowMessages from 'ee/ai/duo_agents_platform/graphql/queries/get_agent_flow_messages.query.graphql';
import getSessionAlert from 'ee/ai/duo_agents_platform/graphql/queries/get_session_alert.query.graphql';
import { sessionAlertVariables } from 'ee/ai/duo_agents_platform/utils/session_alert';
import workflowStatusUpdatedSubscription from 'ee/ai/graphql/workflow_status_updated.subscription.graphql';
import { clearRouteState } from 'ee/ai/duo_agents_platform/utils/navigation_state';
import { AGENTS_PLATFORM_SHOW_ROUTE } from 'ee/ai/duo_agents_platform/router/constants';

import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';

import { createAlert } from '~/alert';
import { TYPENAME_AI_DUO_WORKFLOW } from '~/graphql_shared/constants';
import { convertToGraphQLId } from '~/graphql_shared/utils';
import { cancelWorkflow, restartWorkflow } from 'ee/rest_api';
import * as aiGraphql from 'ee/ai/graphql';
import * as Sentry from '~/sentry/sentry_browser_wrapper';

import getAgentFlowLinkedItemsFixture from 'test_fixtures/graphql/ai/duo_agents_platform/get_agent_flow_linked_items.query.graphql.json';
import {
  mockGetAgentFlowResponse,
  mockDuoMessages,
  mockUser1,
  mockFlowTrigger,
  mockRestartedAs,
} from 'ee_jest/ai/mocks';

Vue.use(VueApollo);
jest.mock('~/alert');
jest.mock('ee/rest_api');
jest.mock('ee/ai/duo_agents_platform/utils/navigation_state', () => ({
  ...jest.requireActual('ee/ai/duo_agents_platform/utils/navigation_state'),
  clearRouteState: jest.fn(),
}));

// The fixture's users share IDs with the session mocks but not their names, so Apollo would
// merge them and re-broadcast the session query.
const linkedItemsNode = JSON.parse(
  JSON.stringify(getAgentFlowLinkedItemsFixture.data.duoWorkflowWorkflows.edges[0].node).replace(
    /gid:\/\/gitlab\/User\/(\d+)/g,
    (_, id) => `gid://gitlab/User/${Number(id) + 1000}`,
  ),
);
// Align the outer envelope and workflow ID with mockGetAgentFlowResponse so Apollo's
// shared cache merges both queries until getAgentFlow also uses a generated fixture:
// https://gitlab.com/gitlab-org/gitlab/-/work_items/627284
const linkedItemsResponse = {
  data: {
    duoWorkflowWorkflows: {
      edges: [
        {
          node: {
            ...linkedItemsNode,
            id: mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges[0].node.id,
          },
        },
      ],
    },
  },
};
const fixtureWorkItemLinks = linkedItemsNode.workItemLinks.nodes;
const fixtureMergeRequestLinks = linkedItemsNode.mergeRequestLinks.nodes;
const fixtureNoteLinks = linkedItemsNode.noteLinks.nodes;
const fixturePipelineLinks = linkedItemsNode.pipelineLinks.nodes;
const fixtureWorkflowLinks = linkedItemsNode.workflowLinks.nodes;

describe('DuoAgentsPlatformShow', () => {
  let wrapper;
  let getAgentFlowHandler;
  let getLinkedItemsHandler;
  let getAgentFlowMessagesHandler;
  let eventsSubscription;
  let eventsSubscriptionHandler;
  let routerPush;
  let routerReplace;

  const agentFlowId = '1';
  const graphqlWorkflowId = convertToGraphQLId(TYPENAME_AI_DUO_WORKFLOW, agentFlowId);
  const defaultMockRoute = {
    params: {
      id: agentFlowId,
    },
  };

  const createWrapper = (props = {}, mockRoute = defaultMockRoute, provide = {}) => {
    const handlers = [
      [getAgentFlow, getAgentFlowHandler],
      [getAgentFlowLinkedItems, getLinkedItemsHandler],
      [getAgentFlowMessages, getAgentFlowMessagesHandler],
      [workflowStatusUpdatedSubscription, eventsSubscriptionHandler],
    ];

    wrapper = shallowMountExtended(DuoAgentsPlatformShow, {
      apolloProvider: createMockApollo(handlers),
      propsData: {
        ...props,
      },
      mocks: {
        $route: mockRoute,
        $router: { push: routerPush, replace: routerReplace },
      },
      provide: {
        glFeatures: { sessionDetailsEnhancements: true },
        ...provide,
      },
    });

    return waitForPromises();
  };

  let isDocumentHidden;

  const mockDocumentHidden = () => {
    isDocumentHidden = false;
    jest.spyOn(document, 'hidden', 'get').mockImplementation(() => isDocumentHidden);
  };

  const setDocumentHidden = (hidden) => {
    isDocumentHidden = hidden;
    document.dispatchEvent(new Event('visibilitychange'));
    return waitForPromises();
  };

  const findAgentFlowDetails = () => wrapper.findComponent(AgentFlowDetails);
  // The alert AgentFlowDetails shows: the one stored for the open session.
  const findAlert = () =>
    wrapper.vm.$apolloProvider.defaultClient.readQuery({
      query: getSessionAlert,
      variables: sessionAlertVariables(wrapper.vm.$route.params.id),
    })?.sessionAlert ?? null;

  // Like the Sessions drawer: a new instance on the same Apollo client.
  const remountOnSameCache = (mockRoute) => {
    const { $apolloProvider } = wrapper.vm;
    wrapper.unmount();
    wrapper = shallowMountExtended(DuoAgentsPlatformShow, {
      apolloProvider: $apolloProvider,
      mocks: { $route: mockRoute, $router: { push: routerPush, replace: routerReplace } },
      provide: { glFeatures: { sessionDetailsEnhancements: true } },
    });

    return waitForPromises();
  };
  const findCancelConfirmationModal = () => wrapper.findComponent(AgentFlowCancelationModal);

  beforeEach(() => {
    jest.spyOn(ApolloClient.prototype, 'subscribe');
    routerPush = jest.fn().mockResolvedValue();
    routerReplace = jest.fn().mockResolvedValue();
    getAgentFlowHandler = jest.fn().mockResolvedValue(mockGetAgentFlowResponse);
    getLinkedItemsHandler = jest.fn().mockResolvedValue(linkedItemsResponse);
    getAgentFlowMessagesHandler = jest.fn();
    eventsSubscriptionHandler = jest.fn(() => {
      eventsSubscription = createMockSubscription();
      return eventsSubscription;
    });
  });

  describe('when component is mounted', () => {
    beforeEach(async () => {
      await createWrapper();
    });

    it('renders the AgentFlowDetails component', () => {
      expect(findAgentFlowDetails().exists()).toBe(true);
    });

    it('passes correct props to AgentFlowDetails', () => {
      const workflowDetailsProps = findAgentFlowDetails().props();

      // Use toMatchObject instead of toEqual because Vue 3 passes through the :class binding
      // as a 'class' prop, while Vue 2 does not include it in component props
      expect(workflowDetailsProps).toMatchObject({
        isLoading: false,
        status: 'RUNNING',
        humanStatus: 'Running',
        title: 'Fix the login bug',
        allExecutorUrls: ['https://gitlab.com/gitlab-org/gitlab/-/jobs/456'],
        createdAt: expect.any(String),
        updatedAt: expect.any(String),
        agentFlowDefinition: 'Bug fixer',
        agentName: 'Duo Developer',
        modelName: 'claude_sonnet_4_6',
        modelIdentifier: 'claude-sonnet-4-20250514',
        flowVersion: 'v1',
        aiCatalogItemPath: '/explore/ai-catalog/flows/1799',
        duoMessages: mockDuoMessages,
        project: mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges[0].node.project,
        canUpdateWorkflow: true,
        user: mockUser1,
        failureCause: '',
        summary: '',
        workItem: null,
        mergeRequest: null,
        workItemLinks: fixtureWorkItemLinks,
        mergeRequestLinks: fixtureMergeRequestLinks,
        noteLinks: fixtureNoteLinks,
        pipelineLinks: fixturePipelineLinks,
        workflowLinks: fixtureWorkflowLinks,
        triggerSource: 'SCHEDULED',
        flowTrigger: mockFlowTrigger,
      });
    });
  });

  describe.each`
    status       | failureCause                   | summary              | expectedCause                  | expectedSummary
    ${'FAILED'}  | ${'The model was unavailable'} | ${'Ran out of time'} | ${'The model was unavailable'} | ${'Ran out of time'}
    ${'FAILED'}  | ${'   '}                       | ${'Ran out of time'} | ${''}                          | ${'Ran out of time'}
    ${'FAILED'}  | ${null}                        | ${null}              | ${''}                          | ${''}
    ${'RUNNING'} | ${'The model was unavailable'} | ${'Ran out of time'} | ${''}                          | ${'Ran out of time'}
  `(
    'when the session is $status with failureCause $failureCause and summary $summary',
    ({ status, failureCause, summary, expectedCause, expectedSummary }) => {
      beforeEach(async () => {
        const [{ node }] = mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges;
        getAgentFlowHandler.mockResolvedValue({
          data: {
            duoWorkflowWorkflows: {
              edges: [{ node: { ...node, status, failureCause, summary } }],
            },
          },
        });
        await createWrapper();
      });

      it('passes the failure cause and summary to the details component', () => {
        expect(findAgentFlowDetails().props()).toMatchObject({
          failureCause: expectedCause,
          summary: expectedSummary,
        });
      });
    },
  );

  describe('when the session came from the CLI', () => {
    beforeEach(async () => {
      const [{ node }] = mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges;
      getAgentFlowHandler.mockResolvedValue({
        data: {
          duoWorkflowWorkflows: {
            edges: [{ node: { ...node, sourceType: 'DUO_CLI_INTERACTIVE' } }],
          },
        },
      });
      await createWrapper();
    });

    it('passes the source type to AgentFlowDetails', () => {
      expect(findAgentFlowDetails().props('sourceType')).toBe('DUO_CLI_INTERACTIVE');
    });
  });

  describe('when the session has no catalog item', () => {
    beforeEach(async () => {
      const [{ node }] = mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges;
      getAgentFlowHandler.mockResolvedValue({
        data: { duoWorkflowWorkflows: { edges: [{ node: { ...node, aiCatalogItem: null } }] } },
      });
      await createWrapper();
    });

    it('falls back to the humanized workflow definition without a link', () => {
      expect(findAgentFlowDetails().props()).toMatchObject({
        agentFlowDefinition: 'Software development',
        aiCatalogItemPath: '',
      });
    });
  });

  describe('Apollo queries', () => {
    describe('agentFlowEvents query', () => {
      describe('when loading', () => {
        beforeEach(() => {
          // A never-resolving promise keeps the query loading for the whole
          // test; a resolved one races Jest's hook microtask queue (see the
          // same pattern in panel/agent_session_inbox_spec.js).
          getAgentFlowHandler.mockReturnValue(new Promise(() => {}));
          createWrapper();
        });

        it('passes the loading state to the details component', () => {
          expect(findAgentFlowDetails().props().isLoading).toBe(true);
        });
      });

      describe('on successful response', () => {
        beforeEach(async () => {
          getAgentFlowHandler.mockResolvedValue(mockGetAgentFlowResponse);
          await createWrapper();
        });

        it('fetches workflow events data with correct variables', () => {
          expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
          expect(getAgentFlowHandler).toHaveBeenCalledWith({
            workflowId: graphqlWorkflowId,
            messagesPageSize: DUO_AGENT_PLATFORM_MESSAGES_PAGE_SIZE,
            kinds: null,
            search: null,
          });
        });

        it('does not show an error', () => {
          expect(findAlert()).toBeNull();
        });

        it('passes the loading state to the details component as false', () => {
          expect(findAgentFlowDetails().props().isLoading).toBe(false);
        });
      });

      describe('when agentFlowEvents query fails', () => {
        const errorMessage = 'Network error';

        beforeEach(async () => {
          getAgentFlowHandler.mockRejectedValue(new Error(errorMessage));
          await createWrapper();
        });

        it('shows the error message in the layout alerts', () => {
          expect(findAlert()).toMatchObject({ message: errorMessage, variant: 'danger' });
        });
      });

      describe('when error occurs without message', () => {
        beforeEach(async () => {
          getAgentFlowHandler.mockRejectedValue(new Error(''));
          await createWrapper();
        });

        it('shows the default error message in the layout alerts', () => {
          expect(findAlert()).toMatchObject({
            message: 'Something went wrong while fetching Agent Flows',
            variant: 'danger',
          });
        });
      });

      describe('polling', () => {
        beforeEach(async () => {
          jest.useFakeTimers();
          getAgentFlowHandler.mockResolvedValue(mockGetAgentFlowResponse);
          await createWrapper();
        });

        afterEach(() => {
          jest.useRealTimers();
        });

        it('polls after 10 seconds', async () => {
          expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);

          jest.advanceTimersByTime(3000);
          await waitForPromises();

          expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);

          jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL);
          await waitForPromises();

          expect(getAgentFlowHandler).toHaveBeenCalledTimes(2);

          jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL);
          await waitForPromises();

          expect(getAgentFlowHandler).toHaveBeenCalledTimes(3);
        });

        it.each(['FINISHED', 'STOPPED', 'FAILED'])(
          'stops polling once the workflow status reaches %s',
          async (status) => {
            const terminalResponse = {
              data: {
                duoWorkflowWorkflows: {
                  edges: [
                    {
                      node: {
                        ...mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges[0].node,
                        status,
                      },
                    },
                  ],
                },
              },
            };
            getAgentFlowHandler.mockResolvedValueOnce(terminalResponse);

            jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL);
            await waitForPromises();

            // Subsequent intervals should not trigger more requests.
            jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL * 5);
            await waitForPromises();

            expect(getAgentFlowHandler).toHaveBeenCalledTimes(2);
          },
        );
      });

      describe('when the cache already holds a terminal session', () => {
        beforeEach(async () => {
          jest.useFakeTimers();
          const [{ node }] = mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges;
          const apolloProvider = createMockApollo([
            [getAgentFlow, getAgentFlowHandler],
            [getAgentFlowLinkedItems, getLinkedItemsHandler],
          ]);
          apolloProvider.defaultClient.cache.writeQuery({
            query: getAgentFlow,
            variables: {
              workflowId: graphqlWorkflowId,
              messagesPageSize: DUO_AGENT_PLATFORM_MESSAGES_PAGE_SIZE,
              kinds: null,
              search: null,
            },
            data: {
              duoWorkflowWorkflows: {
                __typename: 'DuoWorkflowConnection',
                edges: [{ __typename: 'DuoWorkflowEdge', node: { ...node, status: 'FINISHED' } }],
              },
            },
          });

          wrapper = shallowMountExtended(DuoAgentsPlatformShow, {
            apolloProvider,
            mocks: { $route: defaultMockRoute, $router: { push: routerPush } },
          });
          await waitForPromises();
          getAgentFlowHandler.mockClear();
          getLinkedItemsHandler.mockClear();
        });

        afterEach(() => {
          jest.useRealTimers();
        });

        it('mounts and stops polling the session and its linked items', async () => {
          expect(findAgentFlowDetails().exists()).toBe(true);

          jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL * 5);
          await waitForPromises();

          expect(getAgentFlowHandler).not.toHaveBeenCalled();
          expect(getLinkedItemsHandler).not.toHaveBeenCalled();
        });
      });

      describe('when navigating from one running session to another', () => {
        beforeEach(async () => {
          jest.useFakeTimers();
          const mockRoute = reactive({ params: { id: agentFlowId } });
          await createWrapper({}, mockRoute);

          mockRoute.params = { id: '2' };
          await waitForPromises();
          getLinkedItemsHandler.mockClear();
        });

        afterEach(() => {
          jest.useRealTimers();
        });

        it('polls the linked items of the new session at the polling interval', async () => {
          for (let i = 0; i < 3; i += 1) {
            jest.advanceTimersByTime(1000);
            // eslint-disable-next-line no-await-in-loop
            await waitForPromises();
          }

          expect(getLinkedItemsHandler).not.toHaveBeenCalled();

          jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL);
          await waitForPromises();

          expect(getLinkedItemsHandler).toHaveBeenCalledTimes(1);
        });
      });

      describe('when query errors', () => {
        let stopPollingSpy;

        const buildGraphQLError = (code) => {
          const err = new Error('some error');
          err.graphQLErrors = [{ extensions: { code } }];
          return err;
        };

        const mountWithError = async (err, provide = {}) => {
          getAgentFlowHandler.mockRejectedValue(err);
          const mountPromise = createWrapper({}, defaultMockRoute, provide);
          stopPollingSpy = jest.spyOn(wrapper.vm.$apollo.queries.agentFlow, 'stopPolling');
          await mountPromise;
        };

        beforeEach(() => {
          clearRouteState.mockClear();
        });

        it.each(['WORKFLOW_NOT_FOUND', 'NO_RESOURCE_PERMISSIONS'])(
          'stops polling and clears the saved side-panel route on %s',
          async (code) => {
            await mountWithError(buildGraphQLError(code), { isSidePanelView: true });

            expect(stopPollingSpy).toHaveBeenCalled();
            expect(clearRouteState).toHaveBeenCalledWith(
              'duo_agents_platform_last_route_side_panel',
            );
          },
        );

        describe('when the query fails with a transient network error', () => {
          beforeEach(async () => {
            await mountWithError(new Error('Network error'));
          });

          it('keeps polling so the view recovers once the network is back', () => {
            expect(stopPollingSpy).not.toHaveBeenCalled();
            expect(clearRouteState).not.toHaveBeenCalled();
          });
        });

        it('does not stop polling or clear the saved route for unrelated error codes', async () => {
          await mountWithError(buildGraphQLError('SOME_OTHER_CODE'), { isSidePanelView: true });

          expect(stopPollingSpy).not.toHaveBeenCalled();
          expect(clearRouteState).not.toHaveBeenCalled();
        });

        it('stops polling but does not clear the saved route outside the side panel view', async () => {
          await mountWithError(buildGraphQLError('WORKFLOW_NOT_FOUND'), {
            isSidePanelView: false,
          });

          expect(stopPollingSpy).toHaveBeenCalled();
          expect(clearRouteState).not.toHaveBeenCalled();
        });
      });
    });
  });

  describe('pausing polling in hidden tabs', () => {
    const advancePollingIntervals = async (count = 1) => {
      for (let i = 0; i < count; i += 1) {
        jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL);
        // eslint-disable-next-line no-await-in-loop
        await waitForPromises();
      }
    };

    const mockAgentFlowStatus = (status) => {
      const [{ node }] = mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges;
      getAgentFlowHandler.mockResolvedValue({
        data: { duoWorkflowWorkflows: { edges: [{ node: { ...node, status } }] } },
      });
    };

    const clearHandlerCalls = () => {
      getAgentFlowHandler.mockClear();
      getLinkedItemsHandler.mockClear();
    };

    const describeResumeAfter = (remainingDuration) => {
      describe('when the remaining time has almost passed', () => {
        beforeEach(async () => {
          jest.advanceTimersByTime(remainingDuration - 1);
          await waitForPromises();
        });

        it('has not refetched yet', () => {
          expect(getAgentFlowHandler).not.toHaveBeenCalled();
          expect(getLinkedItemsHandler).not.toHaveBeenCalled();
        });

        describe('when the remaining time has passed', () => {
          beforeEach(async () => {
            jest.advanceTimersByTime(1);
            await waitForPromises();
          });

          it('refetches the session and its linked items', () => {
            expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
            expect(getLinkedItemsHandler).toHaveBeenCalledTimes(1);
          });

          describe('after another polling interval', () => {
            beforeEach(() => advancePollingIntervals());

            it('polls again', () => {
              expect(getAgentFlowHandler).toHaveBeenCalledTimes(2);
              expect(getLinkedItemsHandler).toHaveBeenCalledTimes(2);
            });
          });
        });
      });
    };

    beforeEach(() => {
      jest.useFakeTimers({ legacyFakeTimers: false });
      mockDocumentHidden();
    });

    afterEach(() => {
      jest.useRealTimers();
    });

    describe('when the tab is hidden', () => {
      beforeEach(async () => {
        await createWrapper();
        await setDocumentHidden(true);
        clearHandlerCalls();
      });

      it('stops polling the session and its linked items', async () => {
        await advancePollingIntervals(5);

        expect(getAgentFlowHandler).not.toHaveBeenCalled();
        expect(getLinkedItemsHandler).not.toHaveBeenCalled();
      });

      describe('when the tab is visible again within the polling interval', () => {
        const hiddenDuration = 4000;
        const remainingDuration = DUO_AGENT_PLATFORM_POLLING_INTERVAL - hiddenDuration;

        beforeEach(async () => {
          jest.advanceTimersByTime(hiddenDuration);
          await setDocumentHidden(false);
        });

        it('does not refetch the session or its linked items immediately', () => {
          expect(getAgentFlowHandler).not.toHaveBeenCalled();
          expect(getLinkedItemsHandler).not.toHaveBeenCalled();
        });

        describe('when the tab is switched again within the polling interval', () => {
          beforeEach(async () => {
            await setDocumentHidden(true);
            jest.advanceTimersByTime(2000);
            await setDocumentHidden(false);
          });

          it('still does not refetch', () => {
            expect(getAgentFlowHandler).not.toHaveBeenCalled();
            expect(getLinkedItemsHandler).not.toHaveBeenCalled();
          });
        });

        describeResumeAfter(remainingDuration);

        describe('when the tab is hidden again before the resume poll', () => {
          beforeEach(async () => {
            await setDocumentHidden(true);
            await advancePollingIntervals(3);
          });

          it('cancels the resume poll', () => {
            expect(getAgentFlowHandler).not.toHaveBeenCalled();
            expect(getLinkedItemsHandler).not.toHaveBeenCalled();
          });
        });

        describe('when the component is destroyed before the resume poll', () => {
          beforeEach(async () => {
            wrapper.destroy();
            await advancePollingIntervals(3);
          });

          it('cancels the resume poll', () => {
            expect(getAgentFlowHandler).not.toHaveBeenCalled();
            expect(getLinkedItemsHandler).not.toHaveBeenCalled();
          });
        });
      });

      describe('when the tab is visible again after the polling interval', () => {
        beforeEach(async () => {
          jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL);
          await setDocumentHidden(false);
        });

        it('refetches the session and its linked items straight away', () => {
          expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
          expect(getLinkedItemsHandler).toHaveBeenCalledTimes(1);
        });

        it('resumes polling', async () => {
          await advancePollingIntervals();

          expect(getAgentFlowHandler).toHaveBeenCalledTimes(2);
          expect(getLinkedItemsHandler).toHaveBeenCalledTimes(2);
        });
      });
    });

    describe('when polls return unchanged data before the tab is hidden', () => {
      const sinceLastPoll = 1000;
      const hiddenDuration = 2000;
      const remainingDuration =
        DUO_AGENT_PLATFORM_POLLING_INTERVAL - sinceLastPoll - hiddenDuration;

      beforeEach(async () => {
        await createWrapper();
        await advancePollingIntervals(3);
        jest.advanceTimersByTime(sinceLastPoll);
        await setDocumentHidden(true);
        clearHandlerCalls();
        jest.advanceTimersByTime(hiddenDuration);
        await setDocumentHidden(false);
      });

      it('does not refetch immediately', () => {
        expect(getAgentFlowHandler).not.toHaveBeenCalled();
        expect(getLinkedItemsHandler).not.toHaveBeenCalled();
      });

      describeResumeAfter(remainingDuration);
    });

    describe('when agentFlow and linkedItems have different last fetch times', () => {
      const messageSentAfter = 6000;
      const hiddenDuration = 5000;

      beforeEach(async () => {
        await createWrapper();
        jest.advanceTimersByTime(messageSentAfter);
        findAgentFlowDetails().vm.$emit('message-sent', 'check status');
        await waitForPromises();
        await setDocumentHidden(true);
        clearHandlerCalls();
        jest.advanceTimersByTime(hiddenDuration);
        await setDocumentHidden(false);
      });

      it('refetches the stale linked items straight away', () => {
        expect(getLinkedItemsHandler).toHaveBeenCalledTimes(1);
      });

      it('defers the session, which was fetched more recently', () => {
        expect(getAgentFlowHandler).not.toHaveBeenCalled();
      });

      describe('when the rest of the session polling interval passes', () => {
        beforeEach(async () => {
          jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL - hiddenDuration);
          await waitForPromises();
        });

        it('refetches the session', () => {
          expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
        });
      });
    });

    describe('when the tab is hidden on load', () => {
      beforeEach(async () => {
        isDocumentHidden = true;
        await createWrapper();
        clearHandlerCalls();
      });

      it('does not poll', async () => {
        await advancePollingIntervals(5);

        expect(getAgentFlowHandler).not.toHaveBeenCalled();
        expect(getLinkedItemsHandler).not.toHaveBeenCalled();
      });
    });

    describe('when the session finishes while the tab is hidden', () => {
      beforeEach(async () => {
        await createWrapper();
        await setDocumentHidden(true);
        mockAgentFlowStatus(AGENT_PLATFORM_STATUS_FINISHED);
        jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL);
        await setDocumentHidden(false);
        clearHandlerCalls();
      });

      it('stops polling after refetching', async () => {
        await advancePollingIntervals(3);

        expect(getAgentFlowHandler).not.toHaveBeenCalled();
        expect(getLinkedItemsHandler).not.toHaveBeenCalled();
      });
    });

    describe('when the session has finished', () => {
      beforeEach(async () => {
        mockAgentFlowStatus(AGENT_PLATFORM_STATUS_FINISHED);
        await createWrapper();
      });

      describe('when the tab is hidden', () => {
        beforeEach(async () => {
          await setDocumentHidden(true);
        });

        describe('when the tab is visible again', () => {
          beforeEach(async () => {
            clearHandlerCalls();
            await setDocumentHidden(false);
          });

          it('does not refetch or resume polling', async () => {
            await advancePollingIntervals(5);

            expect(getAgentFlowHandler).not.toHaveBeenCalled();
            expect(getLinkedItemsHandler).not.toHaveBeenCalled();
          });
        });
      });
    });

    describe('when the session can no longer be found', () => {
      beforeEach(async () => {
        const error = new Error('Workflow not found');
        error.graphQLErrors = [{ extensions: { code: 'WORKFLOW_NOT_FOUND' } }];
        getAgentFlowHandler.mockRejectedValue(error);
        await createWrapper();
      });

      it('stops polling the linked items', async () => {
        clearHandlerCalls();
        await advancePollingIntervals(3);

        expect(getLinkedItemsHandler).not.toHaveBeenCalled();
      });

      describe('when the tab is hidden', () => {
        beforeEach(async () => {
          await setDocumentHidden(true);
          clearHandlerCalls();
        });

        describe('when the tab is visible again', () => {
          beforeEach(async () => {
            await setDocumentHidden(false);
          });

          it('does not refetch or resume polling the session or its linked items', async () => {
            await advancePollingIntervals(5);

            expect(getAgentFlowHandler).not.toHaveBeenCalled();
            expect(getLinkedItemsHandler).not.toHaveBeenCalled();
          });
        });
      });
    });

    describe('when navigating to a new session while the tab is hidden', () => {
      beforeEach(async () => {
        const mockRoute = reactive({ params: { id: agentFlowId } });
        await createWrapper({}, mockRoute);
        await setDocumentHidden(true);

        mockRoute.params = { id: '2' };
        await waitForPromises();
        clearHandlerCalls();
      });

      it('does not poll the new session', async () => {
        await advancePollingIntervals(3);

        expect(getAgentFlowHandler).not.toHaveBeenCalled();
        expect(getLinkedItemsHandler).not.toHaveBeenCalled();
      });

      describe('when the tab is visible again', () => {
        beforeEach(async () => {
          jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL);
          await setDocumentHidden(false);
        });

        it('refetches the new session', () => {
          expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
          expect(getAgentFlowHandler).toHaveBeenCalledWith({
            workflowId: convertToGraphQLId(TYPENAME_AI_DUO_WORKFLOW, '2'),
            messagesPageSize: DUO_AGENT_PLATFORM_MESSAGES_PAGE_SIZE,
            kinds: null,
            search: null,
          });
        });
      });
    });

    describe('when navigating to a new session after the previous one finished', () => {
      beforeEach(async () => {
        const mockRoute = reactive({ params: { id: agentFlowId } });
        mockAgentFlowStatus(AGENT_PLATFORM_STATUS_FINISHED);
        await createWrapper({}, mockRoute);

        mockAgentFlowStatus(DUO_WORKFLOW_STATUS_RUNNING);
        mockRoute.params = { id: '2' };
        await waitForPromises();
      });

      describe('when the tab is hidden', () => {
        beforeEach(async () => {
          await setDocumentHidden(true);
          clearHandlerCalls();
        });

        it('stops polling', async () => {
          await advancePollingIntervals(3);

          expect(getAgentFlowHandler).not.toHaveBeenCalled();
        });

        describe('when the tab is visible again', () => {
          beforeEach(async () => {
            jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL);
            await setDocumentHidden(false);
          });

          it('refetches the new session', () => {
            expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
            expect(getAgentFlowHandler).toHaveBeenCalledWith({
              workflowId: convertToGraphQLId(TYPENAME_AI_DUO_WORKFLOW, '2'),
              messagesPageSize: DUO_AGENT_PLATFORM_MESSAGES_PAGE_SIZE,
              kinds: null,
              search: null,
            });
          });
        });
      });
    });

    describe('when the component is destroyed', () => {
      beforeEach(async () => {
        jest.spyOn(document, 'addEventListener');
        jest.spyOn(document, 'removeEventListener');
        await createWrapper();
        wrapper.destroy();
      });

      it('stops listening for visibility changes', () => {
        const [, onVisibilityChange] = document.addEventListener.mock.calls.find(
          ([event]) => event === 'visibilitychange',
        );

        expect(document.removeEventListener).toHaveBeenCalledWith(
          'visibilitychange',
          onVisibilityChange,
        );
      });
    });
  });

  describe('panel header state lifecycle', () => {
    describe('when the query resolves in the side panel', () => {
      let setTitle;
      let setStatus;

      beforeEach(async () => {
        setTitle = jest.spyOn(aiGraphql, 'setPanelTitle');
        setStatus = jest.spyOn(aiGraphql, 'setAgentSessionStatus');
        await createWrapper({}, defaultMockRoute, { isSidePanelView: true });
      });

      it('updates the panel title and session status', () => {
        expect(setTitle).toHaveBeenCalledWith(
          mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges[0].node.title,
        );
        expect(setStatus).toHaveBeenCalledWith('RUNNING');
      });
    });

    describe('when the flow has no title', () => {
      let setTitle;

      beforeEach(async () => {
        setTitle = jest.spyOn(aiGraphql, 'setPanelTitle');

        getAgentFlowHandler.mockResolvedValue({
          data: {
            duoWorkflowWorkflows: {
              edges: [
                {
                  node: {
                    ...mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges[0].node,
                    title: null,
                  },
                },
              ],
            },
          },
        });

        await createWrapper({}, defaultMockRoute, { isSidePanelView: true });
      });

      it('sets the panel title to the formatted agent definition', () => {
        expect(setTitle).toHaveBeenCalledWith('Software development');
      });
    });

    it('clears the panel title and session status on unmount in the side panel', async () => {
      const setTitle = jest.spyOn(aiGraphql, 'setPanelTitle');
      const setStatus = jest.spyOn(aiGraphql, 'setAgentSessionStatus');

      await createWrapper({}, defaultMockRoute, { isSidePanelView: true });

      setTitle.mockClear();
      setStatus.mockClear();

      wrapper.destroy();

      expect(setTitle).toHaveBeenCalledWith(null);
      expect(setStatus).toHaveBeenCalledWith(null);
    });

    it('does not clear the panel state on unmount outside the side panel', async () => {
      const setTitle = jest.spyOn(aiGraphql, 'setPanelTitle');
      const setStatus = jest.spyOn(aiGraphql, 'setAgentSessionStatus');

      await createWrapper();

      setTitle.mockClear();
      setStatus.mockClear();

      wrapper.destroy();

      expect(setTitle).not.toHaveBeenCalled();
      expect(setStatus).not.toHaveBeenCalled();
    });
  });

  describe('route parameter handling', () => {
    it('converts route id to GraphQL ID correctly', async () => {
      const customWorkflowId = '123';

      wrapper = createWrapper(
        {},
        {
          params: {
            id: customWorkflowId,
          },
        },
      );

      await waitForPromises();

      expect(getAgentFlowHandler).toHaveBeenCalledWith({
        workflowId: convertToGraphQLId(TYPENAME_AI_DUO_WORKFLOW, customWorkflowId),
        messagesPageSize: DUO_AGENT_PLATFORM_MESSAGES_PAGE_SIZE,
        kinds: null,
        search: null,
      });
    });

    describe('when the route switches to another session', () => {
      beforeEach(async () => {
        // eslint-disable-next-line no-restricted-properties
        const mockRoute = Vue.observable({ params: { id: agentFlowId } });
        await createWrapper({}, mockRoute);

        getAgentFlowHandler.mockReturnValue(new Promise(() => {}));
        mockRoute.params = { id: '2' };
        await waitForPromises();
      });

      it('shows the loading state until the new session loads', () => {
        expect(findAgentFlowDetails().props('isLoading')).toBe(true);
      });
    });

    describe('when a session action fails after the route switched to another session', () => {
      let mockRoute;
      let rejectRequest;
      const pendingRequest = () =>
        new Promise((resolve, reject) => {
          rejectRequest = reject;
        });

      beforeEach(async () => {
        mockRoute = reactive({ params: { id: agentFlowId } });
        await createWrapper({}, mockRoute);
      });

      describe('when the request was a retry', () => {
        beforeEach(async () => {
          restartWorkflow.mockImplementation(pendingRequest);
          findAgentFlowDetails().vm.$emit('retry-session');
          await nextTick();

          mockRoute.params = { id: '2' };
          await waitForPromises();

          rejectRequest(new Error('Network error'));
          await waitForPromises();
        });

        it('does not show the error on the new session', () => {
          expect(findAgentFlowDetails().props('actionErrorMessage')).toBe('');
        });
      });

      describe('when the request was a cancel', () => {
        beforeEach(async () => {
          cancelWorkflow.mockImplementation(pendingRequest);
          findAgentFlowDetails().vm.$emit('cancel-session');
          await nextTick();
          findCancelConfirmationModal().vm.$emit('confirm');
          await nextTick();

          mockRoute.params = { id: '2' };
          await waitForPromises();

          rejectRequest(new Error('Network error'));
          await waitForPromises();
        });

        it('does not show the error on the new session', () => {
          expect(findAgentFlowDetails().props('actionErrorMessage')).toBe('');
        });
      });
    });

    describe('when the route switches to another session after a session action failed', () => {
      beforeEach(async () => {
        const mockRoute = reactive({ params: { id: agentFlowId } });
        await createWrapper({}, mockRoute);

        restartWorkflow.mockRejectedValue(new Error('Network error'));
        findAgentFlowDetails().vm.$emit('retry-session');
        await waitForPromises();

        mockRoute.params = { id: '2' };
        await waitForPromises();
      });

      it('clears the error', () => {
        expect(findAgentFlowDetails().props('actionErrorMessage')).toBe('');
      });
    });
  });

  describe('session events', () => {
    const [{ node: mockNode }] = mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges;
    const ownerId = Number(mockNode.user.id.split('/').pop());

    const mockAgentFlowStatus = (status) => {
      getAgentFlowHandler.mockResolvedValue({
        data: { duoWorkflowWorkflows: { edges: [{ node: { ...mockNode, status } }] } },
      });
    };

    const pushEvent = async () => {
      eventsSubscription.next({ data: { workflowEventsUpdated: { workflowStatus: 'RUNNING' } } });
      await waitForPromises();
    };

    // Stands in for ActionCable confirming the subscription, which the mock client never does
    const confirmSubscription = () => {
      const [{ context }] = ApolloClient.prototype.subscribe.mock.calls.findLast(
        ([{ query }]) => query === workflowStatusUpdatedSubscription,
      );
      context.onSubscriptionConfirmed();
      return waitForPromises();
    };

    beforeEach(() => {
      jest.useFakeTimers({ legacyFakeTimers: false });
    });

    afterEach(() => {
      jest.useRealTimers();
    });

    describe('when the viewer owns the session', () => {
      let mockRoute;

      beforeEach(async () => {
        window.gon.current_user_id = ownerId;
        mockRoute = reactive({ params: { id: agentFlowId }, query: {} });
        routerReplace.mockImplementation(({ query }) => {
          mockRoute.query = query;
          return Promise.resolve();
        });
        await createWrapper({}, mockRoute);
        getAgentFlowHandler.mockClear();
      });

      it('subscribes to the session events', () => {
        expect(eventsSubscriptionHandler).toHaveBeenCalledWith({ workflowId: graphqlWorkflowId });
      });

      // lodash-es `throttle` is mocked as synchronous in Jest, so each event refetches here.
      describe('when an event arrives', () => {
        beforeEach(pushEvent);

        it('refetches the session', () => {
          expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
        });
      });

      describe('each time the subscription is confirmed', () => {
        beforeEach(async () => {
          await confirmSubscription();
          await confirmSubscription();
        });

        it('refetches the session', () => {
          expect(getAgentFlowHandler).toHaveBeenCalledTimes(2);
        });
      });

      describe('while the tab is hidden', () => {
        beforeEach(() => {
          jest.spyOn(document, 'hidden', 'get').mockReturnValue(true);
        });

        it('does not refetch for an event', async () => {
          await pushEvent();

          expect(getAgentFlowHandler).not.toHaveBeenCalled();
        });

        describe('when the subscription reconnects', () => {
          beforeEach(async () => {
            await confirmSubscription();
          });

          it('does not refetch', () => {
            expect(getAgentFlowHandler).not.toHaveBeenCalled();
          });
        });
      });

      it('polls the session only once a minute', async () => {
        jest.advanceTimersByTime(10000);
        await waitForPromises();

        expect(getAgentFlowHandler).not.toHaveBeenCalled();

        jest.advanceTimersByTime(50000);
        await waitForPromises();

        expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
      });

      describe('after filtering the messages by kind', () => {
        let startPollingSpy;

        beforeEach(async () => {
          startPollingSpy = jest.spyOn(wrapper.vm.$apollo.queries.agentFlow, 'startPolling');
          findAgentFlowDetails().vm.$emit('kinds-change', ['TOOL']);
          await waitForPromises();
        });

        it('polls the session once a minute again', () => {
          expect(startPollingSpy).toHaveBeenLastCalledWith(60000);
        });
      });

      it('keeps polling the linked items every 10 seconds', async () => {
        getLinkedItemsHandler.mockClear();
        jest.advanceTimersByTime(10000);
        await waitForPromises();

        expect(getLinkedItemsHandler).toHaveBeenCalledTimes(1);
      });

      describe('when the tab becomes visible again', () => {
        beforeEach(async () => {
          mockDocumentHidden();
          await setDocumentHidden(true);
          await setDocumentHidden(false);
          getAgentFlowHandler.mockClear();
        });

        it('resumes polling the session once a minute', async () => {
          jest.advanceTimersByTime(10000);
          await waitForPromises();

          expect(getAgentFlowHandler).not.toHaveBeenCalled();

          jest.advanceTimersByTime(50000);
          await waitForPromises();

          expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
        });
      });

      describe('when the tab is hidden', () => {
        beforeEach(async () => {
          mockDocumentHidden();
          await setDocumentHidden(true);
          getAgentFlowHandler.mockClear();
          getLinkedItemsHandler.mockClear();
        });

        describe('with an event while hidden, and the tab visible again within 10 seconds', () => {
          beforeEach(async () => {
            await pushEvent();
            jest.advanceTimersByTime(3000);
            await setDocumentHidden(false);
          });

          it('refetches the session straight away', () => {
            expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
          });

          it('waits to refetch the linked items', () => {
            expect(getLinkedItemsHandler).not.toHaveBeenCalled();
          });
        });

        describe('with no event while hidden, and the tab visible again between 10 and 60 seconds', () => {
          const hiddenDuration = 25000;
          const remainingDuration = DUO_AGENT_PLATFORM_SUBSCRIBED_POLLING_INTERVAL - hiddenDuration;

          beforeEach(async () => {
            jest.advanceTimersByTime(hiddenDuration);
            await setDocumentHidden(false);
          });

          it('refetches the linked items straight away', () => {
            expect(getLinkedItemsHandler).toHaveBeenCalledTimes(1);
          });

          it('waits to refetch the session', () => {
            expect(getAgentFlowHandler).not.toHaveBeenCalled();
          });

          describe('when the remaining time has almost passed', () => {
            beforeEach(async () => {
              jest.advanceTimersByTime(remainingDuration - 1);
              await waitForPromises();
            });

            it('has not refetched the session yet', () => {
              expect(getAgentFlowHandler).not.toHaveBeenCalled();
            });

            describe('when the remaining time has passed', () => {
              beforeEach(async () => {
                jest.advanceTimersByTime(1);
                await waitForPromises();
              });

              it('refetches the session', () => {
                expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
              });

              describe('after another subscribed polling interval', () => {
                beforeEach(async () => {
                  jest.advanceTimersByTime(DUO_AGENT_PLATFORM_SUBSCRIBED_POLLING_INTERVAL);
                  await waitForPromises();
                });

                it('polls the session again', () => {
                  expect(getAgentFlowHandler).toHaveBeenCalledTimes(2);
                });
              });
            });
          });
        });

        describe('with the tab visible again after 60 seconds', () => {
          beforeEach(async () => {
            jest.advanceTimersByTime(DUO_AGENT_PLATFORM_SUBSCRIBED_POLLING_INTERVAL);
            await setDocumentHidden(false);
          });

          it('refetches the session straight away', () => {
            expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
          });
        });
      });

      describe('when the session reaches a terminal status', () => {
        beforeEach(async () => {
          mockAgentFlowStatus(AGENT_PLATFORM_STATUS_FINISHED);
          await pushEvent();
          jest.advanceTimersByTime(500);
          await waitForPromises();
          getAgentFlowHandler.mockClear();
        });

        it('unsubscribes', () => {
          expect(eventsSubscription.closed).toBe(true);
        });

        it('does not poll the session again', async () => {
          jest.advanceTimersByTime(60000);
          await waitForPromises();

          expect(getAgentFlowHandler).not.toHaveBeenCalled();
        });
      });

      describe("when the route switches to someone else's session", () => {
        const otherWorkflowId = convertToGraphQLId(TYPENAME_AI_DUO_WORKFLOW, '2');

        beforeEach(async () => {
          getAgentFlowHandler.mockResolvedValue({
            data: {
              duoWorkflowWorkflows: {
                edges: [
                  {
                    node: {
                      ...mockNode,
                      id: otherWorkflowId,
                      user: { ...mockNode.user, id: `gid://gitlab/User/${ownerId + 1}` },
                    },
                  },
                ],
              },
            },
          });
          eventsSubscriptionHandler.mockClear();
          mockRoute.params.id = '2';
          await waitForPromises();
        });

        it("does not subscribe to the other person's session", () => {
          expect(eventsSubscriptionHandler).not.toHaveBeenCalledWith({
            workflowId: otherWorkflowId,
          });
        });
      });

      describe('when the subscription fails', () => {
        const error = new Error('subscription failed');

        beforeEach(async () => {
          jest.spyOn(Sentry, 'captureException');
          eventsSubscription.error(error);
          await waitForPromises();
          getAgentFlowHandler.mockClear();
        });

        it('reports the error', () => {
          expect(Sentry.captureException).toHaveBeenCalledWith(error);
        });

        it('falls back to polling every 10 seconds', async () => {
          jest.advanceTimersByTime(10000);
          await waitForPromises();

          expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
        });
      });
    });

    describe('when the viewer does not own the session', () => {
      beforeEach(async () => {
        window.gon.current_user_id = ownerId + 1;
        await createWrapper();
      });

      it('does not subscribe', () => {
        expect(eventsSubscriptionHandler).not.toHaveBeenCalled();
      });

      it('polls the session every 10 seconds', async () => {
        getAgentFlowHandler.mockClear();
        jest.advanceTimersByTime(10000);
        await waitForPromises();

        expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
      });
    });
  });

  describe('follow-ups', () => {
    const [{ node: mockNode }] = mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges;
    const baseEdges = mockNode.latestCheckpoint.messages.edges;

    const mockAgentFlow = ({ status, sendDuoWorkflowMessage = true, edges = baseEdges }) => {
      getAgentFlowHandler.mockResolvedValue({
        data: {
          duoWorkflowWorkflows: {
            edges: [
              {
                node: {
                  ...mockNode,
                  status,
                  userPermissions: { ...mockNode.userPermissions, sendDuoWorkflowMessage },
                  latestCheckpoint: {
                    ...mockNode.latestCheckpoint,
                    messages: { ...mockNode.latestCheckpoint.messages, edges },
                  },
                },
              },
            ],
          },
        },
      });
    };

    const nextUpdate = async () => {
      jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL);
      await waitForPromises();
    };

    const canSendMessage = () => findAgentFlowDetails().props('canSendMessage');
    const shownMessages = () => findAgentFlowDetails().props('duoMessages');
    const lastShownMessage = () => shownMessages().at(-1);

    beforeEach(() => {
      jest.useFakeTimers({
        legacyFakeTimers: false,
        doNotFake: ['nextTick', 'setImmediate'],
      });
    });

    afterEach(() => {
      jest.useRealTimers();
    });

    describe('the cancel confirmation', () => {
      describe('when the session takes replies', () => {
        beforeEach(async () => {
          mockAgentFlow({ status: 'IDLE' });
          await createWrapper();
        });

        it('warns that canceling ends replies', () => {
          expect(findCancelConfirmationModal().props('canReply')).toBe(true);
        });
      });

      describe('when the viewer may not reply', () => {
        beforeEach(async () => {
          mockAgentFlow({ status: 'IDLE', sendDuoWorkflowMessage: false });
          await createWrapper();
        });

        it('does not mention replies', () => {
          expect(findCancelConfirmationModal().props('canReply')).toBe(false);
        });
      });
    });

    describe('who sees the follow-up input', () => {
      it('hides it while a session that never rested runs', async () => {
        mockAgentFlow({ status: 'RUNNING', sendDuoWorkflowMessage: false });
        await createWrapper();

        expect(canSendMessage()).toBe(false);
      });

      it('shows it once the session rests', async () => {
        mockAgentFlow({ status: 'IDLE' });
        await createWrapper();

        expect(canSendMessage()).toBe(true);
      });

      // The server allows a message only while the session rests.
      it('keeps it while the next turn runs', async () => {
        mockAgentFlow({ status: 'IDLE' });
        await createWrapper();

        mockAgentFlow({ status: 'RUNNING', sendDuoWorkflowMessage: false });
        await nextUpdate();

        expect(canSendMessage()).toBe(true);
      });

      describe.each(['FINISHED', 'FAILED', 'STOPPED'])('when the session ends as %s', (status) => {
        beforeEach(async () => {
          mockAgentFlow({ status: 'IDLE' });
          await createWrapper();

          mockAgentFlow({ status, sendDuoWorkflowMessage: false });
          await nextUpdate();
        });

        it('hides it', () => {
          expect(canSendMessage()).toBe(false);
        });
      });

      it('hides it after a reload mid-turn until the session rests again', async () => {
        mockAgentFlow({ status: 'RUNNING', sendDuoWorkflowMessage: false });
        await createWrapper();

        expect(canSendMessage()).toBe(false);

        mockAgentFlow({ status: 'IDLE' });
        await nextUpdate();

        expect(canSendMessage()).toBe(true);
      });

      describe('when the viewer may not send messages', () => {
        beforeEach(async () => {
          mockAgentFlow({ status: 'IDLE', sendDuoWorkflowMessage: false });
          await createWrapper();
        });

        it('hides it', () => {
          expect(canSendMessage()).toBe(false);
        });
      });

      it('hides it while the session waits on a decision', async () => {
        mockAgentFlow({ status: 'IDLE' });
        await createWrapper();

        mockAgentFlow({ status: 'TOOL_CALL_APPROVAL_REQUIRED', sendDuoWorkflowMessage: false });
        await nextUpdate();

        expect(canSendMessage()).toBe(false);
      });

      describe('session update count', () => {
        const count = () => findAgentFlowDetails().props('sessionUpdateCount');
        let initialCount;

        beforeEach(async () => {
          window.gon.current_user_id = Number(mockNode.user.id.split('/').pop());
          mockAgentFlow({ status: 'IDLE' });
          await createWrapper();
          initialCount = count();
        });

        describe('when the session changes', () => {
          beforeEach(async () => {
            mockAgentFlow({ status: 'RUNNING' });
            // The owner is subscribed, so the session is polled once a minute.
            jest.advanceTimersByTime(60000);
            await waitForPromises();
          });

          it('changes', () => {
            expect(count()).toBe(initialCount + 1);
          });
        });

        it('changes on a session event that changed nothing the page reads', async () => {
          eventsSubscription.next({ data: { workflowEventsUpdated: { workflowStatus: 'IDLE' } } });
          await waitForPromises();

          expect(count()).toBeGreaterThan(initialCount);
        });
      });
    });

    describe('follow-up notice', () => {
      const ownerId = Number(mockNode.user.id.split('/').pop());
      const notice = () => findAgentFlowDetails().props('followUpNotice');

      const mockSession = ({ status = 'FINISHED', sourceType = null } = {}) => {
        getAgentFlowHandler.mockResolvedValue({
          data: {
            duoWorkflowWorkflows: {
              edges: [{ node: { ...mockNode, status, sourceType } }],
            },
          },
        });
      };

      describe('for the owner', () => {
        beforeEach(() => {
          window.gon.current_user_id = ownerId;
        });

        describe.each(['RUNNING', 'IDLE', 'FINISHED', 'FAILED', 'STOPPED'])(
          'when the session is %s',
          (status) => {
            beforeEach(async () => {
              mockSession({ status });
              await createWrapper();
            });

            it('says nothing', () => {
              expect(notice()).toBe(null);
            });
          },
        );
      });

      describe('for anyone else', () => {
        beforeEach(() => {
          window.gon.current_user_id = ownerId + 1;
        });

        it('says only the person who started an idle session can reply', async () => {
          mockSession({ status: 'IDLE' });
          await createWrapper();

          expect(notice()).toBe('Only the person who started this session can reply.');
        });

        describe.each(['RUNNING', 'FINISHED'])('when the session is %s', (status) => {
          beforeEach(async () => {
            mockSession({ status });
            await createWrapper();
          });

          it('says nothing', () => {
            expect(notice()).toBe(null);
          });
        });

        it.each(['DUO_CLI_INTERACTIVE', 'DUO_CLI_ACP', 'IDE_EXTENSION'])(
          'leaves an idle %s session to its read-only notice',
          async (sourceType) => {
            mockSession({ status: 'IDLE', sourceType });
            await createWrapper();

            expect(notice()).toBe(null);
          },
        );
      });
    });

    describe('when a follow-up was sent', () => {
      const replyEdge = {
        cursor: 'reply',
        node: { ...baseEdges[0].node, messageType: 'user', content: 'Keep going' },
      };

      beforeEach(async () => {
        mockAgentFlow({ status: 'IDLE' });
        await createWrapper();
        getAgentFlowHandler.mockClear();

        findAgentFlowDetails().vm.$emit('message-sent', 'Keep going');
        await waitForPromises();
      });

      it('refetches the session', () => {
        expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
      });

      it('shows the message at the end of the conversation, pending like a sent chat prompt', () => {
        expect(shownMessages()).toHaveLength(baseEdges.length + 1);
        expect(lastShownMessage()).toMatchObject({
          content: 'Keep going',
          messageType: 'user',
          role: 'user',
          requestId: 'pending-user-msg-id',
        });
      });

      it('says the turn is starting while the session still rests', () => {
        expect(findAgentFlowDetails().props('isStartingTurn')).toBe(true);
      });

      it('stops saying the turn is starting once the turn runs', async () => {
        mockAgentFlow({ status: 'RUNNING' });
        await nextUpdate();

        expect(findAgentFlowDetails().props('isStartingTurn')).toBe(false);
      });

      it('keeps showing it while the turn runs and the conversation lacks it', async () => {
        mockAgentFlow({ status: 'RUNNING' });
        await nextUpdate();

        expect(lastShownMessage().content).toBe('Keep going');
      });

      describe('when the conversation has it', () => {
        beforeEach(async () => {
          mockAgentFlow({ status: 'RUNNING', edges: [...baseEdges, replyEdge] });
          await nextUpdate();
        });

        it('shows it once', () => {
          expect(shownMessages()).toHaveLength(baseEdges.length + 1);
          expect(lastShownMessage()).toEqual(replyEdge.node);
        });
      });

      it('drops it once the turn it started is over', async () => {
        mockAgentFlow({ status: 'RUNNING' });
        await nextUpdate();
        mockAgentFlow({ status: 'IDLE' });
        await nextUpdate();

        expect(shownMessages()).toHaveLength(baseEdges.length);
      });

      describe('when the session ends', () => {
        beforeEach(async () => {
          mockAgentFlow({ status: 'STOPPED' });
          await nextUpdate();
        });

        it('drops it', () => {
          expect(shownMessages()).toHaveLength(baseEdges.length);
        });
      });

      it('drops it once the newest page no longer reaches back to it', async () => {
        const agentEdge = { cursor: 'newer', node: { ...baseEdges[0].node, messageType: 'agent' } };
        mockAgentFlow({ status: 'IDLE', edges: [agentEdge] });
        await nextUpdate();

        expect(shownMessages()).toEqual([agentEdge.node]);
        expect(findAgentFlowDetails().props('isStartingTurn')).toBe(false);
      });
    });
  });

  describe('Cancel session functionality', () => {
    beforeEach(async () => {
      await createWrapper();
    });

    describe('confirmation modal', () => {
      it('renders the cancel session confirmation modal', () => {
        expect(findCancelConfirmationModal().exists()).toBe(true);
        expect(findCancelConfirmationModal().props('visible')).toBe(false);
        expect(findCancelConfirmationModal().props('loading')).toBe(false);
      });

      describe('when cancel-session event is emitted from AgentFlowDetails', () => {
        beforeEach(async () => {
          findAgentFlowDetails().vm.$emit('cancel-session');
          await nextTick();
        });

        it('shows modal', () => {
          expect(findCancelConfirmationModal().props('visible')).toBe(true);
        });
      });

      describe('when hide event is emitted', () => {
        beforeEach(async () => {
          findAgentFlowDetails().vm.$emit('cancel-session');
          await nextTick();
          findCancelConfirmationModal().vm.$emit('hide');
          await nextTick();
        });

        it('hides modal', () => {
          expect(findCancelConfirmationModal().props('visible')).toBe(false);
        });
      });
    });

    describe('session cancellation', () => {
      beforeEach(async () => {
        await createWrapper();
      });

      describe('when confirmed', () => {
        beforeEach(async () => {
          cancelWorkflow.mockResolvedValue({});
          findAgentFlowDetails().vm.$emit('cancel-session');
          await nextTick();
          findCancelConfirmationModal().vm.$emit('confirm');
          await waitForPromises();
        });

        it('calls cancelWorkflow API', () => {
          expect(cancelWorkflow).toHaveBeenCalledWith(agentFlowId);
          expect(findCancelConfirmationModal().props('visible')).toBe(false);
        });
      });

      it('refetches the session so the status updates without waiting for the poll', async () => {
        cancelWorkflow.mockResolvedValue({});
        const callsBeforeCancel = getAgentFlowHandler.mock.calls.length;

        findAgentFlowDetails().vm.$emit('cancel-session');
        await nextTick();

        findCancelConfirmationModal().vm.$emit('confirm');
        await waitForPromises();

        expect(getAgentFlowHandler).toHaveBeenCalledTimes(callsBeforeCancel + 1);
      });

      it('keeps the session details visible while refetching', async () => {
        cancelWorkflow.mockResolvedValue({});
        getAgentFlowHandler.mockReturnValue(new Promise(() => {}));

        findAgentFlowDetails().vm.$emit('cancel-session');
        await nextTick();

        findCancelConfirmationModal().vm.$emit('confirm');
        await waitForPromises();

        expect(findAgentFlowDetails().props('isLoading')).toBe(false);
      });

      describe('when the refetch fails', () => {
        beforeEach(async () => {
          cancelWorkflow.mockResolvedValue({});
          getAgentFlowHandler.mockRejectedValue(new Error('Refetch failed'));

          findAgentFlowDetails().vm.$emit('cancel-session');
          await nextTick();

          findCancelConfirmationModal().vm.$emit('confirm');
          await waitForPromises();
        });

        it('replaces the success alert with the fetch error', () => {
          expect(findAlert()).toMatchObject({ message: 'Refetch failed', variant: 'danger' });
        });
      });

      it('shows success alert on successful cancellation', async () => {
        cancelWorkflow.mockResolvedValue({});

        findAgentFlowDetails().vm.$emit('cancel-session');
        await nextTick();

        findCancelConfirmationModal().vm.$emit('confirm');
        await waitForPromises();

        expect(findAlert()).toMatchObject({
          message: 'Session has been canceled successfully.',
          variant: 'success',
        });
      });

      describe('when the user moves to another session', () => {
        let mockRoute;

        const confirmCancel = async () => {
          findAgentFlowDetails().vm.$emit('cancel-session');
          await nextTick();
          findCancelConfirmationModal().vm.$emit('confirm');
          await nextTick();
        };

        beforeEach(async () => {
          mockRoute = reactive({ params: { id: agentFlowId } });
          await createWrapper({}, mockRoute);
        });

        describe('after a cancel', () => {
          beforeEach(async () => {
            cancelWorkflow.mockResolvedValue({});
            await confirmCancel();
            await waitForPromises();
            mockRoute.params = { id: '2' };
            await waitForPromises();
          });

          it('does not show the alert of the previous session', () => {
            expect(findAlert()).toBeNull();
          });

          it('shows the alert again on returning to the canceled session', async () => {
            mockRoute.params = { id: agentFlowId };
            await waitForPromises();

            expect(findAlert()).toMatchObject({ variant: 'success' });
          });
        });

        it('does not show a cancel that finishes after the move', async () => {
          let resolveCancel;
          cancelWorkflow.mockReturnValue(
            new Promise((resolve) => {
              resolveCancel = resolve;
            }),
          );
          await confirmCancel();

          mockRoute.params = { id: '2' };
          await waitForPromises();
          resolveCancel({});
          await waitForPromises();

          expect(findAlert()).toBeNull();
        });
      });

      describe('when the request fails', () => {
        const mockError = {
          response: {
            status: 422,
            data: { message: 'Failed to cancel' },
          },
        };
        let callsBeforeCancel;

        beforeEach(async () => {
          jest.spyOn(Sentry, 'captureException');
          cancelWorkflow.mockRejectedValue(mockError);
          callsBeforeCancel = getAgentFlowHandler.mock.calls.length;

          findAgentFlowDetails().vm.$emit('cancel-session');
          await nextTick();

          findCancelConfirmationModal().vm.$emit('confirm');
          await waitForPromises();
        });

        it('shows the error inside the session view instead of a page-level alert', () => {
          expect(findAgentFlowDetails().props('actionErrorMessage')).toBe('Failed to cancel');
          expect(createAlert).not.toHaveBeenCalled();
        });

        it('reports the error', () => {
          expect(Sentry.captureException).toHaveBeenCalledWith(mockError);
        });

        it('does not refetch the session', () => {
          expect(getAgentFlowHandler).toHaveBeenCalledTimes(callsBeforeCancel);
        });

        describe('when the error is dismissed', () => {
          beforeEach(async () => {
            findAgentFlowDetails().vm.$emit('dismiss-action-error');
            await nextTick();
          });

          it('clears the error', () => {
            expect(findAgentFlowDetails().props('actionErrorMessage')).toBe('');
          });
        });

        describe('when the session is canceled again', () => {
          beforeEach(async () => {
            cancelWorkflow.mockReturnValue(new Promise(() => {}));

            findAgentFlowDetails().vm.$emit('cancel-session');
            await nextTick();

            findCancelConfirmationModal().vm.$emit('confirm');
            await nextTick();
          });

          it('clears the previous error', () => {
            expect(findAgentFlowDetails().props('actionErrorMessage')).toBe('');
          });
        });
      });

      it('shows loading state during cancellation', async () => {
        let resolveRequest;
        cancelWorkflow.mockImplementation(
          () =>
            new Promise((resolve) => {
              resolveRequest = resolve;
            }),
        );

        findAgentFlowDetails().vm.$emit('cancel-session');
        await nextTick();

        findCancelConfirmationModal().vm.$emit('confirm');
        await nextTick();

        expect(findCancelConfirmationModal().props('loading')).toBe(true);

        // Resolve the promise to clean up
        resolveRequest({});
        await waitForPromises();
      });
    });
  });

  describe('Retry session functionality', () => {
    beforeEach(async () => {
      await createWrapper();
    });

    it('passes the restart permission down to AgentFlowDetails', () => {
      expect(findAgentFlowDetails().props('canRestartWorkflow')).toBe(true);
    });

    describe('when the session is retried', () => {
      beforeEach(async () => {
        const mockRoute = reactive({ params: { id: agentFlowId } });
        await createWrapper({}, mockRoute);
        restartWorkflow.mockResolvedValue({ data: { id: 42 } });
        routerPush.mockImplementation(({ params }) => {
          mockRoute.params = params;
          return Promise.resolve();
        });

        findAgentFlowDetails().vm.$emit('retry-session');
        await waitForPromises();
      });

      it('calls restartWorkflow', () => {
        expect(restartWorkflow).toHaveBeenCalledWith(agentFlowId);
      });

      it('navigates to the newly created session', () => {
        expect(routerPush).toHaveBeenCalledWith({
          name: AGENTS_PLATFORM_SHOW_ROUTE,
          params: { id: '42' },
        });
      });

      it('shows a success alert', () => {
        expect(findAlert()).toMatchObject({
          message: 'Session has been restarted successfully.',
          variant: 'success',
        });
      });
    });

    describe('when the new session opens in a new instance', () => {
      beforeEach(async () => {
        restartWorkflow.mockResolvedValue({ data: { id: 42 } });

        findAgentFlowDetails().vm.$emit('retry-session');
        await waitForPromises();
        await remountOnSameCache({ params: { id: '42' } });
      });

      it('shows the success alert in the new instance', () => {
        expect(findAlert()).toMatchObject({
          message: 'Session has been restarted successfully.',
          variant: 'success',
        });
      });
    });

    describe('when navigating to the new session fails', () => {
      beforeEach(async () => {
        restartWorkflow.mockResolvedValue({ data: { id: 42 } });
        routerPush.mockRejectedValue(new Error('navigation failed'));

        findAgentFlowDetails().vm.$emit('retry-session');
        await waitForPromises();
      });

      it('does not claim the retry failed', () => {
        expect(findAlert()).toMatchObject({
          message: 'Session restarted, but the new session could not be opened.',
          variant: 'warning',
        });
      });

      describe('when the new session is opened later', () => {
        beforeEach(async () => {
          await remountOnSameCache({ params: { id: '42' } });
        });

        it('does not show the success alert', () => {
          expect(findAlert()).toBeNull();
        });
      });
    });

    describe('when the request fails', () => {
      const mockError = {
        response: { status: 409, data: { message: 'Workflow is already being restarted' } },
      };

      beforeEach(async () => {
        jest.spyOn(Sentry, 'captureException');
        restartWorkflow.mockRejectedValue(mockError);

        findAgentFlowDetails().vm.$emit('retry-session');
        await waitForPromises();
      });

      it('shows the server error inside the session view instead of a page-level alert', () => {
        expect(findAgentFlowDetails().props('actionErrorMessage')).toBe(
          'Workflow is already being restarted',
        );
        expect(createAlert).not.toHaveBeenCalled();
      });

      it('reports the error', () => {
        expect(Sentry.captureException).toHaveBeenCalledWith(mockError);
      });

      describe('when the session is retried again', () => {
        beforeEach(async () => {
          restartWorkflow.mockReturnValue(new Promise(() => {}));

          findAgentFlowDetails().vm.$emit('retry-session');
          await nextTick();
        });

        it('clears the previous error', () => {
          expect(findAgentFlowDetails().props('actionErrorMessage')).toBe('');
        });
      });

      it('does not navigate', () => {
        expect(routerPush).not.toHaveBeenCalled();
      });

      it('clears the loading state so the button can be used again', () => {
        expect(findAgentFlowDetails().props('isRetrying')).toBe(false);
      });
    });

    describe('when the request fails without a server message', () => {
      beforeEach(async () => {
        restartWorkflow.mockRejectedValue(new Error('Network error'));

        findAgentFlowDetails().vm.$emit('retry-session');
        await waitForPromises();
      });

      it('shows the default error inside the session view', () => {
        expect(findAgentFlowDetails().props('actionErrorMessage')).toBe(
          'Failed to retry session. Please try again.',
        );
      });
    });

    describe('when revisiting the session', () => {
      let apolloProvider;

      const mountOnSharedCache = () => {
        wrapper = shallowMountExtended(DuoAgentsPlatformShow, {
          apolloProvider,
          mocks: { $route: defaultMockRoute, $router: { push: routerPush } },
        });

        return waitForPromises();
      };

      const revisit = async () => {
        wrapper.destroy();
        getAgentFlowHandler.mockClear();
        await mountOnSharedCache();
      };

      beforeEach(async () => {
        wrapper.destroy();
        jest.useFakeTimers();
        apolloProvider = createMockApollo([
          [getAgentFlow, getAgentFlowHandler],
          [getAgentFlowLinkedItems, getLinkedItemsHandler],
        ]);
        await mountOnSharedCache();

        const [{ node }] = mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges;
        getAgentFlowHandler.mockResolvedValue({
          data: {
            duoWorkflowWorkflows: {
              ...mockGetAgentFlowResponse.data.duoWorkflowWorkflows,
              edges: [{ node: { ...node, restartedAs: mockRestartedAs } }],
            },
          },
        });
      });

      afterEach(() => {
        jest.useRealTimers();
      });

      describe('after retrying it', () => {
        beforeEach(async () => {
          getAgentFlowHandler.mockClear();
          restartWorkflow.mockResolvedValue({ data: { id: 42 } });
          findAgentFlowDetails().vm.$emit('retry-session');
          await waitForPromises();
          jest.advanceTimersByTime(1);
          await waitForPromises();
        });

        it('does not fetch the session it is leaving', () => {
          expect(getAgentFlowHandler).not.toHaveBeenCalled();
        });

        it('fetches the session once on the next visit and links it to its retry', async () => {
          await revisit();

          expect(getAgentFlowHandler).toHaveBeenCalledTimes(1);
          expect(findAgentFlowDetails().props('restartedAs')).toEqual(mockRestartedAs);
        });
      });

      describe('after the retry fails', () => {
        beforeEach(async () => {
          restartWorkflow.mockRejectedValue(new Error('failed'));
          findAgentFlowDetails().vm.$emit('retry-session');
          await waitForPromises();
          await revisit();
        });

        it('shows the cached session without fetching it', () => {
          expect(getAgentFlowHandler).not.toHaveBeenCalled();
          expect(findAgentFlowDetails().props('restartedAs')).toBeNull();
        });
      });
    });

    describe('while the request is in flight', () => {
      let resolveRequest;

      beforeEach(async () => {
        restartWorkflow.mockImplementation(
          () =>
            new Promise((resolve) => {
              resolveRequest = resolve;
            }),
        );

        findAgentFlowDetails().vm.$emit('retry-session');
        await nextTick();
      });

      it('reports the loading state', () => {
        expect(findAgentFlowDetails().props('isRetrying')).toBe(true);
      });

      it('clears the loading state once the request resolves', async () => {
        resolveRequest({ data: { id: 42 } });
        await waitForPromises();

        expect(findAgentFlowDetails().props('isRetrying')).toBe(false);
      });
    });
  });

  describe('session messages', () => {
    const [{ node: mockNode }] = mockGetAgentFlowResponse.data.duoWorkflowWorkflows.edges;

    const buildMessage = (content) => ({ ...mockDuoMessages[1], content });

    const buildPageInfo = (hasPreviousPage, startCursor) => ({
      __typename: 'PageInfo',
      hasPreviousPage,
      startCursor,
    });

    const buildNewestMessagesResponse = (
      cursors,
      { hasPreviousPage = true, workflowId = agentFlowId, latestTodoDuoMessage = null } = {},
    ) => ({
      data: {
        duoWorkflowWorkflows: {
          edges: [
            {
              node: {
                ...mockNode,
                id: convertToGraphQLId(TYPENAME_AI_DUO_WORKFLOW, workflowId),
                latestCheckpoint: {
                  __typename: 'DuoWorkflowEvent',
                  messages: {
                    __typename: 'DuoMessageConnection',
                    edges: cursors.map((cursor) => ({
                      __typename: 'DuoMessageEdge',
                      cursor,
                      node: buildMessage(cursor),
                    })),
                    pageInfo: buildPageInfo(hasPreviousPage, cursors[0]),
                  },
                  latestTodoDuoMessage,
                },
              },
            },
          ],
        },
      },
    });

    const buildOlderMessagesResponse = (cursors, { hasPreviousPage = false } = {}) => ({
      data: {
        duoWorkflowWorkflows: {
          edges: [
            {
              node: {
                __typename: 'DuoWorkflow',
                id: mockNode.id,
                latestCheckpoint: {
                  __typename: 'DuoWorkflowEvent',
                  messages: {
                    __typename: 'DuoMessageConnection',
                    nodes: cursors.map((cursor) => buildMessage(cursor)),
                    pageInfo: buildPageInfo(hasPreviousPage, cursors[0]),
                  },
                },
              },
            },
          ],
        },
      },
    });

    const findMessageContents = () =>
      findAgentFlowDetails()
        .props('duoMessages')
        .map(({ content }) => content);

    const loadOlderMessages = () => {
      findAgentFlowDetails().vm.$emit('load-older-messages');
      return waitForPromises();
    };

    const startLoadingOlderMessages = () => {
      const request = {};
      getAgentFlowMessagesHandler.mockReturnValueOnce(
        new Promise((resolve, reject) => {
          Object.assign(request, { resolve, reject });
        }),
      );
      findAgentFlowDetails().vm.$emit('load-older-messages');
      return request;
    };

    const pollOnce = () => {
      jest.advanceTimersByTime(DUO_AGENT_PLATFORM_POLLING_INTERVAL);
      return waitForPromises();
    };

    beforeEach(() => {
      jest.useFakeTimers();
      getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['c3', 'c4']));
    });

    afterEach(() => {
      jest.useRealTimers();
    });

    describe('message kind filter', () => {
      let mockRoute;

      const setKinds = (kinds) => {
        findAgentFlowDetails().vm.$emit('kinds-change', kinds);
        return waitForPromises();
      };

      beforeEach(async () => {
        mockRoute = reactive({ params: { id: agentFlowId }, query: {} });
        routerReplace.mockImplementation(({ query }) => {
          mockRoute.query = query;
          return Promise.resolve();
        });
        await createWrapper({}, mockRoute);
      });

      it('starts with no kinds selected and no kinds filter in the query', () => {
        expect(findAgentFlowDetails().props('selectedKinds')).toEqual([]);
        expect(getAgentFlowHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({ kinds: null }),
        );
      });

      describe('when the emitted selection matches the current one', () => {
        beforeEach(async () => {
          await setKinds([]);
        });

        it('does not touch the route', () => {
          expect(routerReplace).not.toHaveBeenCalled();
        });
      });

      describe('when the route already carries a kinds filter', () => {
        beforeEach(async () => {
          getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['t1', 't2']));
          mockRoute = reactive({
            params: { id: agentFlowId },
            query: { kinds: ['tool', 'bogus'] },
          });
          await createWrapper({}, mockRoute);
        });

        it('selects the known kinds from the query and requests the filtered page', () => {
          expect(findAgentFlowDetails().props('selectedKinds')).toEqual(['TOOL']);
          expect(getAgentFlowHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ kinds: ['TOOL'] }),
          );
          expect(findMessageContents()).toEqual(['t1', 't2']);
        });
      });

      describe('when the sessionDetailsEnhancements flag is disabled', () => {
        beforeEach(async () => {
          mockRoute = reactive({ params: { id: agentFlowId }, query: { kinds: ['tool'] } });
          await createWrapper({}, mockRoute, { glFeatures: { sessionDetailsEnhancements: false } });
        });

        it('ignores the kinds in the route and requests the session unfiltered', () => {
          expect(findAgentFlowDetails().props('selectedKinds')).toEqual([]);
          expect(getAgentFlowHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ kinds: null }),
          );
        });
      });

      describe('when kinds are selected', () => {
        beforeEach(async () => {
          getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['t1', 't2']));
          await setKinds(['TOOL']);
        });

        it('writes the selection to the route query in place', () => {
          expect(routerReplace).toHaveBeenCalledTimes(1);
          expect(routerReplace).toHaveBeenCalledWith({ query: { kinds: ['tool'] } });
        });

        it('passes the selection down and refetches the newest page with the kinds filter', () => {
          expect(findAgentFlowDetails().props('selectedKinds')).toEqual(['TOOL']);
          expect(getAgentFlowHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ kinds: ['TOOL'], messagesPageSize: 100 }),
          );
        });

        it('replaces the shown messages with the filtered page', () => {
          expect(findMessageContents()).toEqual(['t1', 't2']);
          expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(true);
        });

        it('pages back within the filtered list', async () => {
          getAgentFlowMessagesHandler.mockResolvedValue(buildOlderMessagesResponse(['t0']));
          await loadOlderMessages();

          expect(getAgentFlowMessagesHandler).toHaveBeenCalledWith({
            workflowId: graphqlWorkflowId,
            before: 't1',
            pageSize: DUO_AGENT_PLATFORM_MESSAGES_PAGE_SIZE,
            kinds: ['TOOL'],
            search: null,
          });
          expect(findMessageContents()).toEqual(['t0', 't1', 't2']);
        });

        describe('when the selection is cleared', () => {
          beforeEach(async () => {
            getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['c3', 'c4']));
            await setKinds([]);
          });

          it('drops the kinds filter from the route query and refetches unfiltered', () => {
            expect(routerReplace).toHaveBeenLastCalledWith({ query: {} });
            expect(findAgentFlowDetails().props('selectedKinds')).toEqual([]);
            expect(getAgentFlowHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({ kinds: null }),
            );
            expect(findMessageContents()).toEqual(['c3', 'c4']);
          });
        });

        describe('when the route switches to another session', () => {
          beforeEach(async () => {
            getAgentFlowHandler.mockResolvedValue(
              buildNewestMessagesResponse(['n1'], { workflowId: '2' }),
            );
            mockRoute.params.id = '2';
            mockRoute.query = {};
            await waitForPromises();
          });

          it('requests the new session with the kinds from its own route', () => {
            expect(findAgentFlowDetails().props('selectedKinds')).toEqual([]);
            expect(getAgentFlowHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({
                workflowId: convertToGraphQLId(TYPENAME_AI_DUO_WORKFLOW, '2'),
                kinds: null,
                search: null,
              }),
            );
          });
        });
      });

      describe('while the filtered newest page is still loading', () => {
        let filteredPage;

        beforeEach(async () => {
          filteredPage = {};
          getAgentFlowHandler.mockReturnValue(
            new Promise((resolve) => {
              filteredPage.resolve = resolve;
            }),
          );
          await setKinds(['TOOL']);
        });

        it('still offers the load button from the unfiltered page', () => {
          expect(findMessageContents()).toEqual(['c3', 'c4']);
          expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(true);
        });

        it('drops a load request instead of paging from the unfiltered cursor', async () => {
          await loadOlderMessages();

          expect(getAgentFlowMessagesHandler).not.toHaveBeenCalled();
          expect(findAgentFlowDetails().props('isLoadingOlderMessages')).toBe(false);
        });

        it('pages from the filtered cursor once the filtered page arrives', async () => {
          await loadOlderMessages();
          filteredPage.resolve(buildNewestMessagesResponse(['t1', 't2']));
          await waitForPromises();

          getAgentFlowMessagesHandler.mockResolvedValue(buildOlderMessagesResponse(['t0']));
          await loadOlderMessages();

          expect(getAgentFlowMessagesHandler).toHaveBeenCalledTimes(1);
          expect(getAgentFlowMessagesHandler).toHaveBeenCalledWith(
            expect.objectContaining({ before: 't1', kinds: ['TOOL'] }),
          );
          expect(findMessageContents()).toEqual(['t0', 't1', 't2']);
        });
      });

      describe('when kinds are selected after older messages were loaded', () => {
        beforeEach(async () => {
          getAgentFlowMessagesHandler.mockResolvedValue(buildOlderMessagesResponse(['c1', 'c2']));
          await loadOlderMessages();

          getAgentFlowHandler.mockResolvedValue(
            buildNewestMessagesResponse(['t1'], { hasPreviousPage: false }),
          );
          await setKinds(['TOOL']);
        });

        it('drops the older messages, which belong to the unfiltered list', () => {
          expect(findMessageContents()).toEqual(['t1']);
          expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(false);
        });
      });
    });

    describe('find in log', () => {
      let mockRoute;

      const setSearch = (term) => {
        findAgentFlowDetails().vm.$emit('search-change', term);
        return waitForPromises();
      };

      const createWrapperWithRoute = (query, provide = {}) => {
        mockRoute = reactive({ params: { id: agentFlowId }, query });
        routerReplace.mockImplementation(({ query: nextQuery }) => {
          mockRoute.query = nextQuery;
          return Promise.resolve();
        });
        return createWrapper({}, mockRoute, provide);
      };

      describe('with no search term in the route', () => {
        beforeEach(() => createWrapperWithRoute({}));

        it('passes an empty term down and requests the page without a search', () => {
          expect(findAgentFlowDetails().props('searchTerm')).toBe('');
          expect(getAgentFlowHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ search: null }),
          );
        });

        it('does not touch the route for a blank term', async () => {
          await setSearch('   ');

          expect(routerReplace).not.toHaveBeenCalled();
        });

        describe('when a term is entered', () => {
          beforeEach(async () => {
            getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['s1']));
            await setSearch('spec');
          });

          it('writes the term to the route query', () => {
            expect(routerReplace).toHaveBeenCalledWith({ query: { search: 'spec' } });
          });

          it('passes the term down and refetches the newest page with the search', () => {
            expect(findAgentFlowDetails().props('searchTerm')).toBe('spec');
            expect(getAgentFlowHandler).toHaveBeenLastCalledWith(
              expect.objectContaining({ search: 'spec', kinds: null }),
            );
            expect(findMessageContents()).toEqual(['s1']);
          });

          it('pages older matches with the same term', async () => {
            getAgentFlowMessagesHandler.mockResolvedValue(buildOlderMessagesResponse(['s0']));

            await loadOlderMessages();

            expect(getAgentFlowMessagesHandler).toHaveBeenCalledWith(
              expect.objectContaining({ before: 's1', search: 'spec', kinds: null }),
            );
            expect(findMessageContents()).toEqual(['s0', 's1']);
          });

          describe('when the same term is entered again', () => {
            beforeEach(async () => {
              routerReplace.mockClear();
              await setSearch('spec');
            });

            it('does not touch the route', () => {
              expect(routerReplace).not.toHaveBeenCalled();
            });
          });

          describe('when the term is cleared', () => {
            beforeEach(async () => {
              getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['c3', 'c4']));
              await setSearch('');
            });

            it('drops the search param and refetches without it', () => {
              expect(routerReplace).toHaveBeenLastCalledWith({ query: {} });
              expect(findAgentFlowDetails().props('searchTerm')).toBe('');
              expect(getAgentFlowHandler).toHaveBeenLastCalledWith(
                expect.objectContaining({ search: null }),
              );
              expect(findMessageContents()).toEqual(['c3', 'c4']);
            });
          });
        });

        describe('while the searched page is still loading', () => {
          beforeEach(async () => {
            getAgentFlowHandler.mockReturnValue(new Promise(() => {}));
            await setSearch('spec');
          });

          it('passes the term to the details component', () => {
            expect(findAgentFlowDetails().props('searchTerm')).toBe('spec');
          });
        });

        describe('when a term is entered after older messages were loaded', () => {
          beforeEach(async () => {
            getAgentFlowMessagesHandler.mockResolvedValue(buildOlderMessagesResponse(['c1', 'c2']));
            await loadOlderMessages();

            getAgentFlowHandler.mockResolvedValue(
              buildNewestMessagesResponse(['s1'], { hasPreviousPage: false }),
            );
            await setSearch('spec');
          });

          it('drops the older messages, which belong to the unfiltered list', () => {
            expect(findMessageContents()).toEqual(['s1']);
            expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(false);
          });
        });
      });

      describe('when the route already carries a search term and a kinds filter', () => {
        beforeEach(() => createWrapperWithRoute({ search: 'spec', kinds: ['tool'] }));

        it('passes both down and requests the matching page', () => {
          expect(findAgentFlowDetails().props('searchTerm')).toBe('spec');
          expect(findAgentFlowDetails().props('selectedKinds')).toEqual(['TOOL']);
          expect(getAgentFlowHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ search: 'spec', kinds: ['TOOL'] }),
          );
        });
      });

      describe('when the sessionDetailsEnhancements flag is disabled', () => {
        beforeEach(() =>
          createWrapperWithRoute(
            { search: 'spec' },
            { glFeatures: { sessionDetailsEnhancements: false } },
          ),
        );

        it('ignores the term in the route and requests the session without a search', () => {
          expect(findAgentFlowDetails().props('searchTerm')).toBe('');
          expect(getAgentFlowHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ search: null }),
          );
        });
      });
    });

    describe('when the newest page has older messages before it', () => {
      let mockRoute;

      beforeEach(async () => {
        mockRoute = reactive({ params: { id: agentFlowId } });
        await createWrapper({}, mockRoute);
      });

      it('passes the newest messages and that older ones exist', () => {
        expect(findMessageContents()).toEqual(['c3', 'c4']);
        expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(true);
      });

      describe('when more new messages arrive than one page holds before any messages are kept', () => {
        beforeEach(async () => {
          getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['c9', 'c10']));
          await pollOnce();
        });

        it('shows the newest page', () => {
          expect(findMessageContents()).toEqual(['c9', 'c10']);
          expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(true);
        });
      });

      describe('when new messages move the newest page forward', () => {
        beforeEach(async () => {
          getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['c4', 'c5']));
          await pollOnce();
        });

        it('keeps the messages that moved out of the newest page', () => {
          expect(findMessageContents()).toEqual(['c3', 'c4', 'c5']);
          expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(true);
        });

        describe('when older messages are loaded', () => {
          beforeEach(async () => {
            getAgentFlowMessagesHandler.mockResolvedValue(buildOlderMessagesResponse(['c1', 'c2']));
            await loadOlderMessages();
          });

          it('requests the page before the oldest message shown', () => {
            expect(getAgentFlowMessagesHandler).toHaveBeenCalledWith(
              expect.objectContaining({ before: 'c3' }),
            );
          });

          it('keeps every message once, in order', () => {
            expect(findMessageContents()).toEqual(['c1', 'c2', 'c3', 'c4', 'c5']);
          });
        });

        describe('when more new messages arrive than one page holds', () => {
          beforeEach(async () => {
            getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['c9', 'c10']));
            await pollOnce();
          });

          it('drops the kept messages and shows the newest page', () => {
            expect(findMessageContents()).toEqual(['c9', 'c10']);
            expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(true);
          });
        });

        describe('when navigating to another session', () => {
          beforeEach(async () => {
            getAgentFlowHandler.mockResolvedValue(
              buildNewestMessagesResponse(['c5', 'c6'], { workflowId: '2' }),
            );
            mockRoute.params = { id: '2' };
            await waitForPromises();
          });

          it('drops the kept messages of the previous session', () => {
            expect(findMessageContents()).toEqual(['c5', 'c6']);
          });
        });

        describe('when navigating to another session that fails to load', () => {
          beforeEach(async () => {
            getAgentFlowHandler.mockRejectedValue(new Error('Network error'));
            mockRoute.params = { id: '2' };
            await waitForPromises();
          });

          it('drops the messages of the previous session', () => {
            expect(findMessageContents()).toEqual([]);
            expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(false);
          });
        });
      });

      describe('while older messages are loading', () => {
        beforeEach(async () => {
          startLoadingOlderMessages();
          await nextTick();
        });

        it('passes the loading state', () => {
          expect(findAgentFlowDetails().props('isLoadingOlderMessages')).toBe(true);
        });
      });

      describe('when older messages are loaded', () => {
        beforeEach(async () => {
          getAgentFlowMessagesHandler.mockResolvedValue(buildOlderMessagesResponse(['c1', 'c2']));
          await loadOlderMessages();
        });

        it('requests the page before the newest messages', () => {
          expect(getAgentFlowMessagesHandler).toHaveBeenCalledWith({
            workflowId: graphqlWorkflowId,
            before: 'c3',
            pageSize: DUO_AGENT_PLATFORM_MESSAGES_PAGE_SIZE,
            kinds: null,
            search: null,
          });
        });

        it('shows the older messages above the newest ones', () => {
          expect(findMessageContents()).toEqual(['c1', 'c2', 'c3', 'c4']);
          expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(false);
          expect(findAgentFlowDetails().props('isLoadingOlderMessages')).toBe(false);
        });

        it('announces that earlier messages loaded', () => {
          expect(wrapper.element.ariaNotify).toHaveBeenCalledWith('Earlier messages loaded.');
        });

        describe('when new messages move the newest page forward', () => {
          beforeEach(async () => {
            getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['c4', 'c5']));
            await pollOnce();
          });

          it('keeps every message once, in order', () => {
            expect(findMessageContents()).toEqual(['c1', 'c2', 'c3', 'c4', 'c5']);
            expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(false);
          });
        });
      });

      describe('when the newest page moves forward while older messages are loading', () => {
        let request;

        beforeEach(async () => {
          request = startLoadingOlderMessages();
          getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['c4', 'c5']));
          await pollOnce();

          request.resolve(buildOlderMessagesResponse(['c1', 'c2']));
          await waitForPromises();
        });

        it('keeps every message once, in order', () => {
          expect(findMessageContents()).toEqual(['c1', 'c2', 'c3', 'c4', 'c5']);
        });
      });

      describe('when more new messages arrive than one page holds while older messages are loading', () => {
        let request;

        beforeEach(async () => {
          request = startLoadingOlderMessages();
          getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['c9', 'c10']));
          await pollOnce();

          request.resolve(buildOlderMessagesResponse(['c1', 'c2']));
          await waitForPromises();
        });

        it('shows the newest page and lets the user load older messages', () => {
          expect(findMessageContents()).toEqual(['c9', 'c10']);
          expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(true);
          expect(findAgentFlowDetails().props('isLoadingOlderMessages')).toBe(false);
        });
      });

      describe('when older messages are requested again while they are loading', () => {
        beforeEach(() => {
          getAgentFlowMessagesHandler.mockResolvedValue(buildOlderMessagesResponse(['c1', 'c2']));
          findAgentFlowDetails().vm.$emit('load-older-messages');
          return loadOlderMessages();
        });

        it('adds the older messages once', () => {
          expect(findMessageContents()).toEqual(['c1', 'c2', 'c3', 'c4']);
        });
      });

      describe('when navigating to another session while older messages are loading', () => {
        let request;

        beforeEach(async () => {
          request = startLoadingOlderMessages();
          getAgentFlowHandler.mockResolvedValue(
            buildNewestMessagesResponse(['c3', 'c4'], { workflowId: '2' }),
          );
          mockRoute.params = { id: '2' };
          await waitForPromises();

          request.resolve(buildOlderMessagesResponse(['c1', 'c2']));
          await waitForPromises();
        });

        it('ignores the older messages of the previous session', () => {
          expect(findMessageContents()).toEqual(['c3', 'c4']);
          expect(findAgentFlowDetails().props('isLoadingOlderMessages')).toBe(false);
        });
      });

      describe('when loading older messages on another session before the previous load finishes', () => {
        let request;

        beforeEach(async () => {
          request = startLoadingOlderMessages();
          getAgentFlowHandler.mockResolvedValue(
            buildNewestMessagesResponse(['c3', 'c4'], { workflowId: '2' }),
          );
          mockRoute.params = { id: '2' };
          await waitForPromises();

          startLoadingOlderMessages();
          request.resolve(buildOlderMessagesResponse(['c1', 'c2']));
          await waitForPromises();
        });

        it('keeps loading the older messages of the new session', () => {
          expect(findAgentFlowDetails().props('isLoadingOlderMessages')).toBe(true);
        });
      });

      describe('when navigating to another session before loading older messages fails', () => {
        let request;

        beforeEach(async () => {
          request = startLoadingOlderMessages();
          getAgentFlowHandler.mockResolvedValue(
            buildNewestMessagesResponse(['c3', 'c4'], { workflowId: '2' }),
          );
          mockRoute.params = { id: '2' };
          await waitForPromises();

          request.reject(new Error('Network error'));
          await waitForPromises();
        });

        it('does not show an error on the new session', () => {
          expect(findAlert()).toBeNull();
        });
      });

      describe('when leaving the page before loading older messages fails', () => {
        beforeEach(async () => {
          jest.spyOn(Sentry, 'captureException');
          getAgentFlowMessagesHandler.mockRejectedValue(new Error('Network error'));
          findAgentFlowDetails().vm.$emit('load-older-messages');
          wrapper.destroy();
          await waitForPromises();
        });

        it('does not report an error', () => {
          expect(Sentry.captureException).not.toHaveBeenCalled();
        });
      });

      describe('when a later older page fails', () => {
        beforeEach(async () => {
          getAgentFlowMessagesHandler.mockResolvedValueOnce(
            buildOlderMessagesResponse(['c1', 'c2'], { hasPreviousPage: true }),
          );
          await loadOlderMessages();

          getAgentFlowMessagesHandler.mockRejectedValueOnce(new Error('Network error'));
          await loadOlderMessages();
        });

        it('keeps the messages already loaded', () => {
          expect(findMessageContents()).toEqual(['c1', 'c2', 'c3', 'c4']);
          expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(true);
        });
      });

      describe('when loading older messages fails', () => {
        beforeEach(async () => {
          getAgentFlowMessagesHandler.mockRejectedValue(new Error('Network error'));
          await loadOlderMessages();
        });

        it('shows an error', () => {
          expect(findAlert()).toMatchObject({
            message: 'Failed to load earlier messages. Please try again.',
            variant: 'danger',
          });
        });

        it('keeps the newest messages and lets the user try again', () => {
          expect(findMessageContents()).toEqual(['c3', 'c4']);
          expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(true);
          expect(findAgentFlowDetails().props('isLoadingOlderMessages')).toBe(false);
        });

        it('does not announce that earlier messages loaded', () => {
          expect(wrapper.element.ariaNotify).not.toHaveBeenCalled();
        });

        describe('when the user tries again', () => {
          beforeEach(async () => {
            getAgentFlowMessagesHandler.mockResolvedValue(buildOlderMessagesResponse(['c1', 'c2']));
            await loadOlderMessages();
          });

          it('dismisses the error', () => {
            expect(findAlert()).toBeNull();
          });
        });

        describe('when navigating to another session', () => {
          beforeEach(async () => {
            getAgentFlowHandler.mockResolvedValue(
              buildNewestMessagesResponse(['c3', 'c4'], { workflowId: '2' }),
            );
            mockRoute.params = { id: '2' };
            await waitForPromises();
          });

          it('dismisses the error', () => {
            expect(findAlert()).toBeNull();
          });

          it('does not bring the error back on returning', async () => {
            mockRoute.params = { id: agentFlowId };
            await waitForPromises();

            expect(findAlert()).toBeNull();
          });
        });

        describe('when the view closes and reopens', () => {
          beforeEach(async () => {
            await remountOnSameCache({ params: { id: agentFlowId }, query: {} });
          });

          it('does not bring the error back', () => {
            expect(findAlert()).toBeNull();
          });
        });

        describe('when a new view opens on the next session', () => {
          beforeEach(async () => {
            getAgentFlowHandler.mockResolvedValue(
              buildNewestMessagesResponse(['c3', 'c4'], { workflowId: '2' }),
            );
            mockRoute.params = { id: '2' };
            await remountOnSameCache({ params: { id: '2' }, query: {} });

            getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['c3', 'c4']));
            await remountOnSameCache({ params: { id: agentFlowId }, query: {} });
          });

          it('does not bring the error back on returning', () => {
            expect(findAlert()).toBeNull();
          });
        });

        describe('when the session is retried', () => {
          beforeEach(async () => {
            restartWorkflow.mockResolvedValue({ data: { id: 42 } });
            routerPush.mockImplementation(({ params }) => {
              mockRoute.params = params;
              return Promise.resolve();
            });

            findAgentFlowDetails().vm.$emit('retry-session');
            await waitForPromises();
          });

          it('shows the success alert of the new session', () => {
            expect(findAlert()).toMatchObject({
              message: 'Session has been restarted successfully.',
              variant: 'success',
            });
          });
        });
      });
    });

    describe('when the first page starts at the beginning of the session', () => {
      beforeEach(async () => {
        getAgentFlowHandler.mockResolvedValue(
          buildNewestMessagesResponse(['c1', 'c2'], { hasPreviousPage: false }),
        );
        await createWrapper({}, { params: { id: agentFlowId } });
      });

      describe('when new messages move the newest page forward', () => {
        beforeEach(async () => {
          getAgentFlowHandler.mockResolvedValue(buildNewestMessagesResponse(['c2', 'c3']));
          await pollOnce();
        });

        it('keeps every message from the beginning of the session', () => {
          expect(findMessageContents()).toEqual(['c1', 'c2', 'c3']);
          expect(findAgentFlowDetails().props('hasOlderMessages')).toBe(false);
        });
      });
    });

    describe('when the latest todo message is older than the newest page', () => {
      const latestTodoDuoMessage = buildMessage('Latest todo');

      beforeEach(async () => {
        getAgentFlowHandler.mockResolvedValue(
          buildNewestMessagesResponse(['c3', 'c4'], { latestTodoDuoMessage }),
        );
        await createWrapper({}, { params: { id: agentFlowId } });
      });

      it('passes the latest todo message', () => {
        expect(findAgentFlowDetails().props('latestTodoMessage')).toEqual(latestTodoDuoMessage);
      });
    });
  });
});
