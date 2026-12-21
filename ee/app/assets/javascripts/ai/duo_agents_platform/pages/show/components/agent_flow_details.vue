<script>
import { GlAlert } from '@gitlab/ui';
import { s__ } from '~/locale';
import { fetchPolicies } from '~/lib/graphql';
import DetailLayout from '~/vue_shared/components/detail_layout.vue';
import PanelActionsPortal from '~/vue_shared/components/panel_actions_portal.vue';
import infoToggleStatesQuery from 'ee/ai/graphql/get_ai_panel_info_toggle_states.query.graphql';
import getSessionAlert from 'ee/ai/duo_agents_platform/graphql/queries/get_session_alert.query.graphql';
import {
  AGENT_PLATFORM_STATUS_FAILED,
  SESSION_QUEUED_PROMPTS_STORAGE_KEY,
  SIDE_PANEL_SESSION_QUEUED_PROMPTS_STORAGE_KEY,
} from 'ee/ai/duo_agents_platform/constants';
import { toggleInfoToggle } from 'ee/ai/graphql';
import { hasLinkedItems } from 'ee/ai/duo_agents_platform/utils/linked_items';
import { getSessionProgressItems } from 'ee/ai/duo_agents_platform/utils/session_progress_items';
import { sessionAlertVariables } from 'ee/ai/duo_agents_platform/utils/session_alert';
import DuoChatScrollRegion from 'ee/ai/duo_agentic_chat/components/duo_chat_scroll_region.vue';
import {
  isReadOnlyWebSession,
  isReadOnlyWebSessionAwaitingUser,
  readOnlyWebSessionBannerText,
} from '../../../panel/read_only_sessions';
import NoCreditsBanner from '../../../components/common/no_credits_banner.vue';
import UsageBillingForbiddenBanner from '../../../components/common/usage_billing_forbidden_banner.vue';
import AgentFlowHeader from './agent_flow_header.vue';
import AgentFlowDetailsPanel from './agent_flow_details_panel.vue';
import AgentFlowDetailsOverlay from './agent_flow_details_overlay.vue';
import AgentTodos from './agent_todos.vue';
import AgentActivityLogs from './agent_activity_logs.vue';
import AgentFlowErrorAlert from './agent_flow_error_alert.vue';
import AgentFlowLinkedItems from './agent_flow_linked_items.vue';
import AgentSessionFollowUp from './agent_session_follow_up.vue';
import AgentSessionActions from './agent_session_actions.vue';
import AgentSessionAlert from './agent_session_alert.vue';
import AgentFlowSidePanelLayout from './agent_flow_side_panel_layout.vue';

