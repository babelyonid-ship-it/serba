import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlEmptyState, GlTab, GlTabs } from '@gitlab/ui';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import setWindowLocation from 'helpers/set_window_location_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import GovernanceApp from 'ee/ai/governance/components/governance_app.vue';
import AiGovernanceDashboardApp from 'ee/ai/governance/components/dashboard/dashboard_app.vue';
import AgentArtifactsApp from 'ee/agent_artifacts/components/agent_artifacts_app.vue';
import AiToolManagementApp from 'ee/ai/governance/components/ai_tool_management/ai_tool_management_app.vue';
import McpRegistryApp from 'ee/ai/governance/components/mcp_registry/mcp_registry_app.vue';
import ConnectedAgentsApp from 'ee/ai/governance/components/connected_agents/connected_agents_app.vue';
import getMcpServersQuery from 'ee/ai/governance/graphql/queries/get_mcp_servers.query.graphql';
import getAiAgentIdentitiesQuery from 'ee/ai/governance/graphql/queries/get_ai_agent_identities.query.graphql';
import PageHeading from '~/vue_shared/components/page_heading.vue';

Vue.use(VueApollo);

const ALL_TABS = [
  'dashboard',
  'tool-management',
  'agent-artifacts',
  'mcp-registry',
  'connected-agents',
];

