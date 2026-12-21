import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlAttributeList, GlButton, GlCard } from '@gitlab/ui';
import { MountingPortal } from 'portal-vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import SessionDetailsDrawer from 'ee/agent_artifacts/components/session_details_drawer.vue';
import SessionDetailsBody from 'ee/agent_artifacts/components/session_details_body.vue';
import SessionDetailsCards from 'ee/agent_artifacts/components/session_details_cards.vue';
import SessionActionsTimeline from 'ee/agent_artifacts/components/session_actions_timeline.vue';
import SessionAuditEventsList from 'ee/agent_artifacts/components/session_audit_events_list.vue';
import SessionLinkedItems from 'ee/agent_artifacts/components/session_linked_items.vue';
import AuditEventDetailsPanel from 'ee/agent_artifacts/components/audit_event_details_panel.vue';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import DynamicPanel from '~/vue_shared/components/dynamic_panel.vue';
import { formatAgentDefinition } from 'ee/ai/duo_agents_platform/utils';
import getProjectAiGovernanceSessionAuditEventsQuery from 'ee/agent_artifacts/graphql/queries/get_project_ai_governance_session_audit_events.query.graphql';
import getGroupAiGovernanceSessionAuditEventsQuery from 'ee/agent_artifacts/graphql/queries/get_group_ai_governance_session_audit_events.query.graphql';
import getProjectAiGovernanceSessionLinksQuery from 'ee/agent_artifacts/graphql/queries/get_project_ai_governance_session_links.query.graphql';
import getGroupAiGovernanceSessionLinksQuery from 'ee/agent_artifacts/graphql/queries/get_group_ai_governance_session_links.query.graphql';
import {
  buildLinkConnection,
  buildSessionLinksResponse,
  mockGroupedSessionLinks,
} from '../mock_data';

Vue.use(VueApollo);

jest.mock('~/sentry/sentry_browser_wrapper');
jest.mock('ee/ai/duo_agents_platform/utils', () => ({
  formatAgentDefinition: jest.fn((name) => name),
}));

