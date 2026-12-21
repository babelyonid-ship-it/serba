import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { RENDER_ALL_SLOTS_TEMPLATE, stubComponent } from 'helpers/stub_component';
import DetailLayout from '~/vue_shared/components/detail_layout.vue';
import PanelActionsPortal from '~/vue_shared/components/panel_actions_portal.vue';
import AgentFlowDetails from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_details.vue';
import AgentFlowHeader from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_header.vue';
import AgentFlowDetailsPanel from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_details_panel.vue';
import AgentFlowDetailsOverlay from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_details_overlay.vue';
import { toggleInfoToggle } from 'ee/ai/graphql';
import AgentTodos from 'ee/ai/duo_agents_platform/pages/show/components/agent_todos.vue';
import AgentActivityLogs from 'ee/ai/duo_agents_platform/pages/show/components/agent_activity_logs.vue';
import AgentFlowErrorAlert from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_error_alert.vue';
import AgentFlowLinkedItems from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_linked_items.vue';
import {
  dismissSessionAlert,
  writeSessionAlert,
} from 'ee/ai/duo_agents_platform/utils/session_alert';
import AgentSessionAlert from 'ee/ai/duo_agents_platform/pages/show/components/agent_session_alert.vue';
import AgentSessionFollowUp from 'ee/ai/duo_agents_platform/pages/show/components/agent_session_follow_up.vue';
import AgentSessionActions from 'ee/ai/duo_agents_platform/pages/show/components/agent_session_actions.vue';
import AgentFlowSidePanelLayout from 'ee/ai/duo_agents_platform/pages/show/components/agent_flow_side_panel_layout.vue';
import DuoChatScrollRegion from 'ee/ai/duo_agentic_chat/components/duo_chat_scroll_region.vue';
import NoCreditsBanner from 'ee/ai/duo_agents_platform/components/common/no_credits_banner.vue';
import UsageBillingForbiddenBanner from 'ee/ai/duo_agents_platform/components/common/usage_billing_forbidden_banner.vue';

import getAgentFlowLinkedItemsFixture from 'test_fixtures/graphql/ai/duo_agents_platform/get_agent_flow_linked_items.query.graphql.json';
import {
  mockDuoMessages,
  mockUser1,
  mockWorkItem,
  mockMergeRequest,
  mockFlowTrigger,
  mockRestartedAs,
} from 'ee_jest/ai/mocks';

const linkedItemsNode = getAgentFlowLinkedItemsFixture.data.duoWorkflowWorkflows.edges[0].node;
const fixtureWorkItemLinks = linkedItemsNode.workItemLinks.nodes;
const fixtureMergeRequestLinks = linkedItemsNode.mergeRequestLinks.nodes;
const fixtureNoteLinks = linkedItemsNode.noteLinks.nodes;
const fixturePipelineLinks = linkedItemsNode.pipelineLinks.nodes;
const fixtureWorkflowLinks = linkedItemsNode.workflowLinks.nodes;

jest.mock('ee/ai/graphql', () => ({
  ...jest.requireActual('ee/ai/graphql'),
  toggleInfoToggle: jest.fn(),
}));

Vue.use(VueApollo);

