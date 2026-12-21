<script>
import { isEqual, throttle } from 'lodash-es';
import { VARIANT_DANGER, VARIANT_SUCCESS, VARIANT_WARNING } from '~/alert';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { s__ } from '~/locale';
import { TYPENAME_AI_DUO_WORKFLOW } from '~/graphql_shared/constants';
import { convertToGraphQLId, getIdFromGraphQLId } from '~/graphql_shared/utils';
import { fetchPolicies } from '~/lib/graphql';
import { isCurrentUser } from '~/lib/utils/common_utils';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import { getAgentFlow } from 'ee/ai/duo_agents_platform/graphql/queries/get_agent_flow.query.graphql';
import getAgentFlowMessages from 'ee/ai/duo_agents_platform/graphql/queries/get_agent_flow_messages.query.graphql';
import getAgentFlowLinkedItems from 'ee/ai/duo_agents_platform/graphql/queries/get_agent_flow_linked_items.query.graphql';
import workflowStatusUpdatedSubscription from 'ee/ai/graphql/workflow_status_updated.subscription.graphql';
import { DUO_AGENTIC_CHAT_PENDING_USER_MESSAGE_ID } from 'ee/ai/constants';
import {
  AGENT_PLATFORM_STATUS_IDLE,
  DUO_AGENT_PLATFORM_EVENT_REFETCH_THROTTLE,
  IDE_SOURCE_TYPE,
  INTERACTIVE_CLI_SOURCE_TYPES,
  DUO_AGENT_PLATFORM_MESSAGES_PAGE_SIZE,
  DUO_AGENT_PLATFORM_POLLING_INTERVAL,
  DUO_AGENT_PLATFORM_SUBSCRIBED_POLLING_INTERVAL,
  WORKFLOW_AWAITING_INPUT_STATUSES,
  WORKFLOW_TERMINAL_STATUSES,
  STALE_ROUTE_ERROR_CODES,
  SIDE_PANEL_ROUTE_CONTEXT,
} from 'ee/ai/duo_agents_platform/constants';
import { clearRouteState, getStorageKey } from 'ee/ai/duo_agents_platform/utils/navigation_state';
import { safeRouterPush } from 'ee/ai/duo_agents_platform/utils/router_utils';
import { AGENTS_PLATFORM_SHOW_ROUTE } from 'ee/ai/duo_agents_platform/router/constants';
import {
  formatAgentDefinition,
  formatAgentFlowTitle,
  formatAgentStatus,
  getAgentFlowQueryVariables,
  getFailureCause,
  getMessageKindsFromQuery,
  getMessageSearchFromQuery,
  withMessageKindsQuery,
  withMessageSearchQuery,
} from 'ee/ai/duo_agents_platform/utils';
import { cancelSession } from 'ee/ai/duo_agents_platform/utils/cancel_session';
import {
  OLDER_MESSAGES_ALERT_KEY,
  dismissSessionAlert,
  writeSessionAlert,
} from 'ee/ai/duo_agents_platform/utils/session_alert';
import { restartWorkflow } from 'ee/rest_api';
import { setAgentSessionStatus, setPanelTitle } from 'ee/ai/graphql';
import AgentFlowDetails from './components/agent_flow_details.vue';
import AgentFlowCancelationModal from './components/agent_flow_cancelation_modal.vue';

const createPollTracking = () => ({
  lastFetchedAt: { agentFlow: null, linkedItems: null },
  pollSchedule: { agentFlow: null, linkedItems: null },
  hasMissedHiddenEvent: false,
});

