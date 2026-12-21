import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlAvatar, GlIcon } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import ProjectAvatar from '~/vue_shared/components/project_avatar.vue';
import createMockApollo from 'helpers/mock_apollo_helper';
import { useFakeDate } from 'helpers/fake_date';
import waitForPromises from 'helpers/wait_for_promises';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import { visitUrl } from '~/lib/utils/url_utility';
import AuditTrailCard from 'ee/ai/governance/components/dashboard/cards/audit_trail_card.vue';
import getAiGovernanceSessionsQuery from 'ee/ai/governance/graphql/queries/get_ai_governance_sessions.query.graphql';
import getProjectAiGovernanceSessionsQuery from 'ee/ai/governance/graphql/queries/get_project_ai_governance_sessions.query.graphql';
import getAiGovernanceSessionsViolationsQuery from 'ee/ai/governance/graphql/queries/get_ai_governance_sessions_violations.query.graphql';
import getProjectAiGovernanceSessionsViolationsQuery from 'ee/ai/governance/graphql/queries/get_project_ai_governance_sessions_violations.query.graphql';
import ViolationsBadge from 'ee/agent_artifacts/components/violations_badge.vue';

jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

Vue.use(VueApollo);

const governanceSessionNode = ({
  id = 77,
  sessionId = '246234',
  flowType = 'software_development',
  source = 'GITLAB_DUO',
  agentType = null,
  auditEventsCount = 3,
  triggerEventType = 'MENTION',
} = {}) => ({
  __typename: 'AiGovernanceSession',
  id: `gid://gitlab/Ai::Governance::Session/${id}`,
  sessionId,
  flowType,
  source,
  agentType,
  sessionStartedAt: '2026-07-01T10:00:00Z',
  auditEventsCount,
  triggerEventType,
  webPath: null,
  downloadPath: `/download/${id}`,
  project: null,
  triggeredBy: {
    __typename: 'UserCore',
    id: 'gid://gitlab/User/1',
    name: 'Alice Smith',
    username: 'alice',
    avatarUrl: '/uploads/-/system/user/avatar/1/avatar.png',
    webPath: '/alice',
  },
});

const sessionsConnection = (nodes) => ({
  __typename: 'AiGovernanceSessionConnection',
  nodes,
});

const groupSessionsResponse = (nodes) => ({
  data: {
    group: {
      __typename: 'Group',
      id: 'gid://gitlab/Group/1',
      aiGovernanceSessions: sessionsConnection(nodes),
    },
  },
});

const projectSessionsResponse = (nodes) => ({
  data: {
    project: {
      __typename: 'Project',
      id: 'gid://gitlab/Project/1',
      aiGovernanceSessions: sessionsConnection(nodes),
    },
  },
});

const nodeSelectionsByName = (query) => {
  const [operation] = query.definitions;
  const [rootField] = operation.selectionSet.selections;
  const [connection] = rootField.selectionSet.selections.filter(
    (selection) => selection.name.value === 'aiGovernanceSessions',
  );
  const nodes = connection.selectionSet.selections.find(
    (selection) => selection.name.value === 'nodes',
  );

  return Object.fromEntries(
    nodes.selectionSet.selections.map((selection) => [selection.name.value, selection]),
  );
};