describe('AgentFlowDetails', () => {
  let wrapper;

  const defaultProject = {
    id: 'gid://gitlab/Project/1',
    name: 'Test Project',
    fullPath: 'gitlab-org/test-project',
    namespace: {
      id: 'gid://gitlab/Group/1',
      name: 'gitlab-org',
    },
  };

  const defaultProps = {
    isLoading: false,
    status: 'RUNNING',
    humanStatus: 'Running',
    agentFlowDefinition: 'software_development',
    agentName: 'Planner',
    aiCatalogItemPath: '/explore/ai-catalog/flows/1799',
    title: 'Roll out API rate limiting',
    duoMessages: mockDuoMessages,
    allExecutorUrls: ['https://gitlab.com/gitlab-org/gitlab/-/jobs/123'],
    createdAt: '2023-01-01T00:54:00Z',
    updatedAt: '2024-01-02T00:34:00Z',
    user: mockUser1,
    workflowId: '123',
    canUpdateWorkflow: true,
    workItem: mockWorkItem,
    mergeRequest: mockMergeRequest,
    workItemLinks: fixtureWorkItemLinks,
    mergeRequestLinks: fixtureMergeRequestLinks,
    noteLinks: fixtureNoteLinks,
    pipelineLinks: fixturePipelineLinks,
    workflowLinks: fixtureWorkflowLinks,
    triggerSource: 'SCHEDULED',
    flowTrigger: mockFlowTrigger,
    project: defaultProject,
    restartedAs: mockRestartedAs,
  };

  const createComponent = ({ props = {}, provide = {}, apolloData = {}, apolloProvider } = {}) => {
    wrapper = shallowMountExtended(AgentFlowDetails, {
      apolloProvider,
      propsData: {
        ...defaultProps,
        ...props,
      },
      provide: {
        isSidePanelView: false,
        creditsAvailable: true,
        ...provide,
      },
      data() {
        return {
          infoToggleStates: {},
          ...apolloData,
        };
      },
      stubs: {
        DetailLayout: stubComponent(DetailLayout, { template: RENDER_ALL_SLOTS_TEMPLATE }),
        AgentFlowSidePanelLayout,
      },
    });
  };

  const findDetailLayout = () => wrapper.findComponent(DetailLayout);
  const findAgentFlowHeader = () => wrapper.findComponent(AgentFlowHeader);
  const findAgentSessionActions = () => wrapper.findComponent(AgentSessionActions);
  const findAgentFlowDetailsPanel = () => wrapper.findComponent(AgentFlowDetailsPanel);
  const findAgentTodos = () => wrapper.findComponent(AgentTodos);
  const findAgentActivityLogs = () => wrapper.findComponent(AgentActivityLogs);
  const findAgentFlowLinkedItems = () => wrapper.findComponent(AgentFlowLinkedItems);
  const findErrorAlert = () => wrapper.findComponent(AgentFlowErrorAlert);
  const findNoCreditsBanner = () => wrapper.findComponent(NoCreditsBanner);
  const findUsageBillingForbiddenBanner = () => wrapper.findComponent(UsageBillingForbiddenBanner);
  const findContainer = () => wrapper.findByTestId('agent-flow-details-wrapper');
  const findDetailsOverlay = () => wrapper.findComponent(AgentFlowDetailsOverlay);
  const findFollowUp = () => wrapper.findComponent(AgentSessionFollowUp);

  describe('follow-up', () => {
    describe('when the viewer cannot send messages', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render', () => {
        expect(findFollowUp().exists()).toBe(false);
      });
    });

    describe('while the session loads', () => {
      beforeEach(() => {
        createComponent({ props: { canSendMessage: true, isLoading: true } });
      });

      it('does not render', () => {
        expect(findFollowUp().exists()).toBe(false);
      });
    });

    describe('when the viewer can send messages', () => {
      beforeEach(() => {
        createComponent({
          props: { canSendMessage: true, status: 'IDLE', sessionUpdateCount: 4 },
        });
      });

      it('renders below the activity log', () => {
        expect(findFollowUp().props()).toEqual({
          workflowId: '123',
          status: 'IDLE',
          sessionUpdateCount: 4,
          storageKey: 'duoAgentSession.queuedPrompts.v1',
        });
        expect(
          findAgentActivityLogs().element.compareDocumentPosition(findFollowUp().element),
        ).toBe(Node.DOCUMENT_POSITION_FOLLOWING);
      });

      describe('when a message was sent', () => {
        beforeEach(() => {
          findFollowUp().vm.$emit('sent', 'hello');
        });

        it('emits message-sent', () => {
          expect(wrapper.emitted('message-sent')).toEqual([['hello']]);
        });
      });

      it('pins it to the bottom of the content column', () => {
        expect(findFollowUp().classes()).toContain('gl-sticky');
      });
    });

    describe('when the viewer can send messages in the side panel', () => {
      const findFooter = () => wrapper.findByTestId('side-panel-footer');

      beforeEach(() => {
        createComponent({
          props: { canSendMessage: true, status: 'IDLE', sessionUpdateCount: 4 },
          provide: { isSidePanelView: true },
        });
      });

      it('renders it in the pinned footer, above the session details', () => {
        expect(findContainer().findComponent(AgentSessionFollowUp).exists()).toBe(false);
        expect(findFooter().findComponent(AgentSessionFollowUp).props()).toEqual({
          workflowId: '123',
          status: 'IDLE',
          sessionUpdateCount: 4,
          storageKey: 'duoAgentSession.sidePanel.queuedPrompts.v1',
        });
        expect(findFollowUp().element.compareDocumentPosition(findDetailsOverlay().element)).toBe(
          Node.DOCUMENT_POSITION_FOLLOWING,
        );
      });

      describe('when a message was sent', () => {
        beforeEach(() => {
          findFollowUp().vm.$emit('sent', 'hello');
        });

        it('emits message-sent', () => {
          expect(wrapper.emitted('message-sent')).toEqual([['hello']]);
        });
      });
    });
  });

  describe('follow-up notice', () => {
    const findNotice = () => wrapper.findByTestId('follow-up-notice');

    const notice = 'Only the person who started this session can reply.';

    it('says why there is no follow-up input', () => {
      createComponent({ props: { followUpNotice: notice } });

      expect(findNotice().text()).toBe(notice);
    });

    it('does not render while the session loads', () => {
      createComponent({ props: { followUpNotice: notice, isLoading: true } });

      expect(findNotice().exists()).toBe(false);
    });

    it('does not render by default', () => {
      createComponent();

      expect(findNotice().exists()).toBe(false);
    });
  });

  describe('when not in side panel view', () => {
    beforeEach(() => {
      createComponent({ provide: { isSidePanelView: false } });
    });

    it('renders the agent flow header', () => {
      expect(findAgentFlowHeader().exists()).toBe(true);
    });

    it('renders the info and activity logs components', () => {
      expect(findAgentFlowDetailsPanel().exists()).toBe(true);
      expect(findAgentActivityLogs().exists()).toBe(true);
    });

    it('leaves out the content slot without a plan', () => {
      expect(wrapper.findByTestId('slot-default').exists()).toBe(false);
      expect(findAgentTodos().exists()).toBe(false);
    });

    it('renders the linked items in the widgets slot', () => {
      expect(
        wrapper.findByTestId('slot-widgets').findComponent(AgentFlowLinkedItems).exists(),
      ).toBe(true);
    });

    it('renders an Activity heading above the activity log in the activity slot', () => {
      const activity = wrapper.findByTestId('slot-activity');
      const heading = activity.find('h2');

      expect(heading.text()).toBe('Activity');
      expect(heading.classes()).toEqual(['gl-m-0', 'gl-text-size-h1', 'gl-leading-24']);
      expect(activity.findComponent(AgentActivityLogs).exists()).toBe(true);
    });

    describe('without activity, past retention', () => {
      beforeEach(() => {
        createComponent({
          props: { duoMessages: [], updatedAt: '2019-01-01T00:00:00Z' },
          provide: { isSidePanelView: false },
        });
      });

      it('leaves out the Activity heading, so the empty state carries it', () => {
        expect(wrapper.findByTestId('activity-heading').exists()).toBe(false);
        expect(findAgentActivityLogs().exists()).toBe(true);
      });
    });

    describe.each`
      status       | hasHeading
      ${'RUNNING'} | ${true}
      ${'FAILED'}  | ${false}
    `('without messages, within retention, with status $status', ({ status, hasHeading }) => {
      beforeEach(() => {
        createComponent({
          props: { duoMessages: [], status, updatedAt: new Date().toISOString() },
          provide: { isSidePanelView: false },
        });
      });

      it(`${hasHeading ? 'shows' : 'leaves out'} the Activity heading`, () => {
        expect(wrapper.findByTestId('activity-heading').exists()).toBe(hasHeading);
      });
    });

    describe('when filters hide every message', () => {
      beforeEach(() => {
        createComponent({
          props: { duoMessages: [], searchTerm: 'nothing' },
          provide: { isSidePanelView: false },
        });
      });

      it('keeps the Activity heading', () => {
        expect(wrapper.findByTestId('activity-heading').exists()).toBe(true);
      });
    });

    it('leaves the created session item out of the activity log', () => {
      expect(findAgentActivityLogs().props('showCreatedSession')).toBe(false);
    });

    describe('when there are no linked items', () => {
      beforeEach(() => {
        createComponent({
          props: {
            workItemLinks: [],
            mergeRequestLinks: [],
            noteLinks: [],
            pipelineLinks: [],
            workflowLinks: [],
            workItem: null,
            mergeRequest: null,
            flowTrigger: null,
          },
          provide: { isSidePanelView: false },
        });
      });

      it('leaves out the widgets slot', () => {
        expect(wrapper.findByTestId('slot-widgets').exists()).toBe(false);
      });
    });

    describe('when every link points to an artifact the user cannot read', () => {
      beforeEach(() => {
        createComponent({
          props: {
            workItemLinks: [{ id: 'wi-link', linkType: 'SOURCE', workItem: null }],
            mergeRequestLinks: [{ id: 'mr-link', linkType: 'CREATED', mergeRequest: null }],
            noteLinks: [],
            pipelineLinks: [],
            workflowLinks: [],
            workItem: null,
            mergeRequest: null,
            flowTrigger: null,
          },
          provide: { isSidePanelView: false },
        });
      });

      it('leaves out the widgets slot', () => {
        expect(wrapper.findByTestId('slot-widgets').exists()).toBe(false);
      });
    });

    describe('when the session has a plan', () => {
      beforeEach(() => {
        createComponent({
          props: { latestTodoMessage: mockDuoMessages[1] },
          provide: { isSidePanelView: false },
        });
      });

      it('renders the agent todos in the content slot', () => {
        expect(wrapper.findByTestId('slot-default').findComponent(AgentTodos).exists()).toBe(true);
      });
    });
  });

  describe('when in side panel view', () => {
    beforeEach(() => {
      createComponent({ provide: { isSidePanelView: true } });
    });

    it('renders the agent flow header in side panel mode', () => {
      expect(findAgentFlowHeader().exists()).toBe(true);
      expect(findAgentFlowHeader().props('isSidePanelView')).toBe(true);
    });

    it('renders the activity logs component', () => {
      expect(findAgentActivityLogs().exists()).toBe(true);
    });

    it('renders the agent todos component', () => {
      expect(findAgentTodos().exists()).toBe(true);
    });

    it('passes isSidePanelView to AgentTodos', () => {
      expect(findAgentTodos().props('isSidePanelView')).toBe(true);
    });

    it('keeps the created session item in the activity log', () => {
      expect(findAgentActivityLogs().props('showCreatedSession')).toBe(true);
    });
  });

  describe('props passing', () => {
    beforeEach(() => {
      createComponent();
    });

    it('passes isStartingTurn to AgentActivityLogs', () => {
      createComponent({ props: { isStartingTurn: true } });

      expect(findAgentActivityLogs().props('isStartingTurn')).toBe(true);
    });

    it('passes duoMessages to AgentActivityLogs', () => {
      expect(findAgentActivityLogs().props('duoMessages')).toEqual(mockDuoMessages);
    });

    it('passes hasOlderMessages to AgentActivityLogs', () => {
      expect(findAgentActivityLogs().props('hasOlderMessages')).toBe(false);
    });

    it('passes duoMessages, status, and isSidePanelView to AgentTodos', () => {
      createComponent({ props: { latestTodoMessage: mockDuoMessages[1] } });

      expect(findAgentTodos().props()).toEqual({
        duoMessages: [mockDuoMessages[1]],
        status: defaultProps.status,
        isSidePanelView: false,
      });
    });

    it('passes linked item props to AgentFlowLinkedItems', () => {
      expect(findAgentFlowLinkedItems().props()).toMatchObject({
        workItemLinks: fixtureWorkItemLinks,
        mergeRequestLinks: fixtureMergeRequestLinks,
        noteLinks: fixtureNoteLinks,
        pipelineLinks: fixturePipelineLinks,
        workflowLinks: fixtureWorkflowLinks,
        workItem: mockWorkItem,
        mergeRequest: mockMergeRequest,
        triggerSource: 'SCHEDULED',
        flowTrigger: mockFlowTrigger,
      });
    });

    it('passes correct props to AgentFlowDetailsPanel', () => {
      expect(findAgentFlowDetailsPanel().props()).toMatchObject({
        isLoading: defaultProps.isLoading,
        agentFlowDefinition: defaultProps.agentFlowDefinition,
        aiCatalogItemPath: defaultProps.aiCatalogItemPath,
        flowVersion: '',
        agentName: defaultProps.agentName,
        modelName: '',
        modelIdentifier: '',
        createdAt: defaultProps.createdAt,
        updatedAt: defaultProps.updatedAt,
        allExecutorUrls: defaultProps.allExecutorUrls,
        project: defaultProps.project,
      });
    });

    it('passes correct props to AgentFlowHeader', () => {
      expect(findAgentFlowHeader().props()).toMatchObject({
        isLoading: defaultProps.isLoading,
        isSidePanelView: false,
        status: defaultProps.status,
        humanStatus: defaultProps.humanStatus,
        createdAt: defaultProps.createdAt,
        updatedAt: defaultProps.updatedAt,
        project: defaultProps.project,
        user: defaultProps.user,
        canUpdateWorkflow: defaultProps.canUpdateWorkflow,
        restartedAs: defaultProps.restartedAs,
      });
    });
  });

  it('passes canSendMessage to AgentFlowHeader', () => {
    createComponent({ props: { canSendMessage: true } });

    expect(findAgentFlowHeader().props('canSendMessage')).toBe(true);
  });

  describe('when older messages exist', () => {
    beforeEach(() => {
      createComponent({ props: { hasOlderMessages: true } });
    });

    it('passes hasOlderMessages to AgentActivityLogs', () => {
      expect(findAgentActivityLogs().props('hasOlderMessages')).toBe(true);
    });

    describe('when AgentActivityLogs emits load-older-messages', () => {
      beforeEach(() => {
        findAgentActivityLogs().vm.$emit('load-older-messages');
      });

      it('emits load-older-messages', () => {
        expect(wrapper.emitted('load-older-messages')).toHaveLength(1);
      });
    });
  });

  describe('when older messages are loading', () => {
    beforeEach(() => {
      createComponent({ props: { hasOlderMessages: true, isLoadingOlderMessages: true } });
    });

    it('passes isLoadingOlderMessages to AgentActivityLogs', () => {
      expect(findAgentActivityLogs().props('isLoadingOlderMessages')).toBe(true);
    });
  });

  describe('when the latest todo message is passed', () => {
    const latestTodoMessage = { ...mockDuoMessages[1], content: 'Latest todo' };

    beforeEach(() => {
      createComponent({ props: { latestTodoMessage } });
    });

    it('passes only the latest todo message to AgentTodos', () => {
      expect(findAgentTodos().props('duoMessages')).toEqual([latestTodoMessage]);
    });
  });

  describe('page layout', () => {
    const findRail = () => wrapper.findByTestId('session-details-rail');

    describe('in page view', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders the DetailLayout with the session title and a sidebar toggle', () => {
        expect(findDetailLayout().props()).toMatchObject({
          heading: 'Roll out API rate limiting',
          loading: false,
          showSidebar: true,
          sidebarLabel: 'Session details',
          sidebarFirst: true,
          sidebarToggle: true,
        });
      });

      it('renders the session details in the sidebar', () => {
        expect(
          wrapper
            .findByTestId('slot-sidebar')
            .find('[data-testid="session-details-rail"]')
            .exists(),
        ).toBe(true);
      });

      it('renders the session metadata in the description', () => {
        expect(
          wrapper.findByTestId('slot-description').findComponent(AgentFlowHeader).exists(),
        ).toBe(true);
      });

      it('renders the session actions in the panel header actions', () => {
        expect(
          wrapper.findComponent(PanelActionsPortal).findComponent(AgentSessionActions).exists(),
        ).toBe(true);
      });

      it('passes the session state to the actions', () => {
        expect(findAgentSessionActions().props()).toMatchObject({
          status: defaultProps.status,
          canUpdateWorkflow: true,
          canRestartWorkflow: false,
          hasProject: true,
          isRetrying: false,
          readOnly: false,
        });
      });

      describe('when the sidebar is toggled', () => {
        beforeEach(async () => {
          findDetailLayout().vm.$emit('toggle-sidebar', false);
          await nextTick();
        });

        it('hides the session details', () => {
          expect(findDetailLayout().props('showSidebar')).toBe(false);
        });

        describe('when the sidebar is toggled again', () => {
          beforeEach(async () => {
            findDetailLayout().vm.$emit('toggle-sidebar', true);
            await nextTick();
          });

          it('shows the session details', () => {
            expect(findDetailLayout().props('showSidebar')).toBe(true);
          });
        });
      });

      describe.each(['cancel-session', 'retry-session'])('when the actions emit %s', (event) => {
        beforeEach(() => {
          findAgentSessionActions().vm.$emit(event);
        });

        it(`emits ${event}`, () => {
          expect(wrapper.emitted(event)).toEqual([[]]);
        });
      });
    });

    describe('in page view without a panel header, as in the Sessions drawer', () => {
      beforeEach(() => {
        createComponent({ provide: { isSidePanelView: false, hasPanelHeader: false } });
      });

      it('renders the session actions inline instead of in the panel header', () => {
        expect(wrapper.findComponent(PanelActionsPortal).exists()).toBe(false);
        expect(
          wrapper.findByTestId('slot-actions').findComponent(AgentSessionActions).exists(),
        ).toBe(true);
      });

      it('leaves out the sidebar toggle', () => {
        expect(findDetailLayout().props('sidebarToggle')).toBe(false);
      });
    });

    describe('in page view while the session loads', () => {
      beforeEach(() => {
        createComponent({ props: { isLoading: true } });
      });

      it('lets the DetailLayout show its skeleton', () => {
        expect(findDetailLayout().props('loading')).toBe(true);
      });

      it('passes no heading, so the heading skeleton shows instead of a fallback title', () => {
        expect(findDetailLayout().props('heading')).toBeNull();
      });

      it('does not render the session metadata', () => {
        expect(findAgentFlowHeader().exists()).toBe(false);
      });
    });

    describe('in side panel view', () => {
      beforeEach(() => {
        createComponent({ provide: { isSidePanelView: true } });
      });

      it('does not render the DetailLayout or the session details rail', () => {
        expect(findDetailLayout().exists()).toBe(false);
        expect(findRail().exists()).toBe(false);
      });

      it('renders the header and no panel header actions', () => {
        expect(findAgentFlowHeader().props('isSidePanelView')).toBe(true);
        expect(findAgentSessionActions().exists()).toBe(false);
      });

      describe.each(['cancel-session', 'retry-session'])('when the header emits %s', (event) => {
        beforeEach(() => {
          findAgentFlowHeader().vm.$emit(event);
        });

        it(`emits ${event}`, () => {
          expect(wrapper.emitted(event)).toEqual([[]]);
        });
      });
    });
  });

  describe('conversation scrolling', () => {
    const findScrollRegion = () => wrapper.findComponent(DuoChatScrollRegion);

    describe('in side panel view', () => {
      beforeEach(() => {
        createComponent({ provide: { isSidePanelView: true } });
      });

      it('scrolls the conversation the way web chat does, following the newest message', () => {
        expect(findScrollRegion().props('lastMessage')).toBe(mockDuoMessages.at(-1));
      });

      it('holds the activity log in the scroll region', () => {
        expect(findScrollRegion().findComponent(AgentActivityLogs).exists()).toBe(true);
      });

      it('keeps the session details below the scroll region', () => {
        expect(findScrollRegion().findComponent(AgentFlowDetailsOverlay).exists()).toBe(false);
        expect(findDetailsOverlay().exists()).toBe(true);
      });
    });

    describe('in page view', () => {
      beforeEach(() => {
        createComponent({ provide: { isSidePanelView: false } });
      });

      it('leaves the scrolling to the page', () => {
        expect(findScrollRegion().exists()).toBe(false);
        expect(findAgentActivityLogs().exists()).toBe(true);
      });
    });
  });

  describe('session details overlay', () => {
    describe('in side panel view', () => {
      beforeEach(() => {
        createComponent({ provide: { isSidePanelView: true } });
      });

      it('renders the info overlay', () => {
        expect(findDetailsOverlay().exists()).toBe(true);
      });

      it('does not render the full info list', () => {
        expect(findAgentFlowDetailsPanel().exists()).toBe(false);
      });

      it('passes the session details to the overlay', () => {
        expect(findDetailsOverlay().props()).toMatchObject({
          workflowId: defaultProps.workflowId,
          agentFlowDefinition: defaultProps.agentFlowDefinition,
          agentName: defaultProps.agentName,
          aiCatalogItemPath: defaultProps.aiCatalogItemPath,
          allExecutorUrls: defaultProps.allExecutorUrls,
        });
      });

      describe('when the overlay is toggled', () => {
        beforeEach(() => findDetailsOverlay().vm.$emit('toggle'));

        it('persists the toggled state for the session', () => {
          expect(toggleInfoToggle).toHaveBeenCalledWith(defaultProps.workflowId, 'ai_panel');
        });
      });

      it('renders the overlay outside the two-column layout wrapper', () => {
        expect(findContainer().findComponent(AgentFlowDetailsOverlay).exists()).toBe(false);
      });
    });

    describe('session information toggle', () => {
      describe('when session info is visible', () => {
        beforeEach(() => {
          createComponent({
            provide: { isSidePanelView: true },
            apolloData: { infoToggleStates: { 'ai_panel:123': true } },
          });
        });

        it('opens the overlay', () => {
          expect(findDetailsOverlay().props('visible')).toBe(true);
        });
      });

      describe('when session info is not visible', () => {
        beforeEach(() => {
          createComponent({ provide: { isSidePanelView: true } });
        });

        it('closes the overlay', () => {
          expect(findDetailsOverlay().props('visible')).toBe(false);
        });
      });
    });

    describe('in page view', () => {
      beforeEach(() => {
        createComponent({ provide: { isSidePanelView: false } });
      });

      it('does not render the overlay', () => {
        expect(findDetailsOverlay().exists()).toBe(false);
      });
    });
  });

  describe('session alerts', () => {
    const alert = { message: 'Failed to retry session.', variant: 'danger', key: null };
    const findSessionAlert = () => wrapper.findComponent(AgentSessionAlert);

    it('renders no session alert without one', () => {
      createComponent();

      expect(findSessionAlert().exists()).toBe(false);
    });

    describe.each`
      view            | isSidePanelView
      ${'page'}       | ${false}
      ${'side panel'} | ${true}
    `('in the $view view', ({ isSidePanelView }) => {
      beforeEach(() => {
        createComponent({ apolloData: { sessionAlert: alert }, provide: { isSidePanelView } });
      });

      it('renders the alert of the session', () => {
        expect(findSessionAlert().props()).toEqual({ workflowId: defaultProps.workflowId, alert });
      });
    });

    describe('with alerts in the Apollo cache', () => {
      let apolloProvider;

      beforeEach(async () => {
        apolloProvider = createMockApollo();
        writeSessionAlert(apolloProvider.defaultClient, defaultProps.workflowId, alert);
        writeSessionAlert(apolloProvider.defaultClient, '456', {
          message: 'Another session',
          variant: 'success',
          key: null,
        });

        createComponent({ apolloProvider });
        await waitForPromises();
      });

      it('renders only the alert of its session', () => {
        expect(findSessionAlert().props('alert')).toEqual(alert);
      });

      describe('when the alert is dismissed', () => {
        beforeEach(async () => {
          dismissSessionAlert(apolloProvider.defaultClient, defaultProps.workflowId);
          await waitForPromises();
        });

        it('removes it', () => {
          expect(findSessionAlert().exists()).toBe(false);
        });
      });
    });
  });

  describe('with a session alert in the page view', () => {
    beforeEach(() => {
      createComponent({
        apolloData: { sessionAlert: { message: 'Oops', variant: 'danger', key: null } },
      });
    });

    it('renders it in the layout alerts slot', () => {
      expect(wrapper.findByTestId('slot-alerts').findComponent(AgentSessionAlert).exists()).toBe(
        true,
      );
    });
  });

  describe('read-only sessions', () => {
    const findBanner = () => wrapper.findComponent(GlAlert);

    describe('when the session is an idle CLI session', () => {
      beforeEach(() =>
        createComponent({ props: { status: 'INPUT_REQUIRED', sourceType: 'DUO_CLI_INTERACTIVE' } }),
      );

      it('renders the read-only banner', () => {
        expect(findBanner().props()).toMatchObject({
          title: 'Read-only on the web',
          dismissible: false,
          variant: 'info',
        });
        expect(findBanner().text()).toBe('This session is running in the CLI. Continue it there.');
      });

      it('passes the source type to the header', () => {
        expect(findAgentFlowHeader().props('sourceType')).toBe('DUO_CLI_INTERACTIVE');
      });

      it('passes the source type to the activity logs', () => {
        expect(findAgentActivityLogs().props('sourceType')).toBe('DUO_CLI_INTERACTIVE');
      });

      it('passes the read-only flag to the details panel', () => {
        expect(findAgentFlowDetailsPanel().props('isReadOnlySession')).toBe(true);
      });

      it('passes the read-only flag to the session actions', () => {
        expect(findAgentSessionActions().props('readOnly')).toBe(true);
      });
    });

    describe('when the banner is in the side panel', () => {
      beforeEach(() =>
        createComponent({
          props: { status: 'INPUT_REQUIRED', sourceType: 'DUO_CLI_INTERACTIVE' },
          provide: { isSidePanelView: true },
        }),
      );

      it('adds the container side margin', () => {
        expect(findBanner().classes()).toContain('gl-mx-[--container-padding-x]');
      });
    });

    describe('when the banner is on the full page', () => {
      beforeEach(() =>
        createComponent({
          props: { status: 'INPUT_REQUIRED', sourceType: 'DUO_CLI_INTERACTIVE' },
          provide: { isSidePanelView: false },
        }),
      );

      it('does not add the container side margin', () => {
        expect(findBanner().classes()).not.toContain('gl-mx-[--container-padding-x]');
      });
    });

    describe('when the session is an IDE session waiting for approval', () => {
      beforeEach(() =>
        createComponent({
          props: { status: 'TOOL_CALL_APPROVAL_REQUIRED', sourceType: 'IDE_EXTENSION' },
        }),
      );

      it('tells the user to approve in the IDE', () => {
        expect(findBanner().text()).toBe('Approve this action in the IDE.');
      });
    });

    describe('when the session is in the side panel', () => {
      beforeEach(() =>
        createComponent({
          props: { status: 'RUNNING', sourceType: 'IDE_EXTENSION' },
          provide: { isSidePanelView: true },
        }),
      );

      it('passes the read-only flag to the details overlay', () => {
        expect(findDetailsOverlay().props('isReadOnlySession')).toBe(true);
      });
    });

    describe.each`
      description                 | status              | sourceType
      ${'a running CLI session'}  | ${'RUNNING'}        | ${'DUO_CLI_INTERACTIVE'}
      ${'a failed IDE session'}   | ${'FAILED'}         | ${'IDE_EXTENSION'}
      ${'a web session waiting'}  | ${'INPUT_REQUIRED'} | ${''}
      ${'a headless CLI session'} | ${'INPUT_REQUIRED'} | ${'DUO_CLI_RUN'}
    `('when the session is $description', ({ status, sourceType }) => {
      beforeEach(() => createComponent({ props: { status, sourceType } }));

      it('does not render the banner', () => {
        expect(findBanner().exists()).toBe(false);
      });
    });
  });

  describe('error alert', () => {
    describe('when status is not FAILED', () => {
      beforeEach(() => {
        createComponent({ props: { status: 'RUNNING' } });
      });

      it('does not render', () => {
        expect(findErrorAlert().exists()).toBe(false);
      });
    });

    describe('when status is FAILED', () => {
      beforeEach(() => {
        createComponent({ props: { status: 'FAILED' } });
      });

      it('renders', () => {
        expect(findErrorAlert().exists()).toBe(true);
      });

      it('hides after being dismissed', async () => {
        findErrorAlert().vm.$emit('dismiss');
        await nextTick();

        expect(findErrorAlert().exists()).toBe(false);
      });
    });

    describe.each`
      description                                 | duoMessages        | selectedKinds | searchTerm | hasMessages
      ${'the session recorded messages'}          | ${mockDuoMessages} | ${[]}         | ${''}      | ${true}
      ${'the session recorded no messages'}       | ${[]}              | ${[]}         | ${''}      | ${false}
      ${'a kinds filter hides every message'}     | ${[]}              | ${['STEP']}   | ${''}      | ${true}
      ${'a kinds filter leaves messages visible'} | ${mockDuoMessages} | ${['TOOL']}   | ${''}      | ${true}
      ${'a search term matches no message'}       | ${[]}              | ${[]}         | ${'spec'}  | ${true}
    `(
      'when status is FAILED and $description',
      ({ duoMessages, selectedKinds, searchTerm, hasMessages }) => {
        beforeEach(() => {
          createComponent({ props: { status: 'FAILED', duoMessages, selectedKinds, searchTerm } });
        });

        it(`passes hasMessages=${hasMessages} to the error alert`, () => {
          expect(findErrorAlert().props('hasMessages')).toBe(hasMessages);
        });
      },
    );

    describe('when status is FAILED with a failure cause and a summary', () => {
      beforeEach(() => {
        createComponent({
          props: {
            status: 'FAILED',
            failureCause: 'The model was unavailable',
            summary: 'The session ran out of time',
          },
        });
      });

      it('passes them to the alert', () => {
        expect(findErrorAlert().props()).toMatchObject({
          failureCause: 'The model was unavailable',
          errorSummary: 'The session ran out of time',
        });
      });
    });
    describe('when status is FAILED and billing is forbidden', () => {
      beforeEach(() => {
        createComponent({
          props: { status: 'FAILED' },
          provide: { creditsAvailable: false, billingForbidden: true },
        });
      });

      it('does not render the error alert', () => {
        expect(findErrorAlert().exists()).toBe(false);
      });

      it('renders the billing forbidden banner instead', () => {
        expect(findUsageBillingForbiddenBanner().exists()).toBe(true);
      });
    });
  });

  describe('session action error alert', () => {
    const findActionErrorAlert = () => wrapper.findComponentByTestId('session-action-error-alert');

    describe('when there is no action error', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render the alert', () => {
        expect(findActionErrorAlert().exists()).toBe(false);
      });
    });

    describe.each`
      isSidePanelView | hasMargin
      ${false}        | ${false}
      ${true}         | ${true}
    `(
      'when there is an action error and isSidePanelView is $isSidePanelView',
      ({ isSidePanelView, hasMargin }) => {
        beforeEach(() => {
          createComponent({
            props: { actionErrorMessage: 'Failed to retry session. Please try again.' },
            provide: { isSidePanelView },
          });
        });

        it('renders the message in a danger alert', () => {
          expect(findActionErrorAlert().text()).toBe('Failed to retry session. Please try again.');
          expect(findActionErrorAlert().props('variant')).toBe('danger');
        });

        describe('when dismissed', () => {
          beforeEach(() => {
            findActionErrorAlert().vm.$emit('dismiss');
          });

          it('emits dismiss-action-error', () => {
            expect(wrapper.emitted('dismiss-action-error')).toHaveLength(1);
          });
        });

        it(`${hasMargin ? 'aligns' : 'does not align'} the alert with the side panel content`, () => {
          expect(findActionErrorAlert().classes('gl-mx-[--container-padding-x]')).toBe(hasMargin);
        });
      },
    );
  });

  describe('no credits banner', () => {
    describe('when credits are available', () => {
      beforeEach(() => {
        createComponent({ provide: { creditsAvailable: true } });
      });

      it('does not render', () => {
        expect(findNoCreditsBanner().exists()).toBe(false);
      });
    });

    describe('when credits are not available', () => {
      beforeEach(() => {
        createComponent({ provide: { creditsAvailable: false } });
      });

      it('renders', () => {
        expect(findNoCreditsBanner().exists()).toBe(true);
      });
    });

    describe('when credits are not available and billing is forbidden', () => {
      beforeEach(() => {
        createComponent({ provide: { creditsAvailable: false, billingForbidden: true } });
      });

      it('does not render', () => {
        expect(findNoCreditsBanner().exists()).toBe(false);
      });
    });
  });

  describe('usage billing forbidden banner', () => {
    describe('when credits are available', () => {
      beforeEach(() => {
        createComponent({ provide: { creditsAvailable: true, billingForbidden: true } });
      });

      it('does not render', () => {
        expect(findUsageBillingForbiddenBanner().exists()).toBe(false);
      });
    });

    describe('when billing is not forbidden', () => {
      beforeEach(() => {
        createComponent({ provide: { creditsAvailable: false, billingForbidden: false } });
      });

      it('does not render', () => {
        expect(findUsageBillingForbiddenBanner().exists()).toBe(false);
      });
    });

    describe('when credits are unavailable and billing is forbidden', () => {
      beforeEach(() => {
        createComponent({ provide: { creditsAvailable: false, billingForbidden: true } });
      });

      it('renders', () => {
        expect(findUsageBillingForbiddenBanner().exists()).toBe(true);
      });
    });
  });

  describe('message kind filter', () => {
    beforeEach(() => {
      createComponent({ props: { selectedKinds: ['TOOL'] } });
    });

    it('passes selectedKinds to AgentActivityLogs', () => {
      expect(findAgentActivityLogs().props('selectedKinds')).toEqual(['TOOL']);
    });

    describe('when AgentActivityLogs emits kinds-change', () => {
      beforeEach(() => {
        findAgentActivityLogs().vm.$emit('kinds-change', ['PROMPT']);
      });

      it('re-emits kinds-change', () => {
        expect(wrapper.emitted('kinds-change')).toEqual([[['PROMPT']]]);
      });
    });
  });

  describe('find in log', () => {
    beforeEach(() => {
      createComponent({ props: { searchTerm: 'spec' } });
    });

    it('passes searchTerm to AgentActivityLogs', () => {
      expect(findAgentActivityLogs().props('searchTerm')).toBe('spec');
    });

    describe('when AgentActivityLogs emits search-change', () => {
      beforeEach(() => {
        findAgentActivityLogs().vm.$emit('search-change', 'specs');
      });

      it('re-emits search-change', () => {
        expect(wrapper.emitted('search-change')).toEqual([['specs']]);
      });
    });
  });
});