export default {
  name: 'DuoAgentsPlatformShow',
  components: {
    AgentFlowDetails,
    AgentFlowCancelationModal,
  },
  mixins: [glFeatureFlagsMixin()],
  inject: {
    isFlyout: { default: false },
    isSidePanelView: { default: false },
  },
  provide() {
    return {
      lastExecutorLogUrl: () => this.agentFlow?.lastExecutorLogsUrl || '',
    };
  },
  data() {
    return {
      agentFlow: null,
      linkedItems: null,
      showCancelConfirmation: false,
      isCancelling: false,
      isRetrying: false,
      actionErrorMessage: '',
      canPoll: true,
      newestMessageEdges: [],
      newestMessagesPageInfo: null,
      olderMessages: [],
      olderMessagesPageInfo: null,
      olderMessagesVersion: 0,
      isLoadingOlderMessages: false,
      isRefetchingFilters: false,
      eventsSubscriptionFailed: false,
      sessionUpdateCount: 0,
      // The server allows a message only while the session rests, but the input stays for the turns
      // that follow. Stopgap until the server says so: https://gitlab.com/gitlab-org/gitlab/-/work_items/634245
      takesFollowUps: false,
      // A follow-up the server took that the conversation doesn't show yet: a CI turn
      // writes it only once its job starts.
      pendingReply: null,
    };
  },
  apollo: {
    $subscribe: {
      // A notification only: the session query owns the data, and polling stays the fallback.
      // eslint-disable-next-line @gitlab/vue-no-undef-apollo-properties -- a notification only, never read; declaring it in data() trips vue/no-unused-properties
      agentFlowEvents: {
        query: workflowStatusUpdatedSubscription,
        fetchPolicy: fetchPolicies.NO_CACHE,
        // Fires on the first confirm and on every reconnect, recovering events sent before either.
        context() {
          return { onSubscriptionConfirmed: () => this.refetchAgentFlow() };
        },
        variables() {
          return {
            workflowId: convertToGraphQLId(TYPENAME_AI_DUO_WORKFLOW, this.$route.params.id),
          };
        },
        skip() {
          return !this.isSubscribedToEvents;
        },
        result() {
          this.refetchAgentFlow();
        },
        error(error) {
          this.eventsSubscriptionFailed = true;
          Sentry.captureException(error);
        },
      },
    },
    agentFlow: {
      query: getAgentFlow,
      pollInterval: DUO_AGENT_PLATFORM_POLLING_INTERVAL,
      variables() {
        return getAgentFlowQueryVariables(this.$route.params.id, {
          kinds: this.messageKinds,
          search: this.messageSearch,
        });
      },
      context: {
        featureCategory: 'duo_agent_platform',
      },
      update(data) {
        return data?.duoWorkflowWorkflows?.edges?.[0]?.node || {};
      },
      result() {
        const now = Date.now();
        this.lastFetchedAt.agentFlow = now;
        const isFirstResultForFilters = this.isRefetchingFilters;
        this.syncOlderMessages();
        // New filters give the query a new observer, which starts at the static pollInterval.
        if (isFirstResultForFilters) this.restartAgentFlowPolling();
        this.trackFollowUps();
        this.settlePendingReply();
        this.sessionUpdateCount += 1;

        if (this.isSidePanelView) {
          setAgentSessionStatus(this.agentFlow?.status);
          setPanelTitle(
            formatAgentFlowTitle(this.agentFlow?.title, this.agentFlow?.workflowDefinition),
          );
        }

        if (WORKFLOW_TERMINAL_STATUSES.includes(this.agentFlow?.status)) {
          this.stopPolling();
        } else if (!document.hidden && this.canPoll && !this.pollSchedule.agentFlow) {
          this.pollSchedule.agentFlow = {
            startedAt: now,
            interval: this.agentFlowPollInterval,
          };
        }
      },
      error(err) {
        const hasStaleRouteError = (err?.graphQLErrors || []).some((e) =>
          STALE_ROUTE_ERROR_CODES.includes(e?.extensions?.code),
        );

        if (hasStaleRouteError) {
          this.stopPolling();

          if (this.isSidePanelView) {
            clearRouteState(getStorageKey(SIDE_PANEL_ROUTE_CONTEXT));
          }
        }

        this.showAlert({
          message:
            err?.message ||
            s__('DuoAgentsPlatform|Something went wrong while fetching Agent Flows'),
          captureError: true,
        });
      },
    },
    linkedItems: {
      query: getAgentFlowLinkedItems,
      pollInterval: DUO_AGENT_PLATFORM_POLLING_INTERVAL,
      variables() {
        return {
          workflowId: convertToGraphQLId(TYPENAME_AI_DUO_WORKFLOW, this.$route.params.id),
        };
      },
      context: {
        featureCategory: 'duo_agent_platform',
      },
      update(data) {
        return data?.duoWorkflowWorkflows?.edges?.[0]?.node || {};
      },
      result() {
        const now = Date.now();
        this.lastFetchedAt.linkedItems = now;
        if (!this.canPoll) {
          this.pollSchedule.linkedItems = null;
          this.$apollo.queries.linkedItems.stopPolling();
        } else if (!document.hidden && !this.pollSchedule.linkedItems) {
          this.pollSchedule.linkedItems = {
            startedAt: now,
            interval: DUO_AGENT_PLATFORM_POLLING_INTERVAL,
          };
        }
      },
      error(err) {
        Sentry.captureException(err);
      },
    },
  },
  computed: {
    selectedKinds() {
      if (!this.glFeatures.sessionDetailsEnhancements) return [];

      return getMessageKindsFromQuery(this.$route.query);
    },
    messageKinds() {
      return this.selectedKinds.length ? this.selectedKinds : null;
    },
    // The server serves the subscription to the session's owner only.
    isSubscribedToEvents() {
      return this.canPoll && !this.eventsSubscriptionFailed && this.isOwnSession;
    },
    agentFlowPollInterval() {
      return this.isSubscribedToEvents
        ? DUO_AGENT_PLATFORM_SUBSCRIBED_POLLING_INTERVAL
        : DUO_AGENT_PLATFORM_POLLING_INTERVAL;
    },
    isOwnSession() {
      const loadedId = getIdFromGraphQLId(this.agentFlow?.id);
      if (String(loadedId) !== String(this.$route.params.id)) return false;

      return isCurrentUser(getIdFromGraphQLId(this.agentFlow?.user?.id));
    },
    searchTerm() {
      if (!this.glFeatures.sessionDetailsEnhancements) return '';

      return getMessageSearchFromQuery(this.$route.query);
    },
    messageSearch() {
      const term = this.searchTerm.trim();
      return term || null;
    },
    newestMessages() {
      return this.newestMessageEdges.map(({ node }) => node);
    },
    duoMessages() {
      const messages = [...this.olderMessages, ...this.newestMessages];
      if (!this.pendingReply) return messages;

      return [...messages, this.pendingReply.message];
    },
    canSendMessage() {
      return Boolean(
        this.takesFollowUps &&
        !WORKFLOW_TERMINAL_STATUSES.includes(this.agentFlow?.status) &&
        // A session waiting on a decision shows the approval UI instead.
        !WORKFLOW_AWAITING_INPUT_STATUSES.includes(this.agentFlow?.status),
      );
    },
    // The server took a follow-up, but the session rests until its CI job starts.
    isStartingTurn() {
      return Boolean(
        this.pendingReply &&
        !this.pendingReply.sawTurn &&
        this.agentFlow?.status === AGENT_PLATFORM_STATUS_IDLE,
      );
    },
    // Duo CLI and IDE sessions get their read-only notice from
    // https://gitlab.com/gitlab-org/gitlab/-/work_items/629604.
    followUpNotice() {
      const status = this.agentFlow?.status;
      if (
        !status ||
        this.isOwnSession ||
        [...INTERACTIVE_CLI_SOURCE_TYPES, IDE_SOURCE_TYPE].includes(this.agentFlow?.sourceType)
      ) {
        return null;
      }

      // Only sessions that take follow-ups rest at idle.
      return status === AGENT_PLATFORM_STATUS_IDLE
        ? s__('DuoAgentPlatform|Only the person who started this session can reply.')
        : null;
    },
    hasOlderMessages() {
      const pageInfo = this.olderMessagesPageInfo || this.newestMessagesPageInfo;

      return Boolean(pageInfo?.hasPreviousPage);
    },
    isLoading() {
      const loadedId = getIdFromGraphQLId(this.agentFlow?.id);
      return (
        this.$apollo.queries.agentFlow.loading && String(loadedId) !== String(this.$route.params.id)
      );
    },
    agentFlowDetailsProps() {
      return {
        isLoading: this.isLoading,
        status: this.agentFlow?.status || '',
        sourceType: this.agentFlow?.sourceType || '',
        humanStatus: formatAgentStatus(this.agentFlow?.humanStatus),
        title: formatAgentFlowTitle(this.agentFlow?.title, this.agentFlow?.workflowDefinition),
        agentFlowDefinition:
          this.agentFlow?.aiCatalogItem?.name ||
          formatAgentDefinition(this.agentFlow?.workflowDefinition),
        agentName: this.agentFlow?.agentName || '',
        modelName: this.agentFlow?.modelMetadataName || '',
        modelIdentifier: this.agentFlow?.modelMetadataIdentifier || '',
        flowVersion: this.agentFlow?.flowMetadataVersion || '',
        aiCatalogItemPath: this.agentFlow?.aiCatalogItem?.webPath || '',
        duoMessages: this.duoMessages,
        hasOlderMessages: this.hasOlderMessages,
        isLoadingOlderMessages: this.isLoadingOlderMessages,
        selectedKinds: this.selectedKinds,
        searchTerm: this.searchTerm,
        latestTodoMessage: this.agentFlow?.latestCheckpoint?.latestTodoDuoMessage || null,
        allExecutorUrls: this.agentFlow?.allExecutorLogsUrls || [],
        createdAt: this.agentFlow?.createdAt || '',
        updatedAt: this.agentFlow?.updatedAt || '',
        project: this.agentFlow?.project || {},
        user: this.agentFlow?.user || {},
        workflowId: this.$route.params.id?.toString() || '',
        canUpdateWorkflow: this.agentFlow?.userPermissions?.updateDuoWorkflow || false,
        canResumeWorkflow: this.agentFlow?.userPermissions?.resumeDuoWorkflow || false,
        canRestartWorkflow: this.agentFlow?.userPermissions?.restartDuoWorkflow || false,
        isRetrying: this.isRetrying,
        restartedAs: this.agentFlow?.restartedAs ?? null,
        actionErrorMessage: this.actionErrorMessage,
        summary: this.agentFlow?.summary || '',
        failureCause: getFailureCause(this.agentFlow) || '',
        workItem: this.agentFlow?.workItem ?? null,
        mergeRequest: this.agentFlow?.mergeRequest ?? null,
        workItemLinks: this.linkedItems?.workItemLinks?.nodes || [],
        mergeRequestLinks: this.linkedItems?.mergeRequestLinks?.nodes || [],
        noteLinks: this.linkedItems?.noteLinks?.nodes || [],
        pipelineLinks: this.linkedItems?.pipelineLinks?.nodes || [],
        workflowLinks: this.linkedItems?.workflowLinks?.nodes || [],
        triggerSource: this.agentFlow?.triggerSource || '',
        flowTrigger: this.agentFlow?.flowTrigger ?? null,
        canSendMessage: this.canSendMessage,
        followUpNotice: this.followUpNotice,
        isStartingTurn: this.isStartingTurn,
        sessionUpdateCount: this.sessionUpdateCount,
      };
    },
  },
  watch: {
    // Linked items keep the shorter poll: session events don't refresh them.
    agentFlowPollInterval() {
      this.restartAgentFlowPolling();
    },
    '$route.params.id': function resetSession(id, previousId) {
      this.dismissOlderMessagesAlert(previousId);
      this.clearResumeTimers();
      Object.assign(this, createPollTracking());
      this.resetOlderMessages();
      this.actionErrorMessage = '';
      this.newestMessageEdges = [];
      this.newestMessagesPageInfo = null;
      this.isRefetchingFilters = false;
      this.canPoll = true;
      this.eventsSubscriptionFailed = false;
      this.refetchAgentFlow.cancel();
      this.takesFollowUps = false;
      this.pendingReply = null;

      if (document.hidden) {
        this.$nextTick(this.onVisibilityChange);
      }
    },
    selectedKinds(kinds, previousKinds) {
      if (isEqual(kinds, previousKinds)) return;

      this.restartMessageSequence();
    },
    messageSearch(search, previousSearch) {
      if (search === previousSearch) return;

      this.restartMessageSequence();
    },
  },
  beforeCreate() {
    Object.assign(this, createPollTracking());
    this.resumeTimers = { agentFlow: null, linkedItems: null };
  },
  created() {
    // A hidden tab makes no session requests: the page refetches once it's visible again.
    this.refetchAgentFlow = throttle(() => {
      if (!this.canPoll) return;
      if (document.hidden) {
        this.hasMissedHiddenEvent = true;
        return;
      }

      this.hasMissedHiddenEvent = false;
      this.refetchQuery('agentFlow')
        // An event can change nothing the page reads (a CI job ended), and then `result`
        // doesn't run. It is still the moment a follow-up the server turned down may go.
        .then(() => {
          this.sessionUpdateCount += 1;
        })
        .catch(() => {});
    }, DUO_AGENT_PLATFORM_EVENT_REFETCH_THROTTLE);
  },
  mounted() {
    document.addEventListener('visibilitychange', this.onVisibilityChange);
    if (document.hidden) this.onVisibilityChange();
  },
  beforeUnmount() {
    document.removeEventListener('visibilitychange', this.onVisibilityChange);
    this.clearResumeTimers();
    this.refetchAgentFlow.cancel();
    this.olderMessagesVersion += 1;
    // By now the route can already point at the next session (the Sessions drawer).
    if (this.agentFlow) this.dismissOlderMessagesAlert(getIdFromGraphQLId(this.agentFlow.id));

    // Clear the panel title/subtitle/status reactive vars so the next mount
    // (e.g. returning to this route for the same workflow) is guaranteed to
    // produce a value change in `result()` and re-emit through Apollo. Without
    // this, Apollo's `makeVar` skips notifying subscribers when the new value
    // matches the previous one, leaving the panel header stuck in its
    // loading state.
    if (this.isSidePanelView) {
      setAgentSessionStatus(null);
      setPanelTitle(null);
    }
  },
  methods: {
    refetchQuery(key) {
      this.lastFetchedAt[key] = Date.now();
      return this.$apollo.queries[key].refetch();
    },
    clearResumeTimer(key) {
      if (this.resumeTimers[key] !== null) {
        clearTimeout(this.resumeTimers[key]);
        this.resumeTimers[key] = null;
      }
    },
    clearResumeTimers() {
      this.clearResumeTimer('agentFlow');
      this.clearResumeTimer('linkedItems');
    },
    recordCompletedPolls(key, now = Date.now()) {
      const schedule = this.pollSchedule[key];
      if (!schedule) return;

      const completedTicks = Math.floor((now - schedule.startedAt) / schedule.interval);
      if (completedTicks > 0) {
        const lastPollAt = schedule.startedAt + completedTicks * schedule.interval;
        this.lastFetchedAt[key] = Math.max(this.lastFetchedAt[key] ?? 0, lastPollAt);
      }
    },
    startQueryPolling(key, interval) {
      const query = this.$apollo.queries[key];
      if (!query) return;

      const now = Date.now();
      this.recordCompletedPolls(key, now);
      this.pollSchedule[key] = { startedAt: now, interval };
      query.startPolling(interval);
    },
    pausePolling() {
      this.clearResumeTimers();
      const now = Date.now();
      this.recordCompletedPolls('agentFlow', now);
      this.recordCompletedPolls('linkedItems', now);
      this.pollSchedule.agentFlow = null;
      this.pollSchedule.linkedItems = null;
      // Smart queries are created one at a time, so a cached terminal
      // agentFlow result can run before linkedItems exists.
      this.$apollo.queries.agentFlow?.stopPolling();
      this.$apollo.queries.linkedItems?.stopPolling();
    },
    stopPolling() {
      this.canPoll = false;
      this.hasMissedHiddenEvent = false;
      this.pausePolling();
    },
    restartAgentFlowPolling() {
      if (!this.canPoll || document.hidden) return;

      this.clearResumeTimer('agentFlow');
      this.startQueryPolling('agentFlow', this.agentFlowPollInterval);
    },
    resumeQueryPolling(key, interval, { forceRefetch = false } = {}) {
      const query = this.$apollo.queries[key];
      if (!query) return;

      this.clearResumeTimer(key);

      const now = Date.now();
      this.recordCompletedPolls(key, now);

      const lastFetchedAt = this.lastFetchedAt[key];
      const elapsed = lastFetchedAt === null ? Infinity : now - lastFetchedAt;

      if (!forceRefetch && elapsed < interval) {
        const remaining = Math.max(0, interval - elapsed);
        this.resumeTimers[key] = setTimeout(() => {
          this.resumeTimers[key] = null;
          if (!this.canPoll || document.hidden) return;

          this.refetchQuery(key).catch(() => {});
          this.startQueryPolling(key, interval);
        }, remaining);
        return;
      }

      this.refetchQuery(key).catch(() => {});
      this.startQueryPolling(key, interval);
    },
    onVisibilityChange() {
      if (document.hidden) {
        this.pausePolling();
        return;
      }

      if (!this.canPoll) return;

      const shouldRecoverMissedEvent = this.hasMissedHiddenEvent;
      this.hasMissedHiddenEvent = false;

      this.resumeQueryPolling('agentFlow', this.agentFlowPollInterval, {
        forceRefetch: shouldRecoverMissedEvent,
      });
      this.resumeQueryPolling('linkedItems', DUO_AGENT_PLATFORM_POLLING_INTERVAL);
    },
    syncOlderMessages() {
      if (String(getIdFromGraphQLId(this.agentFlow?.id)) !== String(this.$route.params.id)) return;

      const { edges = [], pageInfo = null } = this.agentFlow?.latestCheckpoint?.messages || {};

      // First result after a filter change starts a new sequence; diffing it against the old page would pull filtered-out messages into olderMessages.
      if (this.isRefetchingFilters) {
        this.isRefetchingFilters = false;
        this.newestMessageEdges = edges;
        this.newestMessagesPageInfo = pageInfo;
        return;
      }

      const shift = this.newestMessageEdges.findIndex(({ cursor }) => cursor === edges[0]?.cursor);

      if (shift === -1 && (this.olderMessages.length || this.isLoadingOlderMessages)) {
        this.resetOlderMessages();
      } else if (shift > 0) {
        this.olderMessages = [
          ...this.olderMessages,
          ...this.newestMessageEdges.slice(0, shift).map(({ node }) => node),
        ];

        this.olderMessagesPageInfo ??= {
          hasPreviousPage: Boolean(this.newestMessagesPageInfo?.hasPreviousPage),
          startCursor: this.newestMessageEdges[0].cursor,
        };
      }

      this.newestMessageEdges = edges;
      this.newestMessagesPageInfo = pageInfo;
    },
    trackFollowUps() {
      if (String(getIdFromGraphQLId(this.agentFlow?.id)) !== String(this.$route.params.id)) return;

      if (
        this.agentFlow?.status === AGENT_PLATFORM_STATUS_IDLE &&
        this.agentFlow?.userPermissions?.sendDuoWorkflowMessage
      ) {
        this.takesFollowUps = true;
      }
    },
    onMessageSent(text) {
      this.pendingReply = {
        afterCursor: this.newestMessageEdges.at(-1)?.cursor ?? null,
        sawTurn: false,
        message: {
          // The same pending id as web chat's sent prompt, so the scroll region pins it.
          requestId: DUO_AGENTIC_CHAT_PENDING_USER_MESSAGE_ID,
          content: text,
          correlationId: null,
          role: 'user',
          messageType: 'user',
          messageSubType: null,
          componentName: null,
          subsessionId: null,
          status: 'success',
          timestamp: new Date().toISOString(),
          toolInfo: null,
        },
      };

      this.refetchQuery('agentFlow').catch(() => {});
    },
    // Drops the local copy once the conversation has the reply, or the turn it started
    // is over (also when the conversation is filtered so it can't show it).
    settlePendingReply() {
      if (!this.pendingReply) return;

      const status = this.agentFlow?.status;
      if (WORKFLOW_TERMINAL_STATUSES.includes(status)) {
        this.pendingReply = null;
        return;
      }

      if (status !== AGENT_PLATFORM_STATUS_IDLE) {
        this.pendingReply.sawTurn = true;
      } else if (this.pendingReply.sawTurn) {
        this.pendingReply = null;
        return;
      }

      const { afterCursor } = this.pendingReply;
      const start = this.newestMessageEdges.findIndex(({ cursor }) => cursor === afterCursor);
      // The page of newest messages moved past the reply.
      if (afterCursor && start === -1) {
        this.pendingReply = null;
        return;
      }

      const hasReply = this.newestMessageEdges
        .slice(start + 1)
        .some(({ node }) => node.messageType === 'user');

      if (hasReply) this.pendingReply = null;
    },
    setMessageKinds(kinds) {
      if (isEqual(kinds, this.selectedKinds)) return;

      this.$router.replace({ query: withMessageKindsQuery(this.$route.query, kinds) });
    },
    setMessageSearch(term) {
      const query = withMessageSearchQuery(this.$route.query, term);
      if ((query.search ?? '') === (this.$route.query.search ?? '')) return;

      this.$router.replace({ query });
    },
    restartMessageSequence() {
      this.isRefetchingFilters = true;
      this.resetOlderMessages();
    },
    resetOlderMessages() {
      this.olderMessages = [];
      this.olderMessagesPageInfo = null;
      this.olderMessagesVersion += 1;
      this.isLoadingOlderMessages = false;
      this.dismissOlderMessagesAlert();
    },
    async loadOlderMessages() {
      const before = this.olderMessagesPageInfo?.startCursor || this.newestMessageEdges[0]?.cursor;
      if (!before || this.isLoadingOlderMessages || this.isRefetchingFilters) return;

      const version = this.olderMessagesVersion;
      this.isLoadingOlderMessages = true;
      this.dismissOlderMessagesAlert();

      try {
        const { data } = await this.$apollo.query({
          query: getAgentFlowMessages,
          variables: {
            workflowId: convertToGraphQLId(TYPENAME_AI_DUO_WORKFLOW, this.$route.params.id),
            before,
            pageSize: DUO_AGENT_PLATFORM_MESSAGES_PAGE_SIZE,
            kinds: this.messageKinds,
            search: this.messageSearch,
          },
          fetchPolicy: fetchPolicies.NO_CACHE,
          context: { featureCategory: 'duo_agent_platform' },
        });

        if (version !== this.olderMessagesVersion) return;

        const messages = data?.duoWorkflowWorkflows?.edges?.[0]?.node?.latestCheckpoint?.messages;
        this.olderMessages = [...(messages?.nodes || []), ...this.olderMessages];
        this.olderMessagesPageInfo = messages?.pageInfo || { hasPreviousPage: false };
        this.$el.ariaNotify(s__('DuoAgentPlatform|Earlier messages loaded.'));
      } catch (error) {
        if (version !== this.olderMessagesVersion) return;

        this.showAlert({
          message: s__('DuoAgentPlatform|Failed to load earlier messages. Please try again.'),
          captureError: true,
          error,
          key: OLDER_MESSAGES_ALERT_KEY,
        });
      } finally {
        if (version === this.olderMessagesVersion) this.isLoadingOlderMessages = false;
      }
    },
    setActionError(workflowId, message) {
      // We drop errors for a session the user has already left.
      if (workflowId !== this.$route.params.id) return;

      this.actionErrorMessage = message;
    },
    showAlert({
      message,
      variant = VARIANT_DANGER,
      captureError = false,
      error,
      key = null,
      workflowId = this.$route.params.id,
    }) {
      if (captureError && error) Sentry.captureException(error);

      writeSessionAlert(this.$apollo.provider.defaultClient, workflowId, { message, variant, key });
    },
    dismissOlderMessagesAlert(workflowId = this.$route.params.id) {
      dismissSessionAlert(this.$apollo.provider.defaultClient, workflowId, {
        key: OLDER_MESSAGES_ALERT_KEY,
      });
    },
    async confirmCancelSession() {
      this.isCancelling = true;
      this.showCancelConfirmation = false;
      this.actionErrorMessage = '';
      const workflowId = this.$route.params.id;

      const canceled = await cancelSession(workflowId, {
        onError: (message) => this.setActionError(workflowId, message),
        showAlert: (alert) => this.showAlert({ ...alert, workflowId }),
      });

      this.isCancelling = false;

      if (!canceled) return;

      await this.refetchQuery('agentFlow').catch(() => {});
    },
    clearRestartedAs() {
      const { cache } = this.$apollo.provider.defaultClient;

      cache.evict({
        id: cache.identify(this.agentFlow),
        fieldName: 'restartedAs',
        broadcast: false,
      });
    },
    async retrySession() {
      this.isRetrying = true;
      this.actionErrorMessage = '';
      const workflowId = this.$route.params.id;

      let newWorkflowId;

      try {
        const { data } = await restartWorkflow(workflowId);

        newWorkflowId = data.id;
      } catch (error) {
        this.isRetrying = false;
        this.setActionError(
          workflowId,
          error.response?.data?.message ||
            s__('DuoAgentPlatform|Failed to retry session. Please try again.'),
        );
        Sentry.captureException(error);

        return;
      }

      this.showAlert({
        message: s__('DuoAgentPlatform|Session has been restarted successfully.'),
        variant: VARIANT_SUCCESS,
        workflowId: newWorkflowId,
      });
      this.clearRestartedAs();

      try {
        await safeRouterPush(
          this.$router,
          { name: AGENTS_PLATFORM_SHOW_ROUTE, params: { id: String(newWorkflowId) } },
          { component: 'DuoAgentsPlatformShow' },
        );
      } catch {
        dismissSessionAlert(this.$apollo.provider.defaultClient, newWorkflowId);
        this.showAlert({
          message: s__(
            'DuoAgentPlatform|Session restarted, but the new session could not be opened.',
          ),
          variant: VARIANT_WARNING,
        });
      } finally {
        this.isRetrying = false;
      }
    },
  },
};
</script>
<template>
  <div>
    <agent-flow-details
      :class="isFlyout ? 'gl-mx-3' : ''"
      v-bind="agentFlowDetailsProps"
      @cancel-session="showCancelConfirmation = true"
      @retry-session="retrySession"
      @load-older-messages="loadOlderMessages"
      @kinds-change="setMessageKinds"
      @message-sent="onMessageSent"
      @search-change="setMessageSearch"
      @dismiss-action-error="actionErrorMessage = ''"
    />

    <agent-flow-cancelation-modal
      :visible="showCancelConfirmation"
      :loading="isCancelling"
      :can-reply="canSendMessage"
      @hide="showCancelConfirmation = false"
      @confirm="confirmCancelSession"
    />
  </div>
</template>
