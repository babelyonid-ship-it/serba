<script>
import { defineAsyncComponent } from 'vue';
import { GlEmptyState, GlTab, GlTabs } from '@gitlab/ui';
import EmptyAccessSvg from '@gitlab/svgs/dist/illustrations/empty-state/empty-access-md.svg?url';
import { __, s__ } from '~/locale';
import { helpPagePath } from '~/helpers/help_page_helper';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import { InternalEvents } from '~/tracking';
import glFeatureFlagMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';

// `gaTitle` and `gaHeading` are the names the GA design gives a tab and the page heading
// while that tab is open, behind the GA layout flag.
const TABS = {
  DASHBOARD: {
    title: s__('AiGovernance|Dashboard'),
    gaHeading: s__('AiGovernance|AI Controls Dashboard'),
    queryParamValue: 'dashboard',
    trackingLabel: 'dashboard',
  },
  TOOL_MANAGEMENT: {
    title: s__('AiGovernance|Tool management'),
    queryParamValue: 'tool-management',
    trackingLabel: 'tool_management',
  },
  AGENT_ARTIFACTS: {
    title: __('Audit events'),
    gaTitle: s__('AiGovernance|Audit log'),
    queryParamValue: 'agent-artifacts',
    trackingLabel: 'audit_events',
  },
  MCP_REGISTRY: {
    title: s__('AiGovernance|MCP registry'),
    queryParamValue: 'mcp-registry',
    trackingLabel: 'mcp_registry',
  },
  CONNECTED_AGENTS: {
    title: s__('AiGovernance|Connected agents'),
    queryParamValue: 'connected-agents',
    trackingLabel: 'connected_agents',
  },
};

const MCP_DOCS_PATH = helpPagePath('user/ai-governance/tool-governance', {
  anchor: 'block-model-context-protocol-mcp-servers',
});

// Keys match the reasons the backend renders in `data-mcp-registry-unavailable-reason`.
const MCP_UNAVAILABLE_DESCRIPTIONS = {
  not_released: s__(
    'AiGovernance|MCP server blocking depends on MCP servers in the AI Catalog, an experimental feature. It is not available on this instance.',
  ),
  flag_disabled: s__(
    'AiGovernance|MCP server blocking depends on MCP servers in the AI Catalog, an experimental feature. It is turned off on this instance. An instance administrator can turn it on.',
  ),
  duo_unavailable: s__(
    'AiGovernance|MCP server blocking depends on MCP servers in the AI Catalog, an experimental feature. It requires GitLab Duo Agent Platform and access to the AI Catalog. Ask an administrator or a group Owner.',
  ),
  experiments_disabled_group: s__(
    'AiGovernance|MCP server blocking depends on MCP servers in the AI Catalog, an experimental feature. Ask an Owner of the top-level group to turn on GitLab Duo experiment and beta features.',
  ),
  experiments_disabled_instance: s__(
    'AiGovernance|MCP server blocking depends on MCP servers in the AI Catalog, an experimental feature. Ask an instance administrator to turn on beta and experimental features.',
  ),
};

export default {
  TABS,
  EmptyAccessSvg,
  MCP_DOCS_PATH,
  i18n: {
    noAccessTitle: s__("AiGovernance|You don't have access to this tab"),
    noAccessDescription: s__(
      'AiGovernance|To view this content, ask an administrator or a group Owner for access.',
    ),
  },
  name: 'GovernanceApp',
  components: {
    GlEmptyState,
    GlTabs,
    GlTab,
    PageHeading,
    AiGovernanceDashboardApp: defineAsyncComponent(
      () =>
        import(
          /* webpackChunkName: 'ai_governance_dashboard_app' */ './dashboard/dashboard_app.vue'
        ),
    ),
    AiToolManagementApp: defineAsyncComponent(
      () =>
        import(
          /* webpackChunkName: 'ai_tool_management_app' */ './ai_tool_management/ai_tool_management_app.vue'
        ),
    ),
    AgentArtifactsApp: defineAsyncComponent(
      () =>
        import(
          /* webpackChunkName: 'agent_artifacts_app' */ 'ee/agent_artifacts/components/agent_artifacts_app.vue'
        ),
    ),
    McpRegistryApp: defineAsyncComponent(
      () =>
        import(/* webpackChunkName: 'mcp_registry_app' */ './mcp_registry/mcp_registry_app.vue'),
    ),
    ConnectedAgentsApp: defineAsyncComponent(
      () =>
        import(
          /* webpackChunkName: 'connected_agents_app' */ './connected_agents/connected_agents_app.vue'
        ),
    ),
  },
  mixins: [glFeatureFlagMixin(), InternalEvents.mixin()],
  inject: {
    permittedTabs: { default: () => [] },
    mcpServersAvailable: { default: true },
    mcpRegistryUnavailableReason: { default: '' },
  },
  data() {
    return {
      activeTabIndex: 0,
    };
  },
  computed: {
    showDashboardTab() {
      return this.glFeatures.aiGovernanceDashboard;
    },
    showConnectedAgentsTab() {
      return Boolean(this.glFeatures.aiGovernanceConnectedAgents);
    },
    gaLayoutEnabled() {
      return Boolean(this.glFeatures.aiGovernanceDashboardGaLayout);
    },
    // In template order, so the index GlTabs reports points at the open tab.
    visibleTabs() {
      return [
        this.showDashboardTab && TABS.DASHBOARD,
        TABS.TOOL_MANAGEMENT,
        TABS.AGENT_ARTIFACTS,
        this.showConnectedAgentsTab && TABS.CONNECTED_AGENTS,
        TABS.MCP_REGISTRY,
      ].filter(Boolean);
    },
    mcpRegistryUnavailableDescription() {
      return (
        MCP_UNAVAILABLE_DESCRIPTIONS[this.mcpRegistryUnavailableReason] ||
        MCP_UNAVAILABLE_DESCRIPTIONS.not_released
      );
    },
    pageHeading() {
      const tab = this.gaLayoutEnabled && this.visibleTabs[this.activeTabIndex];
      if (!tab) return s__('AiGovernance|AI Governance');

      return tab.gaHeading || this.tabTitle(tab);
    },
  },
  methods: {
    isPermitted(tab) {
      return this.permittedTabs.includes(tab.queryParamValue);
    },
    tabTitle(tab) {
      return (this.gaLayoutEnabled && tab.gaTitle) || tab.title;
    },
    // Clicks only, so the tab opened from the URL on load is not counted.
    trackTabClick(tab) {
      this.trackEvent('click_tab_on_ai_governance_page', { label: tab.trackingLabel });
    },
  },
};
</script>