describe('SessionDetailsDrawer', () => {
  let wrapper;

  const mockActiveItem = {
    id: 'gid://gitlab/Ai::DuoWorkflows::Workflow/1908',
    sessionId: '1908',
    flowType: 'false_positive_detection/v1',
    sessionStartedAt: '2024-01-01T12:00:00Z',
    webPath: '/gitlab-org/security-scanner/-/automate/agent-sessions/1908',
    downloadPath: '/gitlab-org/security-scanner/-/security/agent_artifacts/1908/download',
    project: {
      name: 'security-scanner',
      webPath: '/gitlab-org/security-scanner',
    },
  };

  const PROJECT_FULL_PATH = 'gitlab-org/security-scanner';

  const buildEvent = (id) => ({
    id,
    eventName: 'tool_execution',
    createdAt: '2026-05-04T10:30:00Z',
    details: {},
    ipAddress: '127.0.0.1',
    author: null,
    humanAuthor: null,
    __typename: 'AiAuditEvent',
  });

  const pageOneEvents = [buildEvent('event-1'), buildEvent('event-2')];
  const pageTwoEvents = [buildEvent('event-3'), buildEvent('event-4')];

  const buildResponse = ({
    id = mockActiveItem.id,
    nodes,
    hasNextPage,
    hasPreviousPage,
    violationsCount = null,
  }) => ({
    data: {
      project: {
        id: 'gid://gitlab/Project/1',
        aiGovernanceSessions: {
          nodes: [
            {
              id,
              violationsCount,
              auditEvents: {
                nodes,
                pageInfo: {
                  hasNextPage,
                  hasPreviousPage,
                  startCursor: nodes[0]?.id ?? null,
                  endCursor: nodes[nodes.length - 1]?.id ?? null,
                  __typename: 'PageInfo',
                },
                __typename: 'AiAuditEventConnection',
              },
              __typename: 'AiGovernanceSession',
            },
          ],
          __typename: 'AiGovernanceSessionConnection',
        },
        __typename: 'Project',
      },
    },
  });

  const pageOneResponse = buildResponse({
    nodes: pageOneEvents,
    hasNextPage: true,
    hasPreviousPage: false,
  });

  const pageTwoResponse = buildResponse({
    nodes: pageTwoEvents,
    hasNextPage: false,
    hasPreviousPage: true,
  });

  const notFoundResponse = {
    data: {
      project: {
        id: 'gid://gitlab/Project/1',
        aiGovernanceSessions: {
          nodes: [],
          __typename: 'AiGovernanceSessionConnection',
        },
        __typename: 'Project',
      },
    },
  };

  const createApolloProvider = (handler) =>
    createMockApollo([
      [getProjectAiGovernanceSessionAuditEventsQuery, handler],
      // Never resolves, so the links do not overwrite the cached session these tests page through.
      [getProjectAiGovernanceSessionLinksQuery, jest.fn().mockReturnValue(new Promise(() => {}))],
    ]);

  const createComponent = ({
    props = {},
    handler = jest.fn().mockResolvedValue(pageOneResponse),
    mount = shallowMountExtended,
    provide = {},
    slots = {},
    stubs = {},
    apolloProvider = createApolloProvider(handler),
  } = {}) => {
    wrapper = mount(SessionDetailsDrawer, {
      apolloProvider,
      provide: {
        projectFullPath: PROJECT_FULL_PATH,
        groupFullPath: null,
        ...provide,
      },
      propsData: {
        activeItem: mockActiveItem,
        ...props,
      },
      slots,
      stubs: {
        MountingPortal: { template: '<div><slot /></div>' },
        DynamicPanel: {
          template: '<div><slot name="header" /><slot /></div>',
          props: ['maximizeUrl'],
          emits: ['close'],
        },
        SessionDetailsBody,
        SessionAuditEventsList,
        CrudComponent,
        GlAttributeList,
        GlButton,
        ...stubs,
      },
    });

    return handler;
  };

  const findDrawer = () => wrapper.findByTestId('session-details-drawer');
  const findDynamicPanel = () => wrapper.findComponent(DynamicPanel);
  const findDrawerContentTitle = () => wrapper.findByTestId('session-content-title');
  const findCrudComponent = () => wrapper.findComponent(CrudComponent);
  const findViewFullSessionButton = () => wrapper.findByTestId('view-full-session-details-button');
  const findSessionLink = () => wrapper.findByTestId('session-link');
  const findFormattedDate = () => wrapper.findByTestId('formatted-date');
  const findProjectLink = () => wrapper.findByTestId('project-link');
  const findSessionDetailsBody = () => wrapper.findComponent(SessionDetailsBody);
  const findAuditEventPanel = () => wrapper.findComponent(AuditEventDetailsPanel);
  const findBackButton = () => wrapper.findComponentByTestId('audit-event-back-button');
  const findSessionBackButton = () => wrapper.findComponentByTestId('session-back-button');
  const findPrevButton = () => wrapper.findComponentByTestId('audit-event-prev-button');
  const findNextButton = () => wrapper.findComponentByTestId('audit-event-next-button');
  const findSessionDetailsCards = () => wrapper.findComponent(SessionDetailsCards);

  describe('in the dashboard side panel', () => {
    beforeEach(() => {
      createComponent({
        props: { maximizeUrl: '?tab=agent-artifacts&session=5', panelLayout: true },
        slots: { actions: '<button data-testid="extra-action">Revoke</button>' },
      });
    });

    it('gives the panel its full page link', () => {
      expect(findDynamicPanel().props('maximizeUrl')).toBe('?tab=agent-artifacts&session=5');
    });

    it('uses the panel layout and passes its actions through', () => {
      expect(findSessionDetailsBody().props('panelLayout')).toBe(true);
      expect(wrapper.findByTestId('extra-action').exists()).toBe(true);
    });
  });

  describe('compliance violations of the events', () => {
    describe.each`
      flag     | includeComplianceViolations
      ${true}  | ${true}
      ${false} | ${false}
    `('when aiComplianceViolationDetection is $flag', ({ flag, includeComplianceViolations }) => {
      let handler;

      beforeEach(async () => {
        handler = createComponent({
          provide: { glFeatures: { aiComplianceViolationDetection: flag } },
          ...(flag
            ? {
                handler: jest.fn().mockResolvedValue(
                  buildResponse({
                    nodes: pageOneEvents.map((event) => ({ ...event, complianceViolations: [] })),
                    hasNextPage: false,
                    hasPreviousPage: false,
                  }),
                ),
              }
            : {}),
        });
        await waitForPromises();
      });

      it(`sets includeComplianceViolations to ${includeComplianceViolations}`, () => {
        expect(handler).toHaveBeenCalledWith(
          expect.objectContaining({ includeComplianceViolations }),
        );
        expect(findSessionDetailsBody().props('hasError')).toBe(false);
      });
    });

    it('passes the violations the query returns on to the listed events', async () => {
      const violation = {
        id: 'gid://gitlab/ComplianceManagement::Projects::ComplianceViolation/1',
        status: 'DETECTED',
        project: {
          id: 'gid://gitlab/Project/1',
          fullPath: PROJECT_FULL_PATH,
          __typename: 'Project',
        },
        complianceControl: {
          id: 'gid://gitlab/ComplianceManagement::ComplianceFramework::ComplianceRequirementsControl/1',
          name: 'delete_tools_require_approval',
          __typename: 'ComplianceRequirementsControl',
        },
        __typename: 'ProjectComplianceViolation',
      };
      const withViolations = (event, complianceViolations) => ({ ...event, complianceViolations });

      createComponent({
        provide: { glFeatures: { aiComplianceViolationDetection: true } },
        handler: jest.fn().mockResolvedValue(
          buildResponse({
            nodes: [
              withViolations(buildEvent('event-1'), [violation]),
              withViolations(buildEvent('event-2'), []),
            ],
            hasNextPage: false,
            hasPreviousPage: false,
          }),
        ),
      });
      await waitForPromises();

      expect(findSessionDetailsBody().props('hasError')).toBe(false);
      expect(
        findSessionDetailsBody()
          .props('events')
          .map((event) => event.complianceViolations),
      ).toEqual([[violation], []]);
    });
  });

  it('has no full page link or panel layout on the Audit events tab', () => {
    createComponent();

    expect(findDynamicPanel().props('maximizeUrl')).toBe(null);
    expect(findSessionDetailsBody().props('panelLayout')).toBe(false);
  });

  describe('when embedded in another drawer', () => {
    describe('rendering', () => {
      beforeEach(async () => {
        createComponent({ props: { embedded: true, backLabel: 'Back' } });
        await waitForPromises();
      });

      it('renders only the session cards, without its own portal, panel or header', () => {
        expect(findSessionDetailsCards().exists()).toBe(true);
        expect(wrapper.findComponent(MountingPortal).exists()).toBe(false);
        expect(findDynamicPanel().exists()).toBe(false);
        expect(findSessionDetailsBody().exists()).toBe(false);
        expect(findSessionBackButton().exists()).toBe(false);
        expect(findPrevButton().exists()).toBe(false);
        expect(findNextButton().exists()).toBe(false);
      });

      it('passes the loaded session to the cards', () => {
        expect(findSessionDetailsCards().props()).toEqual({
          activeItem: mockActiveItem,
          sessionId: mockActiveItem.id,
          events: pageOneEvents,
          pageInfo: expect.objectContaining({ hasNextPage: true, endCursor: 'event-2' }),
          isLoading: false,
          hasError: false,
          links: null,
          flowName: mockActiveItem.flowType,
        });
      });

      it('leaves Escape to the parent drawer', () => {
        document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));

        expect(wrapper.emitted('close')).toBeUndefined();
      });
    });

    it('does not listen for Escape on the document', () => {
      const addEventListenerSpy = jest.spyOn(document, 'addEventListener');

      createComponent({ props: { embedded: true } });

      expect(addEventListenerSpy).not.toHaveBeenCalledWith('keydown', expect.any(Function));
    });

    it('shows the error from a not found session in the cards', async () => {
      createComponent({
        props: { embedded: true },
        handler: jest.fn().mockResolvedValue(notFoundResponse),
      });
      await waitForPromises();

      expect(findSessionDetailsCards().props('hasError')).toBe(true);
    });

    it('pages through the events from the cards without selecting one', async () => {
      const handler = jest
        .fn()
        .mockResolvedValueOnce(pageOneResponse)
        .mockResolvedValueOnce(pageTwoResponse)
        .mockResolvedValue(pageOneResponse);
      createComponent({ props: { embedded: true }, handler });
      await waitForPromises();

      findSessionDetailsCards().vm.$emit('next', pageOneEvents[1].id);
      await waitForPromises();

      expect(handler).toHaveBeenLastCalledWith(
        expect.objectContaining({ after: pageOneEvents[1].id, before: null, first: 20 }),
      );
      expect(findSessionDetailsCards().props('events')).toEqual(pageTwoEvents);

      findSessionDetailsCards().vm.$emit('prev', pageTwoEvents[0].id);
      await waitForPromises();

      expect(handler).toHaveBeenLastCalledWith(
        expect.objectContaining({ before: pageTwoEvents[0].id, after: null, last: 20 }),
      );
      expect(findSessionDetailsCards().props('events')).toEqual(pageOneEvents);
      expect(wrapper.emitted('select')).toBeUndefined();
    });

    it('expands an event in place with its details and download, without selecting it', async () => {
      createComponent({
        props: { embedded: true },
        stubs: { SessionDetailsCards, SessionActionsTimeline, AuditEventDetailsPanel, GlCard },
      });
      await waitForPromises();

      await wrapper.findAllByTestId('audit-event-row').at(1).trigger('click');

      expect(findAuditEventPanel().props()).toEqual({
        event: pageOneEvents[1],
        flowName: mockActiveItem.flowType,
        sessionId: '1908',
        fallbackTargetDetails: '',
        source: null,
        inline: true,
        projectFullPath: '',
      });
      expect(wrapper.findByTestId('download-audit-artifact-button').attributes('href')).toBe(
        mockActiveItem.downloadPath,
      );
      expect(wrapper.emitted('select')).toBeUndefined();
    });
  });

  describe('freshness of the events and the violations count', () => {
    const violationEvent = {
      ...buildEvent('event-0'),
      eventName: 'ai_compliance_violation_detected',
    };
    const withViolation = buildResponse({
      nodes: [violationEvent, ...pageOneEvents],
      hasNextPage: true,
      hasPreviousPage: false,
      violationsCount: 1,
    });

    describe('when the session is reopened', () => {
      let handler;

      beforeEach(async () => {
        handler = jest.fn().mockResolvedValueOnce(pageOneResponse).mockResolvedValue(withViolation);
        const apolloProvider = createApolloProvider(handler);
        createComponent({ apolloProvider });
        await waitForPromises();

        createComponent({ apolloProvider });
        await waitForPromises();
      });

      it('fetches the events again, instead of keeping the cached ones', () => {
        expect(handler).toHaveBeenCalledTimes(2);
        expect(findSessionDetailsBody().props('events')).toEqual([
          violationEvent,
          ...pageOneEvents,
        ]);
        expect(findSessionDetailsBody().props('activeItem').violationsCount).toBe(1);
      });
    });

    it('counts the violations from the same response as the events', async () => {
      createComponent({
        props: { activeItem: { ...mockActiveItem, violationsCount: 0 } },
        handler: jest.fn().mockResolvedValue(withViolation),
      });
      await waitForPromises();

      expect(findSessionDetailsBody().props('activeItem')).toEqual({
        ...mockActiveItem,
        violationsCount: 1,
      });
    });

    describe('when the response has none', () => {
      it('keeps the count of the opened session', async () => {
        createComponent({ props: { activeItem: { ...mockActiveItem, violationsCount: 2 } } });
        await waitForPromises();

        expect(findSessionDetailsBody().props('activeItem').violationsCount).toBe(2);
      });
    });

    describe('when embedded', () => {
      it('passes the fetched count to the session cards', async () => {
        createComponent({
          props: { embedded: true, activeItem: { ...mockActiveItem, violationsCount: 0 } },
          handler: jest.fn().mockResolvedValue(withViolation),
        });
        await waitForPromises();

        expect(findSessionDetailsCards().props('activeItem').violationsCount).toBe(1);
      });
    });

    it('reads a newer cached count without fetching again', async () => {
      const handler = jest.fn().mockResolvedValue(pageOneResponse);
      const apolloProvider = createApolloProvider(handler);
      createComponent({ apolloProvider });
      await waitForPromises();

      const { cache } = apolloProvider.defaultClient;
      cache.modify({
        id: cache.identify({ __typename: 'AiGovernanceSession', id: mockActiveItem.id }),
        fields: { violationsCount: () => 5 },
      });
      // Apollo tells watching queries about a cache write on a timer.
      jest.runOnlyPendingTimers();
      await waitForPromises();

      expect(handler).toHaveBeenCalledTimes(1);
      expect(findSessionDetailsBody().props('activeItem').violationsCount).toBe(5);
    });
  });

  describe('with a back label', () => {
    beforeEach(() => {
      createComponent({ props: { backLabel: 'Audit events' } });
    });

    it('shows a back button to the panel it replaced while viewing the session', () => {
      expect(findSessionBackButton().text()).toBe('Audit events');
      expect(findPrevButton().exists()).toBe(false);
      expect(findNextButton().exists()).toBe(false);
    });

    describe('when the back button is clicked', () => {
      it('emits back', async () => {
        await findSessionBackButton().vm.$emit('click');

        expect(wrapper.emitted('back')).toHaveLength(1);
      });
    });

    describe('when a parent asks', () => {
      it('moves focus into the panel', () => {
        const focus = jest.spyOn(findDynamicPanel().element, 'focus');

        wrapper.vm.focus();

        expect(focus).toHaveBeenCalled();
      });
    });

    it('swaps it for the event controls while an audit event is open', async () => {
      await wrapper.setProps({ selectedEvent: { id: 'gid://gitlab/AuditEvent/1' } });

      expect(findSessionBackButton().exists()).toBe(false);
      expect(findBackButton().exists()).toBe(true);
    });
  });

  describe('basic rendering (shallow, no query)', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the drawer', () => {
      expect(findDrawer().exists()).toBe(true);
    });

    it('displays formatted agent name in content', () => {
      expect(findDrawerContentTitle().text()).toBe(formatAgentDefinition(mockActiveItem.flowType));
    });

    it('does not render the event navigation controls while viewing the session', () => {
      expect(findBackButton().exists()).toBe(false);
      expect(findPrevButton().exists()).toBe(false);
      expect(findNextButton().exists()).toBe(false);
    });

    it('does not render a back button to another panel by default', () => {
      expect(findSessionBackButton().exists()).toBe(false);
    });

    describe('when DynamicPanel emits close', () => {
      it('emits close event', async () => {
        await findDynamicPanel().vm.$emit('close');

        expect(wrapper.emitted('close')).toHaveLength(1);
      });
    });

    describe('keyboard navigation', () => {
      describe('when Escape key is pressed', () => {
        it('emits close event', () => {
          const event = new KeyboardEvent('keydown', { key: 'Escape' });
          document.dispatchEvent(event);

          expect(wrapper.emitted('close')).toHaveLength(1);
        });
      });

      it('does not emit close event on Escape while a modal is open', () => {
        document.body.classList.add('modal-open');
        document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
        document.body.classList.remove('modal-open');

        expect(wrapper.emitted('close')).toBeUndefined();
      });

      describe('when other keys are pressed', () => {
        it('does not emit close event', () => {
          const event = new KeyboardEvent('keydown', { key: 'Enter' });
          document.dispatchEvent(event);

          expect(wrapper.emitted('close')).toBeUndefined();
        });
      });
    });

    describe('event listener cleanup', () => {
      it('removes keydown event listener on destroy', () => {
        const removeEventListenerSpy = jest.spyOn(document, 'removeEventListener');

        wrapper.destroy();

        expect(removeEventListenerSpy).toHaveBeenCalledWith('keydown', wrapper.vm.closeOnEscape);
      });
    });

    describe('session details body', () => {
      it('renders the SessionDetailsBody and passes through the session id', () => {
        expect(findSessionDetailsBody().exists()).toBe(true);
        expect(findSessionDetailsBody().props('sessionId')).toBe(mockActiveItem.id);
      });

      describe('when the active item has no id', () => {
        it('passes a null session id through', () => {
          createComponent({ props: { activeItem: { ...mockActiveItem, id: null } } });

          expect(findSessionDetailsBody().props('sessionId')).toBe(null);
        });
      });

      it('forwards the body select event as its own select', () => {
        findSessionDetailsBody().vm.$emit('select', { id: 'event-1' });

        expect(wrapper.emitted('select')).toEqual([[{ id: 'event-1' }]]);
      });
    });

    describe('when an audit event is selected', () => {
      const mockEvent = { id: 'event-1', eventName: 'ai_agent_session_ended', details: {} };

      beforeEach(() => {
        createComponent({
          props: { selectedEvent: mockEvent },
        });
      });

      it('renders the audit event details panel instead of the session body', () => {
        expect(findAuditEventPanel().exists()).toBe(true);
        expect(findSessionDetailsBody().exists()).toBe(false);
      });

      it('passes the session target facts to the details panel', () => {
        expect(findAuditEventPanel().props()).toMatchObject({
          flowName: mockActiveItem.flowType,
          sessionId: '1908',
          source: null,
        });
      });

      it('names an external session without a flow type by its source label', () => {
        createComponent({
          props: {
            activeItem: {
              ...mockActiveItem,
              flowType: null,
              sessionId: 'abc-123',
              source: 'CLAUDE_CODE_GLAB',
            },
            selectedEvent: mockEvent,
          },
        });

        expect(findAuditEventPanel().props()).toMatchObject({
          flowName: 'Claude (glab)',
          sessionId: 'abc-123',
          source: 'CLAUDE_CODE_GLAB',
        });
      });

      it.each([
        ['cursor', 'Cursor (glab)'],
        ['codex', 'Codex (glab)'],
        ['claude-code', 'Claude (glab)'],
        [null, 'Claude (glab)'],
      ])('names a glab session with the %s agent type after its agent', (agentType, label) => {
        createComponent({
          props: {
            activeItem: {
              ...mockActiveItem,
              flowType: null,
              source: 'CLAUDE_CODE_GLAB',
              agentType,
            },
            selectedEvent: mockEvent,
          },
        });

        expect(findAuditEventPanel().props('flowName')).toBe(label);
      });

      describe('when DynamicPanel emits close', () => {
        it('emits close', async () => {
          await findDynamicPanel().vm.$emit('close');

          expect(wrapper.emitted('close')).toHaveLength(1);
        });
      });

      it('renders the back and prev/next controls in the chrome', () => {
        expect(findBackButton().exists()).toBe(true);
        expect(findPrevButton().exists()).toBe(true);
        expect(findNextButton().exists()).toBe(true);
      });

      describe('when the back button is clicked', () => {
        it('emits back', () => {
          findBackButton().vm.$emit('click');

          expect(wrapper.emitted('back')).toHaveLength(1);
        });
      });

      it('renders the download button with the active item download path', () => {
        expect(wrapper.findByTestId('download-audit-artifact-button').exists()).toBe(true);
        expect(wrapper.findByTestId('download-audit-artifact-button').attributes('href')).toBe(
          mockActiveItem.downloadPath,
        );
      });

      describe('when the active item has no download path', () => {
        it('does not render the download button', () => {
          createComponent({
            props: {
              activeItem: { ...mockActiveItem, downloadPath: null },
              selectedEvent: mockEvent,
            },
          });

          expect(wrapper.findByTestId('download-audit-artifact-button').exists()).toBe(false);
        });
      });
    });

    describe('session details section', () => {
      it('renders CrudComponent', () => {
        expect(findCrudComponent().exists()).toBe(true);
      });

      it('renders view full session details button in actions slot', () => {
        expect(findViewFullSessionButton().exists()).toBe(true);
        expect(findViewFullSessionButton().text()).toBe('View full session details');
        expect(findViewFullSessionButton().attributes('href')).toBe(mockActiveItem.webPath);
      });

      it('renders session row with session link', () => {
        expect(findSessionLink().attributes('href')).toBe(mockActiveItem.webPath);
        expect(findSessionLink().text()).toBe('#1908');
      });

      it('renders date row with formatted date', () => {
        expect(findFormattedDate().text()).toBe('2024-01-01 12:00:00 UTC');
      });

      it('renders project row with project link', () => {
        expect(findProjectLink().attributes('href')).toBe(mockActiveItem.project.webPath);
      });

      describe('when project is not present', () => {
        it('renders project row with a hyphen placeholder', () => {
          createComponent({
            props: {
              activeItem: {
                ...mockActiveItem,
                project: null,
              },
            },
          });

          expect(findProjectLink().exists()).toBe(false);
          expect(wrapper.findByTestId('project-empty').text()).toBe('—');
        });
      });
    });
  });

  describe('audit events query and navigation', () => {
    describe('crossing a page boundary going forward', () => {
      let handler;

      beforeEach(async () => {
        handler = jest
          .fn()
          .mockResolvedValueOnce(pageOneResponse)
          .mockResolvedValueOnce(pageTwoResponse);

        createComponent({ props: { selectedEvent: pageOneEvents[1] }, handler });
        await waitForPromises();
      });

      it('fetches the next page using the current endCursor', async () => {
        wrapper.vm.goToNext();
        await waitForPromises();

        expect(handler).toHaveBeenCalledTimes(2);
        expect(handler).toHaveBeenLastCalledWith(
          expect.objectContaining({ after: pageOneEvents[1].id, before: null }),
        );
      });

      it('auto-selects the first event of the newly loaded page', async () => {
        wrapper.vm.goToNext();
        await waitForPromises();

        expect(wrapper.emitted('select')).toEqual([[pageTwoEvents[0]]]);
      });

      it('disables both buttons while the fetch is in flight', async () => {
        wrapper.vm.goToNext();
        await nextTick();

        expect(wrapper.vm.hasPrevEvent).toBe(false);
        expect(wrapper.vm.hasNextEvent).toBe(false);

        await waitForPromises();
      });
    });

    describe('crossing a page boundary going backward', () => {
      let handler;

      beforeEach(async () => {
        handler = jest
          .fn()
          .mockResolvedValueOnce(pageTwoResponse)
          .mockResolvedValueOnce(pageOneResponse);

        createComponent({ props: { selectedEvent: pageTwoEvents[0] }, handler });
        await waitForPromises();
      });

      it('fetches the previous page using the current startCursor', async () => {
        wrapper.vm.goToPrevious();
        await waitForPromises();

        expect(handler).toHaveBeenCalledTimes(2);
        expect(handler).toHaveBeenLastCalledWith(
          expect.objectContaining({ before: pageTwoEvents[0].id, after: null }),
        );
      });

      it('auto-selects the last event of the newly loaded page', async () => {
        wrapper.vm.goToPrevious();
        await waitForPromises();

        expect(wrapper.emitted('select')).toEqual([[pageOneEvents[1]]]);
      });
    });

    describe('when there are no more pages', () => {
      describe('when goToNext is called at the last event with no next page', () => {
        it('does not fetch or emit select', async () => {
          const handler = jest.fn().mockResolvedValue(pageTwoResponse);
          createComponent({ props: { selectedEvent: pageTwoEvents[1] }, handler });
          await waitForPromises();

          wrapper.vm.goToNext();
          await waitForPromises();

          expect(handler).toHaveBeenCalledTimes(1);
          expect(wrapper.emitted('select')).toBeUndefined();
        });
      });

      describe('when goToPrevious is called at the first event with no previous page', () => {
        it('does not fetch or emit select', async () => {
          const handler = jest.fn().mockResolvedValue(pageOneResponse);
          createComponent({ props: { selectedEvent: pageOneEvents[0] }, handler });
          await waitForPromises();

          wrapper.vm.goToPrevious();
          await waitForPromises();

          expect(handler).toHaveBeenCalledTimes(1);
          expect(wrapper.emitted('select')).toBeUndefined();
        });
      });
    });

    describe('when neither groupFullPath nor projectFullPath is provided', () => {
      it('skips the query', async () => {
        const handler = jest.fn().mockResolvedValue(pageOneResponse);
        createComponent({ handler, provide: { projectFullPath: null } });
        await waitForPromises();

        expect(handler).not.toHaveBeenCalled();
      });
    });

    describe('when the workflow is not found', () => {
      it('shows the error alert instead of the empty state', async () => {
        const handler = jest.fn().mockResolvedValue(notFoundResponse);
        createComponent({ handler });
        await waitForPromises();

        expect(wrapper.text()).toContain('Failed to load audit events.');
        expect(wrapper.findByTestId('empty-state').exists()).toBe(false);
      });
    });

    describe('when the active session changes', () => {
      const OTHER_SESSION_ID = 'gid://gitlab/Ai::DuoWorkflows::Workflow/2909';

      const pageToSecondPage = async (handler) => {
        createComponent({ handler });
        await waitForPromises();

        wrapper.vm.handleNext(pageOneEvents[1].id);
        await waitForPromises();

        expect(handler).toHaveBeenLastCalledWith(
          expect.objectContaining({ after: pageOneEvents[1].id }),
        );
      };

      it('queries the new session from the first page instead of reusing the old cursor', async () => {
        const handler = jest.fn().mockResolvedValue(pageOneResponse);
        await pageToSecondPage(handler);

        await wrapper.setProps({
          activeItem: { ...mockActiveItem, id: OTHER_SESSION_ID },
        });
        await waitForPromises();

        expect(handler).toHaveBeenLastCalledWith(
          expect.objectContaining({
            id: OTHER_SESSION_ID,
            after: null,
            before: null,
          }),
        );
      });

      describe('when a boundary fetch is abandoned mid-flight', () => {
        it('does not auto-select an event', async () => {
          const handler = jest.fn().mockResolvedValue(pageOneResponse);
          createComponent({ props: { selectedEvent: pageOneEvents[1] }, handler });
          await waitForPromises();

          // Start a boundary fetch, then switch sessions before it settles. The
          // pending auto-select must not carry over and pick an event in the new
          // session on the user's behalf.
          wrapper.vm.goToNext();
          expect(wrapper.vm.isFetchingBoundary).toBe(true);

          await wrapper.setProps({
            activeItem: { ...mockActiveItem, id: OTHER_SESSION_ID },
          });
          await waitForPromises();

          expect(wrapper.emitted('select')).toBeUndefined();
        });
      });

      it('clears the error from a not-found session while the new session loads', async () => {
        const handler = jest
          .fn()
          .mockResolvedValueOnce(notFoundResponse)
          .mockResolvedValue(pageOneResponse);
        createComponent({ handler });
        await waitForPromises();

        expect(wrapper.text()).toContain('Failed to load audit events.');

        await wrapper.setProps({
          activeItem: { ...mockActiveItem, id: OTHER_SESSION_ID },
        });

        // The error alert outranks the loading state in the list template, so
        // a stale flag would show the old session's error during the fetch.
        expect(wrapper.text()).not.toContain('Failed to load audit events.');

        await waitForPromises();

        expect(wrapper.text()).not.toContain('Failed to load audit events.');
        expect(wrapper.findByTestId('audit-events-timeline').exists()).toBe(true);
      });

      it("shows the new session's own count, not the previous session's, while the new one loads", async () => {
        const handler = jest
          .fn()
          .mockResolvedValueOnce(
            buildResponse({
              nodes: pageOneEvents,
              hasNextPage: false,
              hasPreviousPage: false,
              violationsCount: 3,
            }),
          )
          .mockReturnValue(new Promise(() => {}));
        createComponent({ handler });
        await waitForPromises();

        expect(findSessionDetailsBody().props('activeItem').violationsCount).toBe(3);

        await wrapper.setProps({
          activeItem: { ...mockActiveItem, id: OTHER_SESSION_ID, violationsCount: 2 },
        });

        expect(findSessionDetailsBody().props('activeItem').violationsCount).toBe(2);
      });

      it('keeps a session already loaded on screen while it is fetched again', async () => {
        const handler = jest
          .fn()
          .mockResolvedValueOnce(pageOneResponse)
          .mockResolvedValueOnce(
            buildResponse({
              id: OTHER_SESSION_ID,
              nodes: pageTwoEvents,
              hasNextPage: false,
              hasPreviousPage: false,
            }),
          )
          .mockReturnValue(new Promise(() => {}));
        createComponent({ handler });
        await waitForPromises();
        await wrapper.setProps({ activeItem: { ...mockActiveItem, id: OTHER_SESSION_ID } });
        await waitForPromises();

        await wrapper.setProps({ activeItem: mockActiveItem });
        await waitForPromises();

        expect(handler).toHaveBeenCalledTimes(3);
        expect(findSessionDetailsBody().props('isLoading')).toBe(false);
        expect(findSessionDetailsBody().props('events')).toEqual(pageOneEvents);
      });

      describe('when fetching it again fails', () => {
        it('keeps a session already loaded on screen', async () => {
          const handler = jest
            .fn()
            .mockResolvedValueOnce(pageOneResponse)
            .mockResolvedValueOnce(
              buildResponse({
                id: OTHER_SESSION_ID,
                nodes: pageTwoEvents,
                hasNextPage: false,
                hasPreviousPage: false,
              }),
            )
            .mockRejectedValue(new Error('Server is under load'));
          createComponent({ handler });
          await waitForPromises();
          await wrapper.setProps({ activeItem: { ...mockActiveItem, id: OTHER_SESSION_ID } });
          await waitForPromises();

          await wrapper.setProps({ activeItem: mockActiveItem });
          await waitForPromises();

          expect(handler).toHaveBeenCalledTimes(3);
          expect(wrapper.text()).not.toContain('Failed to load audit events.');
          expect(findSessionDetailsBody().props('events')).toEqual(pageOneEvents);
        });
      });

      describe('when a session fails to load with nothing on screen', () => {
        it('shows the error', async () => {
          createComponent({
            handler: jest.fn().mockRejectedValue(new Error('Server is under load')),
          });
          await waitForPromises();

          expect(wrapper.text()).toContain('Failed to load audit events.');
        });
      });

      it("shows the loading state, not the previous session's events, while a new session loads", async () => {
        const handler = jest
          .fn()
          .mockResolvedValueOnce(pageOneResponse)
          .mockReturnValue(new Promise(() => {}));
        createComponent({ handler });
        await waitForPromises();

        await wrapper.setProps({ activeItem: { ...mockActiveItem, id: OTHER_SESSION_ID } });
        await waitForPromises();

        expect(findSessionDetailsBody().props('isLoading')).toBe(true);
        expect(wrapper.findByTestId('audit-events-timeline').exists()).toBe(false);
      });
    });
  });
  describe('with a session from a connected agent', () => {
    const GOVERNANCE_SESSION_ID = 'gid://gitlab/Ai::Governance::Session/502';
    const governanceItem = {
      ...mockActiveItem,
      id: GOVERNANCE_SESSION_ID,
      sessionId: 'abc-123',
      source: 'CLAUDE_CODE_GLAB',
      flowType: null,
      webPath: null,
      downloadPath: null,
    };

    const buildSessionsResponse = (parentKey, nodes) => ({
      data: {
        [parentKey]: {
          id: parentKey === 'project' ? 'gid://gitlab/Project/1' : 'gid://gitlab/Group/1',
          aiGovernanceSessions: {
            nodes,
            __typename: 'AiGovernanceSessionConnection',
          },
          __typename: parentKey === 'project' ? 'Project' : 'Group',
        },
      },
    });

    const sessionNode = {
      id: GOVERNANCE_SESSION_ID,
      violationsCount: null,
      auditEvents: {
        nodes: pageOneEvents,
        pageInfo: {
          hasNextPage: false,
          hasPreviousPage: false,
          startCursor: 'event-1',
          endCursor: 'event-2',
          __typename: 'PageInfo',
        },
        __typename: 'AiAuditEventConnection',
      },
      __typename: 'AiGovernanceSession',
    };

    let linksHandler;

    const createSessionsComponent = ({
      query,
      handler,
      provide = {},
      activeItem = governanceItem,
      linksQuery = getProjectAiGovernanceSessionLinksQuery,
      linksResponse = jest.fn().mockResolvedValue(buildSessionLinksResponse('project')),
      props = {},
    }) => {
      linksHandler = linksResponse;
      const apolloProvider = createMockApollo([
        [query, handler],
        [linksQuery, linksHandler],
      ]);

      wrapper = shallowMountExtended(SessionDetailsDrawer, {
        apolloProvider,
        provide: {
          projectFullPath: PROJECT_FULL_PATH,
          groupFullPath: null,
          ...provide,
        },
        propsData: { activeItem, ...props },
        stubs: {
          MountingPortal: { template: '<div><slot /></div>' },
          DynamicPanel: { template: '<div><slot name="header" /><slot /></div>' },
          SessionDetailsBody,
          SessionAuditEventsList,
          CrudComponent,
          GlAttributeList,
          GlButton,
        },
      });
    };

    it('queries the project session by id', async () => {
      const handler = jest.fn().mockResolvedValue(buildSessionsResponse('project', [sessionNode]));
      createSessionsComponent({ query: getProjectAiGovernanceSessionAuditEventsQuery, handler });
      await waitForPromises();

      expect(handler).toHaveBeenCalledWith(
        expect.objectContaining({ projectFullPath: PROJECT_FULL_PATH, id: GOVERNANCE_SESSION_ID }),
      );
      expect(wrapper.findByTestId('audit-events-timeline').exists()).toBe(true);
    });

    it('queries the group session by id in group mode', async () => {
      const handler = jest.fn().mockResolvedValue(buildSessionsResponse('group', [sessionNode]));
      createSessionsComponent({
        query: getGroupAiGovernanceSessionAuditEventsQuery,
        handler,
        provide: { projectFullPath: null, groupFullPath: 'gitlab-org' },
      });
      await waitForPromises();

      expect(handler).toHaveBeenCalledWith(
        expect.objectContaining({ groupFullPath: 'gitlab-org', id: GOVERNANCE_SESSION_ID }),
      );
    });

    describe('when the session is not found', () => {
      it('shows the error alert', async () => {
        const handler = jest.fn().mockResolvedValue(buildSessionsResponse('project', []));
        createSessionsComponent({ query: getProjectAiGovernanceSessionAuditEventsQuery, handler });
        await waitForPromises();

        expect(wrapper.text()).toContain('Failed to load audit events.');
      });
    });

    describe('when the active item has no id', () => {
      it('skips the query', async () => {
        const handler = jest.fn();
        createSessionsComponent({
          query: getProjectAiGovernanceSessionAuditEventsQuery,
          handler,
          activeItem: { ...governanceItem, id: null },
        });
        await waitForPromises();

        expect(handler).not.toHaveBeenCalled();
      });
    });

    describe('session links', () => {
      const findLinkedItems = () => wrapper.findComponent(SessionLinkedItems);
      const auditEventsHandler = () =>
        jest.fn().mockResolvedValue(buildSessionsResponse('project', [sessionNode]));

      it('queries the project session links by id and shows them', async () => {
        createSessionsComponent({
          query: getProjectAiGovernanceSessionAuditEventsQuery,
          handler: auditEventsHandler(),
        });
        await waitForPromises();

        expect(linksHandler).toHaveBeenCalledWith({
          projectFullPath: PROJECT_FULL_PATH,
          id: GOVERNANCE_SESSION_ID,
        });
        expect(findSessionDetailsBody().props('links')).toEqual(mockGroupedSessionLinks);
        expect(findLinkedItems().exists()).toBe(true);
      });

      it('shows a pipeline the session was started from', async () => {
        createSessionsComponent({
          query: getProjectAiGovernanceSessionAuditEventsQuery,
          handler: auditEventsHandler(),
        });
        await waitForPromises();

        expect(findSessionDetailsBody().props('links').startedFrom).toContainEqual({
          id: 'gid://gitlab/Ci::Pipeline/41',
          kind: 'pipeline',
          title: 'Pipeline #41',
          reference: null,
          url: '/gitlab-org/security-scanner/-/pipelines/41',
        });
      });

      describe('when embedded', () => {
        it('passes the links to the session cards', async () => {
          createSessionsComponent({
            query: getProjectAiGovernanceSessionAuditEventsQuery,
            handler: auditEventsHandler(),
            props: { embedded: true },
          });
          await waitForPromises();

          expect(findSessionDetailsCards().props('links')).toEqual(mockGroupedSessionLinks);
          expect(findSessionDetailsCards().props('events')).toHaveLength(2);
        });
      });

      it('hides the previous session links while new links load', async () => {
        const sessionBId = 'gid://gitlab/Ai::Governance::Session/503';
        const sessionANode =
          buildSessionLinksResponse('project').data.project.aiGovernanceSessions.nodes[0];
        const sessionBResponse = buildSessionLinksResponse('project', [
          {
            ...sessionANode,
            id: sessionBId,
            mergeRequestLinks: buildLinkConnection(
              'AiGovernanceSessionMergeRequestLinkConnection',
              [
                {
                  ...sessionANode.mergeRequestLinks.nodes[0],
                  mergeRequest: {
                    ...sessionANode.mergeRequestLinks.nodes[0].mergeRequest,
                    title: 'Session B linked item',
                  },
                },
              ],
            ),
          },
        ]);
        let resolveSessionBLinks;
        const pendingSessionBLinks = new Promise((resolve) => {
          resolveSessionBLinks = resolve;
        });
        const linksResponse = jest
          .fn()
          .mockResolvedValueOnce(buildSessionLinksResponse('project'))
          .mockReturnValueOnce(pendingSessionBLinks);

        createSessionsComponent({
          query: getProjectAiGovernanceSessionAuditEventsQuery,
          handler: auditEventsHandler(),
          linksResponse,
        });
        await waitForPromises();

        expect(findLinkedItems().exists()).toBe(true);

        await wrapper.setProps({ activeItem: { ...governanceItem, id: sessionBId } });
        await waitForPromises();

        expect(findSessionDetailsBody().props('links')).toBeNull();
        expect(findLinkedItems().exists()).toBe(false);

        resolveSessionBLinks(sessionBResponse);
        await waitForPromises();

        expect(findSessionDetailsBody().props('links').startedFrom[0].title).toBe(
          'Session B linked item',
        );
        expect(findLinkedItems().exists()).toBe(true);
      });

      it('queries the group session links by id in group mode', async () => {
        createSessionsComponent({
          query: getGroupAiGovernanceSessionAuditEventsQuery,
          handler: jest.fn().mockResolvedValue(buildSessionsResponse('group', [sessionNode])),
          provide: { projectFullPath: null, groupFullPath: 'gitlab-org' },
          linksQuery: getGroupAiGovernanceSessionLinksQuery,
          linksResponse: jest.fn().mockResolvedValue(buildSessionLinksResponse('group')),
        });
        await waitForPromises();

        expect(linksHandler).toHaveBeenCalledWith({
          groupFullPath: 'gitlab-org',
          id: GOVERNANCE_SESSION_ID,
        });
        expect(findLinkedItems().exists()).toBe(true);
      });

      describe('when paging through the audit events', () => {
        it('does not refetch the links', async () => {
          const handler = auditEventsHandler();
          createSessionsComponent({
            query: getProjectAiGovernanceSessionAuditEventsQuery,
            handler,
          });
          await waitForPromises();

          findSessionDetailsBody().vm.$emit('next', 'event-2');
          await waitForPromises();

          expect(handler).toHaveBeenCalledTimes(2);
          expect(handler).toHaveBeenLastCalledWith(expect.objectContaining({ after: 'event-2' }));
          expect(linksHandler).toHaveBeenCalledTimes(1);
        });
      });

      describe('when the session has no links', () => {
        it('does not show the linked items', async () => {
          createSessionsComponent({
            query: getProjectAiGovernanceSessionAuditEventsQuery,
            handler: auditEventsHandler(),
            linksResponse: jest.fn().mockResolvedValue(
              buildSessionLinksResponse('project', [
                {
                  id: GOVERNANCE_SESSION_ID,
                  mergeRequestLinks: buildLinkConnection(
                    'AiGovernanceSessionMergeRequestLinkConnection',
                  ),
                  noteLinks: buildLinkConnection('AiGovernanceSessionNoteLinkConnection'),
                  workItemLinks: buildLinkConnection('AiGovernanceSessionWorkItemLinkConnection'),
                  pipelineLinks: buildLinkConnection('AiGovernanceSessionPipelineLinkConnection'),
                  __typename: 'AiGovernanceSession',
                },
              ]),
            ),
          });
          await waitForPromises();

          expect(findLinkedItems().exists()).toBe(false);
        });
      });

      describe('when the query fails', () => {
        it('hides the linked items without affecting the audit events', async () => {
          createSessionsComponent({
            query: getProjectAiGovernanceSessionAuditEventsQuery,
            handler: auditEventsHandler(),
            linksResponse: jest.fn().mockRejectedValue(new Error('GraphQL error')),
          });
          await waitForPromises();

          expect(findLinkedItems().exists()).toBe(false);
          expect(findSessionDetailsBody().props('links')).toBeNull();
          expect(wrapper.findByTestId('audit-events-timeline').exists()).toBe(true);
          expect(wrapper.text()).not.toContain('Failed to load audit events.');
          expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
        });
      });

      describe('when the active item has no id', () => {
        it('skips the links query', async () => {
          createSessionsComponent({
            query: getProjectAiGovernanceSessionAuditEventsQuery,
            handler: jest.fn(),
            activeItem: { ...governanceItem, id: null },
          });
          await waitForPromises();

          expect(linksHandler).not.toHaveBeenCalled();
        });
      });
    });
  });
});