describe('GovernanceApp', () => {
  let wrapper;

  const createComponent = ({
    glFeatures = {},
    permittedTabs = ALL_TABS,
    mountFn = shallowMountExtended,
    mcpServersAvailable = true,
    mcpRegistryUnavailableReason = '',
  } = {}) => {
    // The lazy tabs resolve their async components after waitForPromises; provide a
    // client so the Apollo-backed MCP registry tab does not error when it mounts.
    const apolloProvider = createMockApollo([
      [
        getMcpServersQuery,
        jest.fn().mockResolvedValue({
          data: {
            aiCatalogMcpServers: {
              nodes: [],
              pageInfo: { hasNextPage: false, hasPreviousPage: false, __typename: 'PageInfo' },
              __typename: 'AiCatalogMcpServerConnection',
            },
          },
        }),
      ],
      [
        getAiAgentIdentitiesQuery,
        jest.fn().mockResolvedValue({
          data: {
            group: {
              id: 'gid://gitlab/Group/1',
              aiAgentIdentities: {
                nodes: [],
                pageInfo: {
                  hasNextPage: false,
                  hasPreviousPage: false,
                  startCursor: null,
                  endCursor: null,
                  __typename: 'PageInfo',
                },
                __typename: 'AiAgentIdentityConnection',
              },
              __typename: 'Group',
            },
          },
        }),
      ],
    ]);

    wrapper = mountFn(GovernanceApp, {
      apolloProvider,
      provide: {
        glFeatures,
        groupFullPath: 'gitlab-org',
        permittedTabs,
        mcpServersAvailable,
        mcpRegistryUnavailableReason,
      },
    });
  };

  const findPageHeading = () => wrapper.findComponent(PageHeading);
  const findTabs = () => wrapper.findComponent(GlTabs);
  const findToolManagementTab = () => wrapper.findByTestId('tool-management-tab');
  const findAgentArtifactsTab = () => wrapper.findByTestId('agent-artifacts-tab');
  const findDashboardTab = () => wrapper.findByTestId('dashboard-tab');
  const findMcpRegistryTab = () => wrapper.findByTestId('mcp-registry-tab');
  const findConnectedAgentsTab = () => wrapper.findByTestId('connected-agents-tab');

  describe('page heading', () => {
    it('renders the page heading', () => {
      createComponent();

      expect(findPageHeading().exists()).toBe(true);
      expect(findPageHeading().text()).toContain('Control how your AI-powered features are used.');
    });
  });

  describe('GA layout names', () => {
    const tabTitle = (testId) => wrapper.findByTestId(testId).attributes('title');
    const heading = () => findPageHeading().props('heading');
    const openTab = async (index) => {
      findTabs().vm.$emit('input', index);
      await nextTick();
    };

    it('keeps the tab names and the page heading with the flag off', async () => {
      createComponent({ glFeatures: { aiGovernanceDashboard: true } });

      expect(tabTitle('tool-management-tab')).toBe('Tool management');
      expect(tabTitle('agent-artifacts-tab')).toBe('Audit events');
      expect(heading()).toBe('AI Governance');

      await openTab(2);

      expect(heading()).toBe('AI Governance');
    });

    describe('with the flag on', () => {
      const glFeatures = {
        aiGovernanceDashboard: true,
        aiGovernanceConnectedAgents: true,
        aiGovernanceDashboardGaLayout: true,
      };

      it('renames the Audit events tab and keeps the other tab names', () => {
        createComponent({ glFeatures });

        expect(tabTitle('dashboard-tab')).toBe('Dashboard');
        expect(tabTitle('tool-management-tab')).toBe('Tool management');
        expect(tabTitle('agent-artifacts-tab')).toBe('Audit log');
        expect(tabTitle('connected-agents-tab')).toBe('Connected agents');
        expect(tabTitle('mcp-registry-tab')).toBe('MCP registry');
      });

      describe.each`
        index | expected
        ${0}  | ${'AI Controls Dashboard'}
        ${1}  | ${'Tool management'}
        ${2}  | ${'Audit log'}
        ${3}  | ${'Connected agents'}
        ${4}  | ${'MCP registry'}
      `('when tab $index is open', ({ index, expected }) => {
        beforeEach(async () => {
          createComponent({ glFeatures });

          await openTab(index);
        });

        it(`heads the page with ${expected}`, () => {
          expect(heading()).toBe(expected);
        });
      });

      // Guards the tab list the heading reads from against the tabs the template renders.
      it('heads the page with the label of the open tab after the Dashboard', async () => {
        createComponent({ glFeatures });
        const labels = wrapper
          .findAllComponents(GlTab)
          .wrappers.map((tab) => tab.attributes('title'));
        const headings = [];

        for (let index = 1; index < labels.length; index += 1) {
          // eslint-disable-next-line no-await-in-loop
          await openTab(index);
          headings.push(heading());
        }

        expect(headings).toEqual(labels.slice(1));
      });

      it('names the tab opened from the tab query param', async () => {
        setWindowLocation('?tab=agent-artifacts');
        createComponent({ glFeatures, permittedTabs: [], mountFn: mountExtended });
        await waitForPromises();

        expect(heading()).toBe('Audit log');
      });

      it('finds the open tab with the Dashboard and Connected agents tabs hidden', async () => {
        createComponent({ glFeatures: { aiGovernanceDashboardGaLayout: true } });

        expect(heading()).toBe('Tool management');

        await openTab(2);

        expect(heading()).toBe('MCP registry');
      });
    });
  });

  describe('tabs', () => {
    it('renders the GlTabs component', () => {
      createComponent();

      expect(findTabs().exists()).toBe(true);
    });

    it('renders the Tool management tab', () => {
      createComponent();

      expect(findToolManagementTab().exists()).toBe(true);
    });

    it('renders the MCP registry tab', () => {
      createComponent();

      expect(findMcpRegistryTab().exists()).toBe(true);
    });
  });

  describe('Audit events tab', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the Audit events tab', () => {
      expect(findAgentArtifactsTab().exists()).toBe(true);
    });

    it('renders AgentArtifactsApp once the Audit events tab is opened', async () => {
      await findTabs().vm.$emit('input', 1);
      await waitForPromises();

      expect(wrapper.findComponent(AgentArtifactsApp).exists()).toBe(true);
    });
  });

  describe('when aiGovernanceDashboard feature flag is enabled', () => {
    beforeEach(() => {
      createComponent({ glFeatures: { aiGovernanceDashboard: true } });
    });

    it('renders the Dashboard tab', () => {
      expect(findDashboardTab().exists()).toBe(true);
    });

    it('renders AiGovernanceDashboardApp in the Dashboard tab it opens on', async () => {
      await waitForPromises();

      expect(wrapper.findComponent(AiGovernanceDashboardApp).exists()).toBe(true);
    });
  });

  describe('when aiGovernanceDashboard feature flag is disabled', () => {
    beforeEach(() => {
      createComponent({ glFeatures: { aiGovernanceDashboard: false } });
    });

    it('does not render the Dashboard tab', () => {
      expect(findDashboardTab().exists()).toBe(false);
    });
  });

  describe('Connected agents tab', () => {
    const connectedAgentsOn = { aiGovernanceConnectedAgents: true };

    describe('with aiGovernanceConnectedAgents enabled', () => {
      beforeEach(() => {
        createComponent({ glFeatures: connectedAgentsOn });
      });

      it('renders the tab', () => {
        expect(findConnectedAgentsTab().exists()).toBe(true);
      });

      it('renders ConnectedAgentsApp once the Connected agents tab is opened', async () => {
        await findTabs().vm.$emit('input', 2);
        await waitForPromises();

        expect(wrapper.findComponent(ConnectedAgentsApp).exists()).toBe(true);
      });
    });

    describe('with aiGovernanceConnectedAgents disabled', () => {
      beforeEach(() => {
        createComponent({ glFeatures: { aiGovernanceConnectedAgents: false } });
      });

      it('does not render the tab', () => {
        expect(findConnectedAgentsTab().exists()).toBe(false);
      });
    });

    describe('with the connected-agents tab query param', () => {
      beforeEach(() => {
        setWindowLocation('?tab=connected-agents');
      });

      describe('with aiGovernanceConnectedAgents enabled', () => {
        beforeEach(async () => {
          createComponent({ glFeatures: connectedAgentsOn, mountFn: mountExtended });
          await waitForPromises();
        });

        it('opens the Connected agents tab', () => {
          expect(findTabs().props('value')).toBe(2);
          expect(wrapper.findComponent(ConnectedAgentsApp).exists()).toBe(true);
        });
      });

      describe('with aiGovernanceConnectedAgents disabled', () => {
        beforeEach(async () => {
          createComponent({
            glFeatures: { aiGovernanceConnectedAgents: false },
            mountFn: mountExtended,
          });
          await waitForPromises();
        });

        it('opens the first tab', () => {
          expect(findTabs().props('value')).toBe(0);
          expect(findConnectedAgentsTab().exists()).toBe(false);
          expect(wrapper.findComponent(ConnectedAgentsApp).exists()).toBe(false);
          expect(wrapper.findComponent(AiToolManagementApp).exists()).toBe(true);
        });
      });
    });
  });

  describe('tab permissions', () => {
    describe('with a permitted tab', () => {
      beforeEach(async () => {
        createComponent({ permittedTabs: ['tool-management'] });
        await waitForPromises();
      });

      it('renders the tab app', () => {
        expect(wrapper.findComponent(AiToolManagementApp).exists()).toBe(true);
        expect(findToolManagementTab().findComponent(GlEmptyState).exists()).toBe(false);
      });
    });

    describe('with a tab that is not permitted', () => {
      beforeEach(async () => {
        createComponent({ permittedTabs: [] });
        await waitForPromises();
      });

      it('renders the empty state instead of the tab app', () => {
        expect(findToolManagementTab().exists()).toBe(true);
        expect(wrapper.findComponent(AiToolManagementApp).exists()).toBe(false);
        expect(findToolManagementTab().findComponent(GlEmptyState).props('title')).toBe(
          "You don't have access to this tab",
        );
      });
    });

    it('still renders every tab whose feature flag is on', () => {
      createComponent({
        glFeatures: {
          aiGovernanceDashboard: true,
          aiGovernanceConnectedAgents: true,
        },
        permittedTabs: [],
      });

      expect(findDashboardTab().exists()).toBe(true);
      expect(findToolManagementTab().exists()).toBe(true);
      expect(findAgentArtifactsTab().exists()).toBe(true);
      expect(findMcpRegistryTab().exists()).toBe(true);
      expect(findConnectedAgentsTab().exists()).toBe(true);
    });

    it('opens an unpermitted tab from the tab query param with the empty state', async () => {
      setWindowLocation('?tab=agent-artifacts');

      createComponent({
        permittedTabs: ['tool-management'],
        mountFn: mountExtended,
      });
      await waitForPromises();

      expect(findTabs().props('value')).toBe(1);
      expect(wrapper.findComponent(AiToolManagementApp).exists()).toBe(false);
      expect(wrapper.findComponent(AgentArtifactsApp).exists()).toBe(false);
      expect(findAgentArtifactsTab().findComponent(GlEmptyState).exists()).toBe(true);
    });
  });

  describe('MCP registry tab availability', () => {
    const findUnavailableState = () =>
      wrapper.findComponentByTestId('mcp-registry-unavailable-empty-state');
    const findNoAccessState = () => findMcpRegistryTab().findComponent(GlEmptyState);
    const descriptionPrefix =
      'MCP server blocking depends on MCP servers in the AI Catalog, an experimental feature.';

    describe('when MCP servers are unavailable', () => {
      beforeEach(async () => {
        createComponent({
          mcpServersAvailable: false,
          mcpRegistryUnavailableReason: 'flag_disabled',
        });
        await waitForPromises();
      });

      it('renders the unavailable state instead of the app and the no-access state', () => {
        expect(findMcpRegistryTab().exists()).toBe(true);
        expect(wrapper.findComponent(McpRegistryApp).exists()).toBe(false);
        expect(findMcpRegistryTab().findByTestId('no-access-empty-state').exists()).toBe(false);
        expect(findUnavailableState().props('title')).toBe('MCP server blocking is not available');
      });

      it('links the primary button to the docs', () => {
        expect(findUnavailableState().props()).toMatchObject({
          primaryButtonText: 'Learn more',
          primaryButtonLink: expect.stringContaining(
            '/user/ai-governance/tool-governance#block-model-context-protocol-mcp-servers',
          ),
        });
      });
    });

    it.each`
      reason                             | expected
      ${'not_released'}                  | ${'It is not available on this instance.'}
      ${'flag_disabled'}                 | ${'It is turned off on this instance. An instance administrator can turn it on.'}
      ${'duo_unavailable'}               | ${'It requires GitLab Duo Agent Platform and access to the AI Catalog. Ask an administrator or a group Owner.'}
      ${'experiments_disabled_group'}    | ${'Ask an Owner of the top-level group to turn on GitLab Duo experiment and beta features.'}
      ${'experiments_disabled_instance'} | ${'Ask an instance administrator to turn on beta and experimental features.'}
      ${'unknown_reason'}                | ${'It is not available on this instance.'}
      ${''}                              | ${'It is not available on this instance.'}
    `('renders the copy for reason "$reason"', ({ reason, expected }) => {
      createComponent({ mcpServersAvailable: false, mcpRegistryUnavailableReason: reason });

      expect(findUnavailableState().props('description')).toBe(`${descriptionPrefix} ${expected}`);
    });

    describe('with MCP servers unavailable and a tab that is not permitted', () => {
      beforeEach(() => {
        createComponent({ mcpServersAvailable: false, permittedTabs: [] });
      });

      it('renders the unavailable state', () => {
        expect(findUnavailableState().exists()).toBe(true);
        expect(findMcpRegistryTab().findByTestId('no-access-empty-state').exists()).toBe(false);
      });
    });

    describe('with an available, permitted tab', () => {
      beforeEach(async () => {
        createComponent({ permittedTabs: ['mcp-registry'] });
        await waitForPromises();
      });

      it('renders the app', () => {
        expect(wrapper.findComponent(McpRegistryApp).exists()).toBe(true);
        expect(findUnavailableState().exists()).toBe(false);
      });
    });

    describe('with an available tab that is not permitted', () => {
      beforeEach(async () => {
        createComponent({ permittedTabs: [] });
        await waitForPromises();
      });

      it('renders the no-access state', () => {
        expect(wrapper.findComponent(McpRegistryApp).exists()).toBe(false);
        expect(findUnavailableState().exists()).toBe(false);
        expect(findNoAccessState().props('title')).toBe("You don't have access to this tab");
      });
    });
  });

  describe('tracking', () => {
    const { bindInternalEventDocument } = useMockInternalEventsTracking();

    beforeEach(() => {
      createComponent({
        glFeatures: {
          aiGovernanceDashboard: true,
          aiGovernanceConnectedAgents: true,
        },
      });
    });

    it.each`
      testId                    | label
      ${'dashboard-tab'}        | ${'dashboard'}
      ${'tool-management-tab'}  | ${'tool_management'}
      ${'agent-artifacts-tab'}  | ${'audit_events'}
      ${'mcp-registry-tab'}     | ${'mcp_registry'}
      ${'connected-agents-tab'} | ${'connected_agents'}
    `('tracks a click on the $label tab', ({ testId, label }) => {
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      wrapper.findComponentByTestId(testId).vm.$emit('click');

      expect(trackEventSpy).toHaveBeenCalledWith(
        'click_tab_on_ai_governance_page',
        { label },
        undefined,
      );
    });

    it('does not track the tab opened on load', () => {
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      findTabs().vm.$emit('input', 1);

      expect(trackEventSpy).not.toHaveBeenCalledWith(
        'click_tab_on_ai_governance_page',
        expect.anything(),
        undefined,
      );
    });
  });
});