<template>
  <div>
    <page-heading :heading="pageHeading">
      <template #description>
        {{ s__('AiGovernance|Control how your AI-powered features are used.') }}
      </template>
    </page-heading>

    <gl-tabs v-model="activeTabIndex" content-class="gl-pt-0" sync-active-tab-with-query-params>
      <gl-tab
        v-if="showDashboardTab"
        data-testid="dashboard-tab"
        :title="$options.TABS.DASHBOARD.title"
        :query-param-value="$options.TABS.DASHBOARD.queryParamValue"
        lazy
        @click="trackTabClick($options.TABS.DASHBOARD)"
      >
        <ai-governance-dashboard-app v-if="isPermitted($options.TABS.DASHBOARD)" />
        <gl-empty-state
          v-else
          :svg-path="$options.EmptyAccessSvg"
          :title="$options.i18n.noAccessTitle"
          :description="$options.i18n.noAccessDescription"
          data-testid="no-access-empty-state"
        />
      </gl-tab>

      <gl-tab
        data-testid="tool-management-tab"
        :title="tabTitle($options.TABS.TOOL_MANAGEMENT)"
        :query-param-value="$options.TABS.TOOL_MANAGEMENT.queryParamValue"
        lazy
        @click="trackTabClick($options.TABS.TOOL_MANAGEMENT)"
      >
        <ai-tool-management-app v-if="isPermitted($options.TABS.TOOL_MANAGEMENT)" />
        <gl-empty-state
          v-else
          :svg-path="$options.EmptyAccessSvg"
          :title="$options.i18n.noAccessTitle"
          :description="$options.i18n.noAccessDescription"
          data-testid="no-access-empty-state"
        />
      </gl-tab>

      <gl-tab
        data-testid="agent-artifacts-tab"
        :title="tabTitle($options.TABS.AGENT_ARTIFACTS)"
        :query-param-value="$options.TABS.AGENT_ARTIFACTS.queryParamValue"
        lazy
        @click="trackTabClick($options.TABS.AGENT_ARTIFACTS)"
      >
        <agent-artifacts-app v-if="isPermitted($options.TABS.AGENT_ARTIFACTS)" />
        <gl-empty-state
          v-else
          :svg-path="$options.EmptyAccessSvg"
          :title="$options.i18n.noAccessTitle"
          :description="$options.i18n.noAccessDescription"
          data-testid="no-access-empty-state"
        />
      </gl-tab>

      <gl-tab
        v-if="showConnectedAgentsTab"
        data-testid="connected-agents-tab"
        :title="$options.TABS.CONNECTED_AGENTS.title"
        :query-param-value="$options.TABS.CONNECTED_AGENTS.queryParamValue"
        lazy
        @click="trackTabClick($options.TABS.CONNECTED_AGENTS)"
      >
        <connected-agents-app v-if="isPermitted($options.TABS.CONNECTED_AGENTS)" />
        <gl-empty-state
          v-else
          :svg-path="$options.EmptyAccessSvg"
          :title="$options.i18n.noAccessTitle"
          :description="$options.i18n.noAccessDescription"
          data-testid="no-access-empty-state"
        />
      </gl-tab>

      <gl-tab
        data-testid="mcp-registry-tab"
        :title="$options.TABS.MCP_REGISTRY.title"
        :query-param-value="$options.TABS.MCP_REGISTRY.queryParamValue"
        lazy
        @click="trackTabClick($options.TABS.MCP_REGISTRY)"
      >
        <gl-empty-state
          v-if="!mcpServersAvailable"
          :svg-path="$options.EmptyAccessSvg"
          :title="s__('AiGovernance|MCP server blocking is not available')"
          :description="mcpRegistryUnavailableDescription"
          :primary-button-text="__('Learn more')"
          :primary-button-link="$options.MCP_DOCS_PATH"
          data-testid="mcp-registry-unavailable-empty-state"
        />
        <mcp-registry-app v-else-if="isPermitted($options.TABS.MCP_REGISTRY)" />
        <gl-empty-state
          v-else
          :svg-path="$options.EmptyAccessSvg"
          :title="$options.i18n.noAccessTitle"
          :description="$options.i18n.noAccessDescription"
          data-testid="no-access-empty-state"
        />
      </gl-tab>
    </gl-tabs>
  </div>
</template>