export default {
  name: 'AgentFlowDetails',
  components: {
    AgentFlowHeader,
    AgentFlowDetailsPanel,
    AgentFlowDetailsOverlay,
    AgentTodos,
    AgentActivityLogs,
    AgentFlowErrorAlert,
    AgentFlowLinkedItems,
    AgentSessionFollowUp,
    AgentSessionActions,
    AgentSessionAlert,
    AgentFlowSidePanelLayout,
    DetailLayout,
    DuoChatScrollRegion,
    NoCreditsBanner,
    PanelActionsPortal,
    UsageBillingForbiddenBanner,
    GlAlert,
  },
  inject: {
    isSidePanelView: { default: false },
    hasPanelHeader: { default: true },
    creditsAvailable: { default: true },
    billingForbidden: { default: false },
  },
  props: {
    isLoading: {
      required: true,
      type: Boolean,
    },
    status: {
      required: true,
      type: String,
    },
    sourceType: {
      required: false,
      type: String,
      default: '',
    },
    humanStatus: {
      required: true,
      type: String,
    },
    agentFlowDefinition: {
      required: true,
      type: String,
    },
    agentName: {
      type: String,
      required: false,
      default: '',
    },
    modelName: {
      type: String,
      required: false,
      default: '',
    },
    modelIdentifier: {
      type: String,
      required: false,
      default: '',
    },
    flowVersion: {
      type: String,
      required: false,
      default: '',
    },
    aiCatalogItemPath: {
      type: String,
      required: false,
      default: '',
    },
    title: {
      required: true,
      type: String,
    },
    duoMessages: {
      type: Array,
      required: true,
    },
    hasOlderMessages: {
      type: Boolean,
      required: false,
      default: false,
    },
    isLoadingOlderMessages: {
      type: Boolean,
      required: false,
      default: false,
    },
    selectedKinds: {
      type: Array,
      required: false,
      default: () => [],
    },
    searchTerm: {
      type: String,
      required: false,
      default: '',
    },
    latestTodoMessage: {
      type: Object,
      required: false,
      default: null,
    },
    allExecutorUrls: {
      type: Array,
      required: false,
      default: () => [],
    },
    createdAt: {
      type: String,
      required: true,
    },
    updatedAt: {
      type: String,
      required: true,
    },
    project: {
      type: Object,
      required: true,
    },
    user: {
      type: Object,
      required: false,
      default: () => ({}),
    },
    workflowId: {
      type: String,
      required: true,
    },
    canUpdateWorkflow: {
      type: Boolean,
      required: true,
    },
    canRestartWorkflow: {
      type: Boolean,
      required: false,
      default: false,
    },
    isRetrying: {
      type: Boolean,
      required: false,
      default: false,
    },
    canSendMessage: {
      type: Boolean,
      required: false,
      default: false,
    },
    isStartingTurn: {
      type: Boolean,
      required: false,
      default: false,
    },
    followUpNotice: {
      type: String,
      required: false,
      default: null,
    },
    sessionUpdateCount: {
      type: Number,
      required: false,
      default: 0,
    },
    restartedAs: {
      type: Object,
      required: false,
      default: null,
    },
    actionErrorMessage: {
      type: String,
      required: false,
      default: '',
    },
    summary: {
      type: String,
      required: false,
      default: '',
    },
    failureCause: {
      type: String,
      required: false,
      default: '',
    },
    workItem: {
      type: Object,
      required: false,
      default: null,
    },
    mergeRequest: {
      type: Object,
      required: false,
      default: null,
    },
    workItemLinks: {
      type: Array,
      required: false,
      default: () => [],
    },
    mergeRequestLinks: {
      type: Array,
      required: false,
      default: () => [],
    },
    noteLinks: {
      type: Array,
      required: false,
      default: () => [],
    },
    pipelineLinks: {
      type: Array,
      required: false,
      default: () => [],
    },
    workflowLinks: {
      type: Array,
      required: false,
      default: () => [],
    },
    triggerSource: {
      type: String,
      required: false,
      default: '',
    },
    flowTrigger: {
      type: Object,
      required: false,
      default: null,
    },
  },
  emits: [
    'cancel-session',
    'retry-session',
    'load-older-messages',
    'kinds-change',
    'search-change',
    'message-sent',
    'dismiss-action-error',
  ],
  apollo: {
    infoToggleStates: {
      query: infoToggleStatesQuery,
      result({ data }) {
        this.infoToggleStates = data?.infoToggleStates ?? {};
      },
    },
    sessionAlert: {
      query: getSessionAlert,
      fetchPolicy: fetchPolicies.CACHE_ONLY,
      returnPartialData: true,
      variables() {
        return sessionAlertVariables(this.workflowId);
      },
      update: (data) => data?.sessionAlert ?? null,
    },
  },
  data() {
    return {
      infoToggleStates: {},
      sessionAlert: null,
      isErrorDismissed: false,
      isDetailsExpanded: true,
    };
  },
  computed: {
    layout() {
      if (this.isSidePanelView) {
        return { is: 'agent-flow-side-panel-layout', attrs: {} };
      }

      return {
        is: 'detail-layout',
        attrs: {
          heading: this.isLoading ? null : this.title,
          loading: this.isLoading,
          showSidebar: this.isDetailsExpanded,
          sidebarLabel: s__('DuoAgentPlatform|Session details'),
          sidebarFirst: true,
          sidebarToggle: this.hasPanelHeader,
        },
      };
    },
    // The side panel scrolls the conversation the way web chat does, so it opens at the
    // newest message and a sent reply stays in view above the pinned reply box.
    contentColumn() {
      if (this.isSidePanelView) {
        return {
          is: 'duo-chat-scroll-region',
          attrs: {
            lastMessage: this.duoMessages.at(-1) ?? null,
            contentClass: '!gl-max-w-none !gl-px-0 gl-flex gl-flex-col gl-gap-5 gl-pt-5',
          },
        };
      }

      return {
        is: 'div',
        attrs: { class: 'gl-flex gl-flex-col gl-gap-5' },
      };
    },
    linkedItemsProps() {
      return {
        workItemLinks: this.workItemLinks,
        mergeRequestLinks: this.mergeRequestLinks,
        noteLinks: this.noteLinks,
        pipelineLinks: this.pipelineLinks,
        workflowLinks: this.workflowLinks,
        triggerSource: this.triggerSource,
        flowTrigger: this.flowTrigger,
        workItem: this.workItem,
        mergeRequest: this.mergeRequest,
      };
    },
    hasActivity() {
      return Boolean(
        this.duoMessages.length ||
        this.hasOlderMessages ||
        this.selectedKinds.length ||
        this.searchTerm ||
        this.hasEmptyStateActivity,
      );
    },
    hasEmptyStateActivity() {
      return (
        getSessionProgressItems({
          createdAt: this.createdAt,
          updatedAt: this.updatedAt,
          status: this.status,
          hasLogs: this.duoMessages.length > 0,
          showCreatedSession: this.isSidePanelView,
        }).length > 0
      );
    },
    hasPlan() {
      return Boolean(this.latestTodoMessage);
    },
    hasLinkedItems() {
      return hasLinkedItems(this.linkedItemsProps);
    },
    activityLogsProps() {
      return {
        isStartingTurn: this.isStartingTurn,
        isLoading: this.isLoading,
        duoMessages: this.duoMessages,
        hasOlderMessages: this.hasOlderMessages,
        isLoadingOlderMessages: this.isLoadingOlderMessages,
        selectedKinds: this.selectedKinds,
        searchTerm: this.searchTerm,
        createdAt: this.createdAt,
        status: this.status,
        sourceType: this.sourceType,
        updatedAt: this.updatedAt,
        user: this.user,
        showCreatedSession: this.isSidePanelView,
      };
    },
    activityLogsListeners() {
      return {
        'load-older-messages': () => this.$emit('load-older-messages'),
        'kinds-change': (kinds) => this.$emit('kinds-change', kinds),
        'search-change': (search) => this.$emit('search-change', search),
      };
    },
    showFollowUp() {
      return this.canSendMessage && !this.isLoading;
    },
    followUpProps() {
      return {
        workflowId: this.workflowId,
        status: this.status,
        sessionUpdateCount: this.sessionUpdateCount,
        // The side panel and the page can show different sessions at once.
        storageKey: this.isSidePanelView
          ? SIDE_PANEL_SESSION_QUEUED_PROMPTS_STORAGE_KEY
          : SESSION_QUEUED_PROMPTS_STORAGE_KEY,
      };
    },
    isPageView() {
      return !this.isSidePanelView;
    },
    isInfoVisible() {
      return this.infoToggleStates[`ai_panel:${this.workflowId}`] ?? false;
    },
    detailsOverlayProps() {
      return {
        isLoading: this.isLoading,
        workflowId: this.workflowId,
        agentFlowDefinition: this.agentFlowDefinition,
        flowVersion: this.flowVersion,
        aiCatalogItemPath: this.aiCatalogItemPath,
        allExecutorUrls: this.allExecutorUrls,
        agentName: this.agentName,
        modelName: this.modelName,
        modelIdentifier: this.modelIdentifier,
        isReadOnlySession: this.isReadOnlySession,
      };
    },
    detailsPanelProps() {
      return {
        isLoading: this.isLoading,
        agentFlowDefinition: this.agentFlowDefinition,
        aiCatalogItemPath: this.aiCatalogItemPath,
        flowVersion: this.flowVersion,
        agentName: this.agentName,
        modelName: this.modelName,
        modelIdentifier: this.modelIdentifier,
        createdAt: this.createdAt,
        project: this.project,
        updatedAt: this.updatedAt,
        allExecutorUrls: this.allExecutorUrls,
        user: this.user,
        sessionId: this.workflowId,
        isReadOnlySession: this.isReadOnlySession,
      };
    },
    headerProps() {
      return {
        isLoading: this.isLoading,
        isSidePanelView: this.isSidePanelView,
        status: this.status,
        sourceType: this.sourceType,
        humanStatus: this.humanStatus,
        createdAt: this.createdAt,
        updatedAt: this.updatedAt,
        project: this.project,
        user: this.user,
        canUpdateWorkflow: this.canUpdateWorkflow,
        canRestartWorkflow: this.canRestartWorkflow,
        canSendMessage: this.canSendMessage,
        isRetrying: this.isRetrying,
        restartedAs: this.restartedAs,
      };
    },
    session() {
      return { sourceType: this.sourceType, status: this.status };
    },
    isReadOnlySession() {
      return isReadOnlyWebSession(this.session);
    },
    showReadOnlyBanner() {
      return isReadOnlyWebSessionAwaitingUser(this.session);
    },
    readOnlyBannerText() {
      return readOnlyWebSessionBannerText(this.session);
    },
    hasDuoMessages() {
      return (
        this.selectedKinds.length > 0 ||
        this.searchTerm.trim().length > 0 ||
        this.duoMessages.length > 0
      );
    },
    todoMessages() {
      return this.latestTodoMessage ? [this.latestTodoMessage] : [];
    },
    sessionFailed() {
      return this.status === AGENT_PLATFORM_STATUS_FAILED;
    },
    isBillingForbidden() {
      return !this.creditsAvailable && this.billingForbidden;
    },
    showErrorAlert() {
      return this.sessionFailed && !this.isErrorDismissed && !this.isBillingForbidden;
    },
    hasAlerts() {
      return (
        Boolean(this.sessionAlert) ||
        this.isBillingForbidden ||
        !this.creditsAvailable ||
        this.showReadOnlyBanner ||
        this.showErrorAlert ||
        Boolean(this.actionErrorMessage)
      );
    },
  },
  methods: {
    dismissError() {
      this.isErrorDismissed = true;
    },
    toggleInfoOverlay() {
      toggleInfoToggle(this.workflowId, 'ai_panel');
    },
    setDetailsExpanded(expanded) {
      this.isDetailsExpanded = expanded;
    },
  },
};
</script>
<template>
  <component :is="layout.is" v-bind="layout.attrs" @toggle-sidebar="setDetailsExpanded">
    <template v-if="isSidePanelView" #before>
      <agent-flow-header
        v-bind="headerProps"
        @retry-session="$emit('retry-session')"
        @cancel-session="$emit('cancel-session')"
      />
    </template>
    <template v-if="isPageView" #actions>
      <component :is="hasPanelHeader ? 'panel-actions-portal' : 'div'">
        <agent-session-actions
          :status="status"
          :can-update-workflow="canUpdateWorkflow"
          :can-restart-workflow="canRestartWorkflow"
          :has-project="Boolean(project.id)"
          :is-retrying="isRetrying"
          :read-only="isReadOnlySession"
          @cancel-session="$emit('cancel-session')"
          @retry-session="$emit('retry-session')"
        />
      </component>
    </template>
    <template v-if="isPageView && !isLoading" #description>
      <agent-flow-header v-bind="headerProps" />
    </template>
    <template v-if="hasAlerts" #alerts>
      <agent-session-alert v-if="sessionAlert" :workflow-id="workflowId" :alert="sessionAlert" />
      <usage-billing-forbidden-banner v-if="isBillingForbidden" />
      <no-credits-banner v-else-if="!creditsAvailable" />
      <gl-alert
        v-if="showReadOnlyBanner"
        :title="s__('DuoAgentPlatform|Read-only on the web')"
        :dismissible="false"
        variant="info"
        :class="{ 'gl-mx-[--container-padding-x] gl-mt-3': isSidePanelView }"
        data-testid="read-only-session-banner"
      >
        {{ readOnlyBannerText }}
      </gl-alert>
      <agent-flow-error-alert
        v-if="showErrorAlert"
        :has-messages="hasDuoMessages"
        :error-summary="summary"
        :failure-cause="failureCause"
        @dismiss="dismissError"
      />
      <gl-alert
        v-if="actionErrorMessage"
        :class="{ 'gl-mx-[--container-padding-x] gl-mt-3': isSidePanelView }"
        variant="danger"
        data-testid="session-action-error-alert"
        @dismiss="$emit('dismiss-action-error')"
      >
        {{ actionErrorMessage }}
      </gl-alert>
    </template>
    <template v-if="isSidePanelView || hasPlan" #default>
      <!-- The scroll region renders its content in a transition group, so every child needs
           a key and an element root. -->
      <component :is="contentColumn.is" v-bind="contentColumn.attrs">
        <div key="overview" class="gl-flex gl-flex-col gl-gap-5">
          <agent-todos
            :duo-messages="todoMessages"
            :status="status"
            :is-side-panel-view="isSidePanelView"
          />
          <agent-flow-linked-items v-if="isSidePanelView" v-bind="linkedItemsProps" />
        </div>
        <template v-if="isSidePanelView">
          <agent-activity-logs
            key="activity"
            v-bind="activityLogsProps"
            v-on="activityLogsListeners"
          />
          <p
            v-if="!showFollowUp && followUpNotice && !isLoading"
            key="follow-up-notice"
            class="gl-mb-5 gl-text-subtle"
            data-testid="follow-up-notice"
          >
            {{ followUpNotice }}
          </p>
        </template>
      </component>
    </template>
    <template v-if="isPageView && hasLinkedItems" #widgets>
      <agent-flow-linked-items v-bind="linkedItemsProps" />
    </template>
    <template v-if="isPageView" #activity>
      <div class="gl-flex gl-flex-col gl-gap-5">
        <h2
          v-if="hasActivity"
          class="gl-m-0 gl-text-size-h1 gl-leading-24"
          data-testid="activity-heading"
        >
          {{ __('Activity') }}
        </h2>
        <agent-activity-logs
          class="gl-overflow-auto"
          v-bind="activityLogsProps"
          v-on="activityLogsListeners"
        />
        <agent-session-follow-up
          v-if="showFollowUp"
          class="gl-sticky gl-bottom-0 gl-z-2 gl-bg-default gl-pb-5 gl-pt-3"
          v-bind="followUpProps"
          @sent="$emit('message-sent', $event)"
        />
        <p
          v-else-if="followUpNotice && !isLoading"
          class="gl-mb-5 gl-text-subtle"
          data-testid="follow-up-notice"
        >
          {{ followUpNotice }}
        </p>
      </div>
    </template>
    <template v-if="isPageView" #sidebar>
      <agent-flow-details-panel data-testid="session-details-rail" v-bind="detailsPanelProps" />
    </template>
    <template v-if="isSidePanelView" #footer>
      <div class="gl-relative gl-z-2 gl-shrink-0 gl-bg-default" data-testid="side-panel-footer">
        <agent-session-follow-up
          v-if="showFollowUp"
          class="gl-border-t gl-px-[--container-padding-x] gl-pt-3"
          v-bind="followUpProps"
          @sent="$emit('message-sent', $event)"
        />
        <agent-flow-details-overlay
          :visible="isInfoVisible"
          v-bind="detailsOverlayProps"
          @toggle="toggleInfoOverlay"
        />
      </div>
    </template>
  </component>
</template>