describe('AuditTrailCard', () => {
  let wrapper;

  const createComponent = ({
    provide = {},
    props = {},
    connectedAgentsFilter = true,
    violations = false,
    groupSessionsHandler,
    projectSessionsHandler,
    groupViolationsHandler,
    projectViolationsHandler,
  } = {}) => {
    const apolloProvider = createMockApollo([
      [
        getAiGovernanceSessionsQuery,
        groupSessionsHandler ?? jest.fn().mockResolvedValue(groupSessionsResponse([])),
      ],
      [
        getProjectAiGovernanceSessionsQuery,
        projectSessionsHandler ?? jest.fn().mockResolvedValue(projectSessionsResponse([])),
      ],
      [
        getAiGovernanceSessionsViolationsQuery,
        groupViolationsHandler ?? jest.fn().mockResolvedValue(groupSessionsResponse([])),
      ],
      [
        getProjectAiGovernanceSessionsViolationsQuery,
        projectViolationsHandler ?? jest.fn().mockResolvedValue(projectSessionsResponse([])),
      ],
    ]);

    wrapper = mountExtended(AuditTrailCard, {
      apolloProvider,
      propsData: props,
      provide: {
        groupFullPath: 'gitlab-duo',
        projectFullPath: null,
        glFeatures: {
          aiGovernanceConnectedAgentsFilter: connectedAgentsFilter,
          aiGovernanceViolations: violations,
        },
        ...provide,
      },
    });
  };

  const findRows = () => wrapper.findAllByTestId('audit-trail-row');
  const findEmptyState = () => wrapper.findByTestId('empty-state');
  const findAlert = () => wrapper.findComponent(GlAlert);
  const findViewAllLink = () => wrapper.findByTestId('view-all-link');

  const findChevron = (row) => row.find('[data-testid="audit-trail-chevron"]');

  it('shows the GA title with the GA layout', () => {
    createComponent({ provide: { aiGovernanceGaLayout: true } });

    expect(wrapper.find('h3').text()).toBe('Agent sessions to review');
  });

  it('shows the recent sessions title outside the GA layout', () => {
    createComponent();

    expect(wrapper.find('h2').text()).toBe('Recent agent sessions');
  });

  describe('date range in the GA layout', () => {
    useFakeDate(2026, 10, 25, 10);

    it.each`
      timeframe         | subtitle          | sessionStartedAfter
      ${'LAST_7_DAYS'}  | ${'Last 7 days'}  | ${'2026-11-18'}
      ${'LAST_30_DAYS'} | ${'Last 30 days'} | ${'2026-10-26'}
    `(
      'shows "$subtitle" and asks for sessions since $sessionStartedAfter',
      async ({ timeframe, subtitle, sessionStartedAfter }) => {
        const groupSessionsHandler = jest.fn().mockResolvedValue(groupSessionsResponse([]));
        createComponent({
          provide: { aiGovernanceGaLayout: true },
          props: { timeframe },
          groupSessionsHandler,
        });
        await waitForPromises();

        expect(wrapper.findByTestId('panel-subtitle').text()).toBe(subtitle);
        expect(groupSessionsHandler).toHaveBeenCalledWith(
          expect.objectContaining({ sessionStartedAfter }),
        );
      },
    );

    it('does not send a start time outside the GA layout', async () => {
      const groupSessionsHandler = jest.fn().mockResolvedValue(groupSessionsResponse([]));
      createComponent({
        props: { timeframe: 'LAST_30_DAYS' },
        groupSessionsHandler,
      });
      await waitForPromises();

      expect(groupSessionsHandler.mock.calls[0][0]).not.toHaveProperty('sessionStartedAfter');
    });
  });

  it('renders a row per recent session with a humanized title', async () => {
    createComponent({
      groupSessionsHandler: jest
        .fn()
        .mockResolvedValue(groupSessionsResponse([governanceSessionNode()])),
    });
    await waitForPromises();

    expect(findRows()).toHaveLength(1);
    expect(findRows().at(0).text()).toContain('Session #246234');
    expect(findRows().at(0).text()).toContain('3 audit events');
  });

  it('links a session to the audit events tab and shows a chevron', async () => {
    createComponent({
      groupSessionsHandler: jest
        .fn()
        .mockResolvedValue(groupSessionsResponse([governanceSessionNode()])),
    });
    await waitForPromises();

    const row = findRows().at(0);
    expect(row.element.tagName).toBe('A');
    expect(row.attributes('href')).toBe('?tab=agent-artifacts&session=246234');
    expect(findChevron(row).exists()).toBe(true);
  });

  // The link is built from the session id rather than the backend's webPath,
  // so a session with no project still links. webPath pointed at the session's
  // own page, which 404s for anyone who did not run it.
  it('still links a session that has no webPath', async () => {
    const node = { ...governanceSessionNode(), webPath: null };
    createComponent({
      groupSessionsHandler: jest.fn().mockResolvedValue(groupSessionsResponse([node])),
    });
    await waitForPromises();

    const row = findRows().at(0);
    expect(row.element.tagName).toBe('A');
    expect(row.attributes('href')).toBe('?tab=agent-artifacts&session=246234');
  });

  it('links "View all audit logs" to the audit events tab', async () => {
    createComponent();
    await waitForPromises();

    expect(findViewAllLink().attributes('href')).toBe('?tab=agent-artifacts');
  });

  describe('when there are no sessions', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('shows the empty state', () => {
      expect(findRows()).toHaveLength(0);
      expect(findEmptyState().exists()).toBe(true);
    });
  });

  describe('when the query fails', () => {
    beforeEach(async () => {
      createComponent({ groupSessionsHandler: jest.fn().mockRejectedValue(new Error('failed')) });
      await waitForPromises();
    });

    it('shows an error alert', () => {
      expect(findAlert().exists()).toBe(true);
    });
  });

  // `INTERNAL_DAP` is narrower than sending nothing, so the flag-off path
  // must send no `agentClass` key at all.
  describe('with the connected agents filter flag off', () => {
    it('sends no agentClass for a group', async () => {
      const groupSessionsHandler = jest.fn().mockResolvedValue(groupSessionsResponse([]));
      createComponent({ connectedAgentsFilter: false, groupSessionsHandler });
      await waitForPromises();

      expect(groupSessionsHandler).toHaveBeenCalledWith(
        expect.objectContaining({ groupFullPath: 'gitlab-duo', first: 5 }),
      );
      expect(groupSessionsHandler.mock.calls[0][0]).not.toHaveProperty('agentClass');
    });

    it('sends no agentClass for a project', async () => {
      const projectSessionsHandler = jest.fn().mockResolvedValue(projectSessionsResponse([]));
      createComponent({
        connectedAgentsFilter: false,
        provide: { projectFullPath: 'gitlab-duo/test' },
        projectSessionsHandler,
      });
      await waitForPromises();

      expect(projectSessionsHandler).toHaveBeenCalledWith(
        expect.objectContaining({ projectFullPath: 'gitlab-duo/test', first: 5 }),
      );
      expect(projectSessionsHandler.mock.calls[0][0]).not.toHaveProperty('agentClass');
    });

    it('ignores the agentClass prop it is given', async () => {
      const groupSessionsHandler = jest.fn().mockResolvedValue(groupSessionsResponse([]));
      createComponent({
        connectedAgentsFilter: false,
        props: { agentClass: 'INTERNAL_DAP' },
        groupSessionsHandler,
      });
      await waitForPromises();

      expect(groupSessionsHandler.mock.calls[0][0]).not.toHaveProperty('agentClass');
    });
  });

  it('defaults to the ALL agent class', async () => {
    const groupSessionsHandler = jest.fn().mockResolvedValue(groupSessionsResponse([]));
    createComponent({ groupSessionsHandler });
    await waitForPromises();

    expect(groupSessionsHandler).toHaveBeenCalledWith(
      expect.objectContaining({ agentClass: 'ALL' }),
    );
  });

  it('segments the sessions by the agent class it is given', async () => {
    const groupSessionsHandler = jest.fn().mockResolvedValue(groupSessionsResponse([]));
    createComponent({ props: { agentClass: 'EXTERNAL' }, groupSessionsHandler });
    await waitForPromises();

    expect(groupSessionsHandler).toHaveBeenCalledWith(
      expect.objectContaining({ agentClass: 'EXTERNAL' }),
    );
  });

  it('re-runs the query for the new class after an agent class change', async () => {
    const groupSessionsHandler = jest.fn().mockResolvedValue(groupSessionsResponse([]));
    createComponent({ groupSessionsHandler });
    await waitForPromises();

    await wrapper.setProps({ agentClass: 'INTERNAL_DAP' });
    await waitForPromises();

    expect(groupSessionsHandler).toHaveBeenLastCalledWith(
      expect.objectContaining({ agentClass: 'INTERNAL_DAP' }),
    );
  });

  describe('session rows', () => {
    it('reads aiGovernanceSessions', async () => {
      const groupSessionsHandler = jest
        .fn()
        .mockResolvedValue(groupSessionsResponse([governanceSessionNode()]));
      createComponent({ groupSessionsHandler });
      await waitForPromises();

      expect(groupSessionsHandler).toHaveBeenCalledWith({
        groupFullPath: 'gitlab-duo',
        first: 5,
        agentClass: 'ALL',
        withDetails: false,
        includeUsage: false,
      });
      expect(findRows()).toHaveLength(1);
    });

    // The audit events tab opens its drawer by Duo workflow id, so the link
    // carries `sessionId`, not the session row id.
    it('titles a Duo session by its workflow id and flow type, shows its count and source, and links its drawer', async () => {
      createComponent({
        groupSessionsHandler: jest
          .fn()
          .mockResolvedValue(groupSessionsResponse([governanceSessionNode()])),
      });
      await waitForPromises();

      const row = findRows().at(0);
      expect(row.text()).toContain('Session #246234 · Software development');
      expect(row.find('.gl-text-sm').text()).toBe('3 audit events · GitLab Duo');
      expect(row.attributes('href')).toBe('?tab=agent-artifacts&session=246234');
    });

    it('names an external session by its agent, shows the count alone, and links to its drawer', async () => {
      const node = governanceSessionNode({
        id: 78,
        sessionId: 'sess_9f2c',
        flowType: null,
        source: 'CLAUDE_CODE_GLAB',
        auditEventsCount: 2,
      });
      createComponent({
        groupSessionsHandler: jest.fn().mockResolvedValue(groupSessionsResponse([node])),
      });
      await waitForPromises();

      const row = findRows().at(0);
      expect(row.text()).toContain('Session #sess_9f2c done by Claude (glab)');
      expect(row.find('.gl-text-sm').text()).toBe('2 audit events');
      expect(row.attributes('href')).toBe('?tab=agent-artifacts&session=sess_9f2c');
    });

    it.each([
      ['CLAUDE_CODE_GLAB', 'cursor', 'Cursor (glab)'],
      ['CLAUDE_CODE_GLAB', 'codex', 'Codex (glab)'],
      ['CLAUDE_CODE_GLAB', 'claude-code', 'Claude (glab)'],
      ['CLAUDE_CODE_GLAB', null, 'Claude (glab)'],
      ['CLAUDE_CODE_COMPLIANCE_API', 'claude-code', 'Claude (Compliance API)'],
    ])(
      'names a %s session with the %s agent type after its agent',
      async (source, agentType, label) => {
        const node = governanceSessionNode({
          sessionId: 'sess_9f2c',
          flowType: null,
          source,
          agentType,
        });
        createComponent({
          groupSessionsHandler: jest.fn().mockResolvedValue(groupSessionsResponse([node])),
        });
        await waitForPromises();

        expect(findRows().at(0).text()).toContain(`Session #sess_9f2c done by ${label}`);
      },
    );

    it.each([
      ['5f1c2e9a-0b7d-4c3e-9a21-6d8e4f0b1c2a', 'Session #5f1c2e9a done by Cursor (glab)'],
      ['sess_9f2c', 'Session #sess_9f2c done by Cursor (glab)'],
    ])('titles an external session with the id %s as "%s"', async (sessionId, title) => {
      const node = governanceSessionNode({
        sessionId,
        flowType: null,
        source: 'CLAUDE_CODE_GLAB',
        agentType: 'cursor',
      });
      createComponent({
        groupSessionsHandler: jest.fn().mockResolvedValue(groupSessionsResponse([node])),
      });
      await waitForPromises();

      expect(findRows().at(0).text()).toContain(title);
    });

    it.each([
      ['claude-code', 'file-mock-claude.svg'],
      ['cursor', 'file-mock-cursor.svg'],
      ['codex', 'file-mock-codex.svg'],
    ])('shows the logo of a glab session with the %s agent type', async (agentType, logo) => {
      const node = governanceSessionNode({ flowType: null, source: 'CLAUDE_CODE_GLAB', agentType });
      createComponent({
        groupSessionsHandler: jest.fn().mockResolvedValue(groupSessionsResponse([node])),
      });
      await waitForPromises();

      const img = findRows().at(0).find('[data-testid="audit-trail-logo"]');
      expect(img.element.src).toBe(logo);
      expect(img.classes('gl-scale-150')).toBe(agentType === 'codex');
      expect(findRows().at(0).findAllComponents(GlIcon).at(0).props('name')).toBe('chevron-right');
    });

    it.each([
      ['GITLAB_DUO', null],
      ['CLAUDE_CODE_GLAB', 'opencode'],
    ])(
      'keeps the documents icon for a %s session with the %s agent type',
      async (source, agentType) => {
        const node = governanceSessionNode({ flowType: null, source, agentType });
        createComponent({
          groupSessionsHandler: jest.fn().mockResolvedValue(groupSessionsResponse([node])),
        });
        await waitForPromises();

        expect(findRows().at(0).find('img').exists()).toBe(false);
        expect(findRows().at(0).findAllComponents(GlIcon).at(0).props('name')).toBe('documents');
      },
    );

    it('keeps the full id and the flow type in a GitLab Duo session title', async () => {
      const node = governanceSessionNode({ sessionId: '5f1c2e9a-0b7d-4c3e-9a21-6d8e4f0b1c2a' });
      createComponent({
        groupSessionsHandler: jest.fn().mockResolvedValue(groupSessionsResponse([node])),
      });
      await waitForPromises();

      expect(findRows().at(0).text()).toContain(
        'Session #5f1c2e9a-0b7d-4c3e-9a21-6d8e4f0b1c2a · Software development',
      );
    });

    it('renders an unknown source with the flow type name and the count alone', async () => {
      const node = governanceSessionNode({ id: 79, sessionId: 'x1', source: 'SOMETHING_NEW' });
      createComponent({
        groupSessionsHandler: jest.fn().mockResolvedValue(groupSessionsResponse([node])),
      });
      await waitForPromises();

      const row = findRows().at(0);
      expect(row.text()).toContain('Session #x1 · Software development');
      expect(row.text()).not.toContain('undefined');
      expect(row.find('.gl-text-sm').text()).toBe('3 audit events');
    });

    it('shows a zero count as "0 audit events"', async () => {
      const node = governanceSessionNode({ id: 80, sessionId: '1', auditEventsCount: 0 });
      createComponent({
        groupSessionsHandler: jest.fn().mockResolvedValue(groupSessionsResponse([node])),
      });
      await waitForPromises();

      expect(findRows().at(0).find('.gl-text-sm').text()).toBe('0 audit events · GitLab Duo');
    });

    it('uses the project-level sessions query in project mode', async () => {
      const projectSessionsHandler = jest
        .fn()
        .mockResolvedValue(projectSessionsResponse([governanceSessionNode()]));
      createComponent({
        provide: { projectFullPath: 'gitlab-duo/test' },
        projectSessionsHandler,
      });
      await waitForPromises();

      expect(projectSessionsHandler).toHaveBeenCalledWith({
        projectFullPath: 'gitlab-duo/test',
        first: 5,
        agentClass: 'ALL',
        withDetails: false,
        includeUsage: false,
      });
      expect(findRows()).toHaveLength(1);
    });
  });

  it('states the 180-day window and that it is not scoped to the selected date range', async () => {
    createComponent();
    await waitForPromises();

    expect(wrapper.findByTestId('card-footnote').text()).toBe(
      'Shows the last 180 days, not filtered by date range.',
    );
  });

  describe('with the side panel', () => {
    const openGovernancePanel = jest.fn();
    // Returns whether the card stopped the link, then stops it anyway, since jsdom cannot navigate.
    const clickRow = (init = {}) => {
      let preventedByCard;
      const stopNavigation = (event) => {
        preventedByCard = event.defaultPrevented;
        event.preventDefault();
      };

      wrapper.element.addEventListener('click', stopNavigation);
      findRows()
        .at(0)
        .element.dispatchEvent(
          new MouseEvent('click', { bubbles: true, cancelable: true, ...init }),
        );
      wrapper.element.removeEventListener('click', stopNavigation);

      return preventedByCard;
    };

    const createWithSession = async ({ provide = { openGovernancePanel } } = {}) => {
      createComponent({
        provide,
        groupSessionsHandler: jest
          .fn()
          .mockResolvedValue(groupSessionsResponse([governanceSessionNode()])),
      });
      await waitForPromises();
    };

    it('asks for the session details if there is a panel to open them in', async () => {
      const groupSessionsHandler = jest.fn().mockResolvedValue(groupSessionsResponse([]));
      createComponent({
        provide: { openGovernancePanel },
        groupSessionsHandler,
      });
      await waitForPromises();

      expect(groupSessionsHandler).toHaveBeenCalledWith(
        expect.objectContaining({ withDetails: true }),
      );
    });

    describe.each`
      aiGovernanceSessionUsage | includeUsage
      ${true}                  | ${true}
      ${false}                 | ${false}
    `(
      'when the usage flag is $aiGovernanceSessionUsage',
      ({ aiGovernanceSessionUsage, includeUsage }) => {
        let groupSessionsHandler;

        beforeEach(async () => {
          groupSessionsHandler = jest.fn().mockResolvedValue(groupSessionsResponse([]));
          createComponent({
            provide: {
              openGovernancePanel,
              glFeatures: { aiGovernanceSessionUsage },
            },
            groupSessionsHandler,
          });
          await waitForPromises();
        });

        it(`sets includeUsage to ${includeUsage}`, () => {
          expect(groupSessionsHandler).toHaveBeenCalledWith(
            expect.objectContaining({ includeUsage }),
          );
        });
      },
    );

    it('opens the session in the panel, with no list under it', async () => {
      await createWithSession();

      expect(clickRow()).toBe(true);
      expect(openGovernancePanel).toHaveBeenCalledWith('session', {
        session: expect.objectContaining({
          id: 'gid://gitlab/Ai::Governance::Session/77',
          sessionId: '246234',
          triggeredBy: expect.objectContaining({ name: 'Alice Smith' }),
        }),
      });
    });

    describe('with the demo usage flag', () => {
      const usageNode = {
        ...governanceSessionNode(),
        usage: {
          __typename: 'AiGovernanceSessionUsage',
          status: 'PENDING',
          unavailableReason: null,
          credits: null,
          primaryModel: null,
          updatedAt: null,
        },
      };
      const openWithFlags = async (glFeatures) => {
        createComponent({
          provide: { openGovernancePanel, glFeatures },
          groupSessionsHandler: jest.fn().mockResolvedValue(groupSessionsResponse([usageNode])),
        });
        await waitForPromises();
        clickRow();
      };

      it('opens a session with simulated usage with both usage flags on', async () => {
        await openWithFlags({ aiGovernanceSessionUsage: true, aiGovernanceDemoUsage: true });

        expect(openGovernancePanel).toHaveBeenCalledWith('session', {
          session: expect.objectContaining({
            usage: expect.objectContaining({ status: 'AVAILABLE', credits: expect.any(Number) }),
          }),
        });
      });

      it('opens a session with its billing usage with only the usage flag on', async () => {
        await openWithFlags({ aiGovernanceSessionUsage: true });

        expect(openGovernancePanel).toHaveBeenCalledWith('session', {
          session: expect.objectContaining({
            usage: expect.objectContaining({ status: 'PENDING', credits: null }),
          }),
        });
      });

      it('opens a session with no simulated usage with only the demo flag on', async () => {
        await openWithFlags({ aiGovernanceDemoUsage: true });

        expect(openGovernancePanel.mock.calls[0][1].session.usage?.status).not.toBe('AVAILABLE');
      });
    });

    it('opens the session with its trigger event type, for the Trigger event row', async () => {
      await createWithSession();

      clickRow();

      expect(openGovernancePanel).toHaveBeenCalledWith('session', {
        session: expect.objectContaining({ triggerEventType: 'MENTION' }),
      });
    });

    it.each([
      ['group', getAiGovernanceSessionsQuery],
      ['project', getProjectAiGovernanceSessionsQuery],
      ['group violations', getAiGovernanceSessionsViolationsQuery],
      ['project violations', getProjectAiGovernanceSessionsViolationsQuery],
    ])('selects the trigger event type of the %s query with the other details', (_, query) => {
      const { triggerEventType, webPath } = nodeSelectionsByName(query);
      const includeDirective = ({ directives }) =>
        directives.find((directive) => directive.name.value === 'include');
      const condition = (selection) => includeDirective(selection).arguments[0].value.name.value;

      expect(condition(triggerEventType)).toBe('withDetails');
      expect(condition(triggerEventType)).toBe(condition(webPath));
    });

    describe('when the panel is off', () => {
      beforeEach(() => createWithSession({ provide: {} }));

      it('keeps the link', () => {
        expect(clickRow()).toBe(false);
        expect(findRows().at(0).attributes('href')).toBe('?tab=agent-artifacts&session=246234');
      });
    });

    it.each(['metaKey', 'ctrlKey', 'shiftKey'])('keeps the link on %s-click', async (key) => {
      await createWithSession();

      expect(clickRow({ [key]: true })).toBe(false);
      expect(openGovernancePanel).not.toHaveBeenCalled();
    });
  });

  describe('tracking', () => {
    const { bindInternalEventDocument } = useMockInternalEventsTracking();
    const CARD_LINK_EVENT = 'click_card_link_on_ai_governance_dashboard';

    beforeEach(async () => {
      createComponent({
        groupSessionsHandler: jest
          .fn()
          .mockResolvedValue(groupSessionsResponse([governanceSessionNode()])),
      });
      await waitForPromises();
    });

    it('marks each row as a card link click on the audit trail card', () => {
      expect(findRows().at(0).attributes()).toMatchObject({
        'data-event-tracking': CARD_LINK_EVENT,
        'data-event-label': 'audit_trail',
        'data-event-property': 'row',
      });
    });

    it('marks the view-all link as a card link click on the audit trail card', () => {
      expect(findViewAllLink().attributes()).toMatchObject({
        'data-event-tracking': CARD_LINK_EVENT,
        'data-event-label': 'audit_trail',
        'data-event-property': 'view_all',
      });
    });

    it('tracks a row click', () => {
      const { triggerEvent, trackEventSpy } = bindInternalEventDocument(wrapper.element);

      triggerEvent('[data-testid="audit-trail-row"]');

      expect(trackEventSpy).toHaveBeenCalledWith(CARD_LINK_EVENT, {
        label: 'audit_trail',
        property: 'row',
      });
    });
  });

  describe('table in the GA layout', () => {
    const project = {
      __typename: 'Project',
      id: 'gid://gitlab/Project/7',
      name: 'payments-api',
      webPath: '/acme/payments-api',
      fullPath: 'acme/payments-api',
    };
    const externalSession = {
      ...governanceSessionNode({
        sessionId: '5f1c2e9a-0b7d-4c3e-9a21-6d8e4f0b1c2a',
        flowType: null,
        source: 'CLAUDE_CODE_GLAB',
        agentType: 'claude-code',
      }),
      project,
    };

    let groupSessionsHandler;

    const createGaComponent = async ({ nodes = [externalSession], provide = {} } = {}) => {
      groupSessionsHandler = jest.fn().mockResolvedValue(groupSessionsResponse(nodes));
      createComponent({
        provide: { aiGovernanceGaLayout: true, ...provide },
        groupSessionsHandler,
      });
      await waitForPromises();
    };

    const findTable = () => wrapper.findByTestId('audit-trail-table');
    const findHeaders = () =>
      findTable()
        .findAll('thead th')
        .wrappers.map((th) => th.text());
    const findCells = (index = 0) => findTable().findAll('tbody tr').at(index).findAll('th, td');
    const findSessionLink = () => wrapper.findByTestId('audit-trail-session-link');

    it('renders a table with a header in place of the list rows', async () => {
      await createGaComponent();

      expect(findHeaders()).toEqual(['Session', 'Agent', 'User', 'Project']);
      expect(findTable().findAll('tbody tr')).toHaveLength(1);
      expect(findRows()).toHaveLength(0);
    });

    it('asks for the session details, which carry the user and the project', async () => {
      await createGaComponent();

      expect(groupSessionsHandler).toHaveBeenCalledWith(
        expect.objectContaining({ withDetails: true }),
      );
    });

    it('shows the short session id, the agent, the user and the project', async () => {
      await createGaComponent();

      expect(findCells().wrappers.map((cell) => cell.text())).toEqual([
        '#5f1c2e9a',
        'Claude',
        'Alice Smith',
        'P payments-api',
      ]);
      expect(wrapper.findByTestId('client-type-logo').element.src).toBe('file-mock-claude.svg');
      expect(
        wrapper.findByTestId('audit-trail-user').findComponent(GlAvatar).props(),
      ).toMatchObject({
        src: '/uploads/-/system/user/avatar/1/avatar.png',
        entityId: 1,
        entityName: 'Alice Smith',
        size: 24,
      });
      expect(wrapper.findComponent(ProjectAvatar).props()).toMatchObject({
        projectId: 'gid://gitlab/Project/7',
        projectName: 'payments-api',
        size: 16,
      });
    });

    it('leaves out the Project column on a project dashboard', async () => {
      createComponent({
        provide: { aiGovernanceGaLayout: true, projectFullPath: 'gitlab-duo/test' },
        projectSessionsHandler: jest
          .fn()
          .mockResolvedValue(projectSessionsResponse([externalSession])),
      });
      await waitForPromises();

      expect(findHeaders()).toEqual(['Session', 'Agent', 'User']);
      expect(wrapper.findByTestId('audit-trail-project').exists()).toBe(false);
    });

    describe('with the violations flag on', () => {
      const recentSession = {
        ...governanceSessionNode({ id: 78, sessionId: '246235' }),
        violationsCount: 0,
      };
      const flaggedSession = { ...externalSession, violationsCount: 2 };
      let groupViolationsHandler;

      const createViolationsComponent = async ({
        flagged,
        recent,
        provide = {},
        flaggedRequest = () => Promise.resolve(groupSessionsResponse(flagged)),
      }) => {
        groupSessionsHandler = jest.fn();
        groupViolationsHandler = jest
          .fn()
          .mockImplementation(({ hasViolation }) =>
            hasViolation ? flaggedRequest() : Promise.resolve(groupSessionsResponse(recent)),
          );
        createComponent({
          provide: { aiGovernanceGaLayout: true, clickHouseEnabled: true, ...provide },
          violations: true,
          groupSessionsHandler,
          groupViolationsHandler,
        });
        await waitForPromises();
      };

      const hasViolationRequests = () =>
        groupViolationsHandler.mock.calls.filter(([variables]) => variables.hasViolation);

      const findSessionLabels = () =>
        findTable()
          .findAll('tbody tr')
          .wrappers.map((row) => row.findAll('th, td').at(0).text());

      describe.each`
        description                 | provide
        ${'when ClickHouse is off'} | ${{ clickHouseEnabled: false }}
        ${'outside the GA layout'}  | ${{ aiGovernanceGaLayout: false }}
      `('$description', ({ provide }) => {
        beforeEach(async () => {
          await createViolationsComponent({
            flagged: [flaggedSession],
            recent: [recentSession, flaggedSession],
            provide,
          });
        });

        it('does not ask for the sessions with a violation', () => {
          expect(hasViolationRequests()).toHaveLength(0);
          expect(groupViolationsHandler).toHaveBeenCalledTimes(1);
        });
      });

      describe('when the request for flagged sessions fails', () => {
        beforeEach(async () => {
          await createViolationsComponent({
            recent: [recentSession],
            flaggedRequest: () => Promise.reject(new Error('requires ClickHouse')),
          });
        });

        it('keeps the recent sessions', () => {
          expect(findSessionLabels()).toEqual(['#246235']);
          expect(findAlert().exists()).toBe(false);
        });
      });

      describe('when a recent session has violations', () => {
        beforeEach(async () => {
          await createViolationsComponent({
            flagged: [flaggedSession],
            recent: [recentSession, flaggedSession],
          });
        });

        it('reads the recent sessions and the sessions with a violation', () => {
          expect(groupViolationsHandler).toHaveBeenCalledTimes(2);
          expect(groupViolationsHandler).toHaveBeenCalledWith(
            expect.objectContaining({ hasViolation: true, first: 5 }),
          );
          expect(groupSessionsHandler).not.toHaveBeenCalled();
        });

        it('lists the sessions with a violation first, each once', () => {
          expect(findSessionLabels()).toEqual(['#5f1c2e9a', '#246235']);
        });

        it('titles the card for review', () => {
          expect(wrapper.find('h3').text()).toBe('Agent sessions to review');
        });

        it('adds a Needs review column with the violations badge', () => {
          expect(findHeaders()).toEqual(['Session', 'Agent', 'User', 'Project', 'Needs review']);
          expect(
            findTable()
              .findAllComponents(ViolationsBadge)
              .wrappers.map((badge) => badge.props('count')),
          ).toEqual([2, 0]);
        });
      });

      describe('when opening a session in the side panel', () => {
        const openGovernancePanel = jest.fn();

        beforeEach(async () => {
          await createViolationsComponent({
            flagged: [flaggedSession],
            recent: [recentSession, flaggedSession],
            provide: { openGovernancePanel },
          });
        });

        it('requests the details and passes the trigger event type on', async () => {
          expect(groupViolationsHandler).toHaveBeenCalledWith(
            expect.objectContaining({ withDetails: true }),
          );

          await findSessionLink().trigger('click');

          expect(openGovernancePanel).toHaveBeenCalledWith('session', {
            session: expect.objectContaining({ triggerEventType: 'MENTION' }),
          });
        });
      });

      describe('when no listed session has a violation', () => {
        beforeEach(async () => {
          await createViolationsComponent({ flagged: [], recent: [recentSession] });
        });

        it('titles the card as recent sessions', () => {
          expect(findSessionLabels()).toEqual(['#246235']);
          expect(wrapper.find('h3').text()).toBe('Recent agent sessions');
        });
      });

      it('shows an older session with a violation first, within 5 rows', async () => {
        const recent = [1, 2, 3, 4, 5].map((n) => ({
          ...governanceSessionNode({ id: 90 + n, sessionId: `30000${n}` }),
          violationsCount: 0,
        }));
        const olderFlaggedSession = {
          ...governanceSessionNode({ id: 70, sessionId: '246200' }),
          violationsCount: 1,
        };
        await createViolationsComponent({ flagged: [olderFlaggedSession], recent });

        expect(findSessionLabels()).toEqual([
          '#246200',
          '#300001',
          '#300002',
          '#300003',
          '#300004',
        ]);
      });
    });

    describe('with the violations flag on a project dashboard', () => {
      let projectSessionsHandler;
      let projectViolationsHandler;

      beforeEach(async () => {
        projectSessionsHandler = jest.fn();
        projectViolationsHandler = jest
          .fn()
          .mockResolvedValue(projectSessionsResponse([{ ...externalSession, violationsCount: 1 }]));
        createComponent({
          provide: {
            aiGovernanceGaLayout: true,
            clickHouseEnabled: true,
            projectFullPath: 'gitlab-duo/test',
          },
          violations: true,
          projectSessionsHandler,
          projectViolationsHandler,
        });
        await waitForPromises();
      });

      it('reads the project sessions with their violation counts', () => {
        expect(projectViolationsHandler).toHaveBeenCalledWith(
          expect.objectContaining({ projectFullPath: 'gitlab-duo/test' }),
        );
        expect(projectViolationsHandler).toHaveBeenCalledWith(
          expect.objectContaining({ projectFullPath: 'gitlab-duo/test', hasViolation: true }),
        );
        expect(projectSessionsHandler).not.toHaveBeenCalled();
      });

      it('adds a Needs review column without the Project column', () => {
        expect(findHeaders()).toEqual(['Session', 'Agent', 'User', 'Needs review']);
        expect(findTable().findComponent(ViolationsBadge).props('count')).toBe(1);
      });
    });

    it('names a GitLab Duo session agent as the Audit events tab does', async () => {
      await createGaComponent({ nodes: [governanceSessionNode()] });

      expect(findCells().at(0).text()).toBe('#246234');
      expect(wrapper.findByTestId('audit-trail-agent').text()).toBe('GitLab Duo');
    });

    it('marks a missing user or project for screen readers', async () => {
      await createGaComponent({ nodes: [{ ...governanceSessionNode(), triggeredBy: null }] });

      expect(wrapper.findByTestId('audit-trail-user').exists()).toBe(false);
      expect(wrapper.findByTestId('audit-trail-project').exists()).toBe(false);
      expect(wrapper.findAllByText('None')).toHaveLength(2);
    });

    it('links the session id to its drawer, tracked as a row click', async () => {
      await createGaComponent();

      expect(findSessionLink().attributes()).toMatchObject({
        href: '?tab=agent-artifacts&session=5f1c2e9a-0b7d-4c3e-9a21-6d8e4f0b1c2a',
        'data-event-tracking': 'click_card_link_on_ai_governance_dashboard',
        'data-event-label': 'audit_trail',
        'data-event-property': 'row',
      });
    });

    it('opens the session in the side panel from the session id', async () => {
      const openGovernancePanel = jest.fn();
      await createGaComponent({ provide: { openGovernancePanel } });

      await findSessionLink().trigger('click');

      expect(openGovernancePanel).toHaveBeenCalledWith('session', {
        session: expect.objectContaining({ sessionId: '5f1c2e9a-0b7d-4c3e-9a21-6d8e4f0b1c2a' }),
      });
    });

    it('names the footer link "View in audit log"', async () => {
      await createGaComponent();

      expect(findViewAllLink().text()).toBe('View in audit log');
      expect(findViewAllLink().attributes('href')).toBe('?tab=agent-artifacts');
    });

    it('keeps the list rows and the footnote without the GA layout', async () => {
      createComponent({
        groupSessionsHandler: jest.fn().mockResolvedValue(groupSessionsResponse([externalSession])),
      });
      await waitForPromises();

      expect(findTable().exists()).toBe(false);
      expect(findRows()).toHaveLength(1);
      expect(findViewAllLink().text()).toBe('View all');
      expect(wrapper.findByTestId('card-footnote').exists()).toBe(true);
    });

    describe('clicking a row', () => {
      const { bindInternalEventDocument } = useMockInternalEventsTracking();
      const sessionHref = '?tab=agent-artifacts&session=5f1c2e9a-0b7d-4c3e-9a21-6d8e4f0b1c2a';
      const findFirstRow = () => findTable().findAll('tbody tr').at(0);
      const clickRow = (options) => findFirstRow().findAll('td').at(0).trigger('click', options);

      it('opens the session in the side panel from anywhere on the row, tracked', async () => {
        const openGovernancePanel = jest.fn();
        await createGaComponent({ provide: { openGovernancePanel } });
        const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

        await clickRow();

        expect(openGovernancePanel).toHaveBeenCalledWith('session', {
          session: expect.objectContaining({ sessionId: '5f1c2e9a-0b7d-4c3e-9a21-6d8e4f0b1c2a' }),
        });
        expect(trackEventSpy).toHaveBeenCalledWith(
          'click_card_link_on_ai_governance_dashboard',
          { label: 'audit_trail', property: 'row' },
          undefined,
        );
        expect(visitUrl).not.toHaveBeenCalled();
      });

      it('opens the session link in a new tab on a modified click', async () => {
        const openGovernancePanel = jest.fn();
        await createGaComponent({ provide: { openGovernancePanel } });

        await clickRow({ metaKey: true });

        expect(openGovernancePanel).not.toHaveBeenCalled();
        expect(visitUrl).toHaveBeenCalledWith(sessionHref, true);
      });

      it('follows the session link without the side panel', async () => {
        await createGaComponent();

        await clickRow();

        expect(visitUrl).toHaveBeenCalledWith(sessionHref, false);
      });

      it('makes the row the one keyboard stop, described as opening the details', async () => {
        await createGaComponent();

        const hint = wrapper.find(`#${findFirstRow().attributes('aria-describedby')}`);
        expect(findFirstRow().attributes('tabindex')).toBe('0');
        expect(findSessionLink().attributes('tabindex')).toBe('-1');
        expect(hint.text()).toBe('Opens the details');
      });
    });
  });
});
