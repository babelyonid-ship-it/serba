<script>
import { GlButton, GlIcon, GlLink, GlLoadingIcon } from '@gitlab/ui';
import { createAlert } from '~/alert';
import { getIdFromGraphQLId, setupQueryPollingByVisibility } from '~/graphql_shared/utils';
import { helpPagePath } from '~/helpers/help_page_helper';
import { fetchPolicies } from '~/lib/graphql';
import { __, createListFormat, n__, s__, sprintf } from '~/locale';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import {
  AGENT_SESSION_AWAITING_INPUT_LABEL,
  WORKFLOW_AWAITING_INPUT_STATUSES,
} from 'ee/ai/duo_agents_platform/constants';
import { projectAutomateAgentSessionPath } from 'ee/lib/utils/path_helpers/project';
import { MIGRATION_RUN_STATE_RUNNING, MIGRATION_START_ERROR_MESSAGES } from '../../constants';
import { nextPollInterval } from '../../utils';

// A session is recorded right after the run finishes, so the waiting row and the poll stay a short while.
export const WAITING_SESSION_MS = 30000;

const FAILED_WORKFLOW_STATUSES = ['FAILED', 'STOPPED'];
// A continuable session rests in IDLE after its turn instead of ending.
const ENDED_WORKFLOW_STATUSES = ['FINISHED', 'IDLE'];
const ACTIVE_STATUSES = ['waiting', 'running'];
const STATE_ORDER = [
  'waiting',
  'running',
  'awaiting_input',
  'failed',
  'not_started',
  'paused',
  'unavailable',
  'completed',
];
const STATE_ICONS = {
  waiting: { icon: 'hourglass', variant: 'subtle' },
  running: { isRunning: true },
  awaiting_input: { icon: 'status-alert', variant: 'warning' },
  failed: { icon: 'error', variant: 'danger' },
  not_started: { icon: 'warning', variant: 'warning' },
  paused: { icon: 'status-paused', variant: 'subtle' },
  unavailable: { icon: 'status-cancelled', variant: 'subtle' },
  completed: { icon: 'check-circle-filled', variant: 'success' },
};
const ROW_TEXT = {
  waiting: s__('SecretsManagerMigration|Starts after secret creation'),
  running: s__('SecretsManagerMigration|Started'),
  awaiting_input: AGENT_SESSION_AWAITING_INPUT_LABEL,
  failed: s__('SecretsManagerMigration|Failed'),
  not_started: s__('SecretsManagerMigration|Not started'),
  failed_to_start: s__('SecretsManagerMigration|Not started'),
  paused: __('Paused'),
  unavailable: s__('SecretsManagerMigration|No longer available'),
  completed: s__('SecretsManagerMigration|Completed'),
};

// What to fix before Try again. A reason without an entry gets the troubleshooting link instead.
const ERROR_REASON_MESSAGES = {
  FLOW_NOT_ENABLED: s__(
    "SecretsManagerMigration|GitLab Duo Agent Platform or the Developer flow is turned off for this project, or the user who ran the import or the last retry can't run the flow. Contact a project owner, your group owner, or your instance administrator to turn it on or give access, then try again.",
  ),
  CONFIG_TIMEOUT: s__(
    'SecretsManagerMigration|Loading the CI/CD configuration took too long. Try again.',
  ),
  NO_JOB_REFERENCES: s__(
    'SecretsManagerMigration|No jobs use the imported variables, so there are no jobs to update.',
  ),
  MULTIPLE_ENVIRONMENT_SCOPES: s__(
    'SecretsManagerMigration|The jobs that use the imported variables need a secret for each environment scope. Update these jobs manually.',
  ),
  UNSUPPORTED_JOB_NAMES: s__(
    "SecretsManagerMigration|The jobs that use the imported variables have names that GitLab Duo can't use. Rename the jobs, then try again, or update them manually.",
  ),
  TOO_MANY_JOBS: s__(
    'SecretsManagerMigration|Too many jobs use the imported variables for one GitLab Duo session. Update the jobs manually.',
  ),
  ACCESS_LOST: s__(
    "SecretsManagerMigration|The user who ran the import or the last retry didn't have permission to manage CI/CD variables and create secrets in this project. Try again.",
  ),
  PROJECT_INACTIVE: s__(
    'SecretsManagerMigration|This project was archived or scheduled for deletion when GitLab Duo tried to start. Try again.',
  ),
  SECRETS_MANAGER_INACTIVE: s__(
    "SecretsManagerMigration|GitLab Secrets Manager isn't active in this project. Contact your group owner or instance administrator to enable GitLab Secrets Manager, then try again.",
  ),
  ENTITLEMENT_BLOCKED: MIGRATION_START_ERROR_MESSAGES.ENTITLEMENT_BLOCKED,
};

// A session without an error has a workflow, so no status means the workflow was deleted.
const statusOf = ({ error, secretNames, status, mergeRequest }) => {
  if (error) return secretNames.length ? 'failed_to_start' : 'not_started';
  if (!status) return 'unavailable';
  if (ENDED_WORKFLOW_STATUSES.includes(status)) return mergeRequest ? 'completed' : 'failed';
  if (FAILED_WORKFLOW_STATUSES.includes(status)) return 'failed';
  if (WORKFLOW_AWAITING_INPUT_STATUSES.includes(status)) return 'awaiting_input';
  if (status === 'PAUSED') return 'paused';
  return 'running';
};

const stateText = (state, count) =>
  ({
    waiting: n__(
      'SecretsManagerMigration|%{count} session waiting for secret creation',
      'SecretsManagerMigration|%{count} sessions waiting for secret creation',
      count,
    ),
    running: n__(
      'SecretsManagerMigration|%{count} session started',
      'SecretsManagerMigration|%{count} sessions started',
      count,
    ),
    awaiting_input: n__(
      'SecretsManagerMigration|%{count} session awaiting your input',
      'SecretsManagerMigration|%{count} sessions awaiting your input',
      count,
    ),
    paused: n__(
      'SecretsManagerMigration|%{count} session paused',
      'SecretsManagerMigration|%{count} sessions paused',
      count,
    ),
    unavailable: n__(
      'SecretsManagerMigration|%{count} session no longer available',
      'SecretsManagerMigration|%{count} sessions no longer available',
      count,
    ),
    failed: n__(
      'SecretsManagerMigration|%{count} session failed',
      'SecretsManagerMigration|%{count} sessions failed',
      count,
    ),
    not_started: n__(
      'SecretsManagerMigration|%{count} session not started',
      'SecretsManagerMigration|%{count} sessions not started',
      count,
    ),
    completed: n__(
      'SecretsManagerMigration|%{count} session completed',
      'SecretsManagerMigration|%{count} sessions completed',
      count,
    ),
  })[state];

// What a poll can change on the page: a status, an error, or a merge request.
const sessionsKey = (sessions) =>
  sessions
    .map(({ id, status, error, mergeRequest }) => [id, status, error, mergeRequest?.id].join())
    .join(';');

export default {
  name: 'DuoSessions',
  components: {
    CrudComponent,
    GlButton,
    GlIcon,
    GlLink,
    GlLoadingIcon,
  },
  inject: ['contextConfig', 'fullPath'],
  props: {
    run: {
      type: Object,
      required: false,
      default: null,
    },
    canCreateSecret: {
      type: Boolean,
      required: false,
      default: false,
    },
    // True when this page started a run that updates the jobs, before its first session exists.
    isExpected: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['has-sessions'],
  data() {
    return {
      duoSessions: [],
      waitingExpired: false,
      isRunSettling: false,
      retryingSessionIds: [],
    };
  },
  apollo: {
    duoSessions: {
      query() {
        return this.contextConfig.ciVariablesMigration.getDuoSessions.query;
      },
      variables() {
        return { fullPath: this.fullPath };
      },
      fetchPolicy: fetchPolicies.NETWORK_ONLY,
      // Each poll then reports a result, even when nothing changed, which the backoff needs.
      notifyOnNetworkStatusChange: true,
      update(data) {
        return data?.secretsManager?.ciVariablesSecretsMigrationRun?.duoSessions ?? [];
      },
      result({ loading, error }) {
        if (loading || error) return;

        const key = sessionsKey(this.duoSessions);
        const hasChanged = key !== this.lastSessionsKey;
        this.lastSessionsKey = key;
        if (!this.pollInterval) return;

        const interval = nextPollInterval(this.pollInterval, hasChanged);
        if (interval !== this.pollInterval) this.startPolling(interval);
      },
      error(error) {
        this.updatePolling(false);
        this.showAlert({
          message: s__('SecretsManagerMigration|Could not load the GitLab Duo sessions.'),
          captureError: true,
          error,
        });
      },
    },
  },
  computed: {
    isRunRunning() {
      return this.run?.state === MIGRATION_RUN_STATE_RUNNING;
    },
    sessions() {
      const sessions = this.duoSessions.map((session) => ({
        ...session,
        status: statusOf(session),
      }));
      if (!sessions.length && this.isExpected && !this.waitingExpired) {
        return [{ id: 'waiting', status: 'waiting', secretNames: [] }];
      }
      return sessions;
    },
    // A page that opens right after the run stops has no session yet, so it waits for the first one.
    isAwaitingFirstSession() {
      return !this.duoSessions.length && !this.waitingExpired;
    },
    isActive() {
      return (
        this.isRunRunning ||
        this.isRunSettling ||
        this.isAwaitingFirstSession ||
        this.sessions.some(({ status }) => ACTIVE_STATUSES.includes(status))
      );
    },
    // Only the first session's count: a retried secret gets a session of its own.
    partialMessage() {
      const [first] = this.sessions;
      // Both messages point to Retry, which a user who can't create secrets doesn't see.
      if (!this.run?.failedCount || !this.canCreateSecret) return null;

      if (first?.status === 'not_started') {
        return s__(
          "SecretsManagerMigration|GitLab Duo didn't prepare a draft merge request because no secrets were created. Retry a failed secret to update its jobs in a new session.",
        );
      }
      // The session's own row explains the other states.
      if (first?.status !== 'running') return null;

      const count = first.secretNames.length;
      return sprintf(
        n__(
          'SecretsManagerMigration|GitLab Duo is preparing a draft merge request for the %{count} secret that was created. Retry a failed secret to update its jobs in a new session.',
          'SecretsManagerMigration|GitLab Duo is preparing a draft merge request for the %{count} secrets that were created. Retry a failed secret to update its jobs in a new session.',
          count,
        ),
        { count },
      );
    },
    items() {
      const project = this.fullPath.split('/').pop();

      return this.sessions.map((session) => {
        const id = session.workflowId ? String(getIdFromGraphQLId(session.workflowId)) : null;
        const title = id
          ? s__('SecretsManagerMigration|Update CI/CD jobs to use secrets in %{project} (#%{id})')
          : s__('SecretsManagerMigration|Update CI/CD jobs to use secrets in %{project}');

        return {
          ...session,
          title: sprintf(title, { project, id }),
          path: id ? projectAutomateAgentSessionPath(this.fullPath, id) : null,
          rowText: ROW_TEXT[session.status],
          errorMessage: ERROR_REASON_MESSAGES[session.errorReason],
          canTryAgain: ['failed', 'failed_to_start'].includes(session.status),
        };
      });
    },
    summary() {
      const stateOf = ({ status }) => (status === 'failed_to_start' ? 'not_started' : status);
      const counts = STATE_ORDER.map((state) => ({
        state,
        count: this.sessions.filter((session) => stateOf(session) === state).length,
      })).filter(({ count }) => count);

      return {
        ...STATE_ICONS[counts[0]?.state],
        text: createListFormat().format(
          counts.map(({ state, count }) => sprintf(stateText(state, count), { count })),
        ),
      };
    },
  },
  watch: {
    isActive(isActive) {
      this.updatePolling(isActive);
    },
    isRunRunning: {
      handler(isRunning, wasRunning) {
        clearTimeout(this.waitingTimeout);
        // A session follows the run, so poll fast again, and for a while, when the run stops.
        if (this.pollInterval) this.startPolling();
        if (isRunning) return;

        this.isRunSettling = Boolean(wasRunning);
        this.waitingTimeout = setTimeout(() => {
          this.waitingExpired = true;
          this.isRunSettling = false;
        }, WAITING_SESSION_MS);
      },
      immediate: true,
    },
    duoSessions(sessions) {
      this.$emit('has-sessions', sessions.length > 0);
    },
  },
  mounted() {
    this.updatePolling(this.isActive);
  },
  beforeUnmount() {
    clearTimeout(this.waitingTimeout);
    this.stopPolling();
    this.alert?.dismiss();
  },
  methods: {
    // An alert mounts outside this app, so a route change doesn't clear it.
    showAlert(options) {
      this.alert?.dismiss();
      this.alert = createAlert(options);
    },
    updatePolling(isActive) {
      if (isActive && !this.pollInterval) {
        this.startPolling();
      } else if (!isActive) {
        this.stopPolling();
      }
    },
    // Like the run, the sessions back off while nothing changes and pause while the tab is hidden.
    startPolling(interval = nextPollInterval(null)) {
      this.stopPolling();
      this.pollInterval = interval;
      this.unbindPolling = setupQueryPollingByVisibility(
        this.$apollo.queries.duoSessions,
        interval,
      );
    },
    // The visibility listener restarts polling when the tab is shown, so unbind it as well.
    stopPolling() {
      this.unbindPolling?.();
      this.unbindPolling = null;
      this.pollInterval = null;
      this.$apollo.queries.duoSessions.stopPolling();
    },
    // The button stays loading until the refetch returns, so a second click can't show
    // an error for a click that worked.
    async tryAgain(session) {
      if (this.retryingSessionIds.includes(session.id)) return;

      this.alert?.dismiss();
      const { mutation, lookup } = this.contextConfig.ciVariablesMigration.retryDuoSession;
      this.retryingSessionIds = [...this.retryingSessionIds, session.id];

      try {
        const { data } = await this.$apollo.mutate({
          mutation,
          variables: { fullPath: this.fullPath, sessionId: session.id },
        });
        const { duoSession, errors, reason } = lookup(data);
        if (reason) {
          this.showAlert({ message: MIGRATION_START_ERROR_MESSAGES.ENTITLEMENT_BLOCKED });
        } else if (errors.length) {
          // Server errors aren't translated. A start that ran and failed returns its session,
          // and the row shows what to fix or the troubleshooting link after the refetch.
          this.showAlert({
            message: duoSession
              ? s__("SecretsManagerMigration|GitLab Duo couldn't start again.")
              : s__(
                  "SecretsManagerMigration|This GitLab Duo session can't start again right now. Reload the page to see its status.",
                ),
          });
        }
      } catch (error) {
        this.showAlert({
          message: s__('SecretsManagerMigration|Could not start the GitLab Duo session again.'),
          captureError: true,
          error,
        });
      }

      try {
        await this.$apollo.queries.duoSessions.refetch();
      } finally {
        this.retryingSessionIds = this.retryingSessionIds.filter((id) => id !== session.id);
      }
    },
  },
  troubleshootPath: helpPagePath('user/duo_agent_platform/troubleshooting'),
};
</script>

<template>
  <crud-component
    v-if="sessions.length"
    :title="s__('SecretsManagerMigration|Sessions')"
    icon="session-ai"
    :count="sessions.length"
    :description="
      s__(
        'SecretsManagerMigration|GitLab Duo only starts once secret creation has finished. You\'ll be assigned and notified once the merge request is created.',
      )
    "
    is-collapsible
    class="gl-mt-5"
    data-testid="duo-sessions"
  >
    <p v-if="partialMessage" class="gl-mb-4 gl-flex gl-items-start gl-gap-3">
      <gl-icon name="warning" variant="warning" class="gl-mt-1 gl-shrink-0" />
      <span>{{ partialMessage }}</span>
    </p>
    <div
      class="gl-flex gl-items-center gl-gap-3 gl-rounded-base gl-bg-subtle gl-px-4 gl-py-3"
      aria-live="polite"
      data-testid="duo-sessions-summary"
    >
      <gl-loading-icon v-if="summary.isRunning" size="sm" inline />
      <gl-icon v-else :name="summary.icon" :variant="summary.variant" />
      <span class="gl-font-bold">{{ summary.text }}</span>
    </div>
    <ul class="gl-m-0 gl-list-none gl-p-0">
      <li
        v-for="(session, index) in items"
        :key="session.id"
        class="gl-flex gl-flex-col gl-gap-3 gl-px-4 gl-py-3"
        :class="{ 'gl-border-b': index < items.length - 1 }"
        data-testid="duo-session"
      >
        <div class="gl-flex gl-items-center gl-justify-between gl-gap-3">
          <gl-link v-if="session.path" :href="session.path">{{ session.title }}</gl-link>
          <span v-else>{{ session.title }}</span>
          <span class="gl-flex gl-shrink-0 gl-items-center gl-gap-2 gl-text-sm gl-text-subtle">
            <gl-link
              v-if="session.mergeRequest"
              :href="session.mergeRequest.webPath"
              data-testid="duo-merge-request-link"
            >
              {{
                sprintf(s__('SecretsManagerMigration|Draft merge request !%{iid}'), {
                  iid: session.mergeRequest.iid,
                })
              }}
            </gl-link>
            <span>{{ session.rowText }}</span>
          </span>
        </div>
        <div v-if="session.canTryAgain" class="gl-flex gl-items-start gl-justify-between gl-gap-3">
          <p class="gl-mb-0 gl-flex gl-items-start gl-gap-3">
            <gl-icon name="warning" variant="warning" class="gl-mt-1 gl-shrink-0" />
            <span v-if="session.status === 'failed_to_start'">
              {{
                s__(
                  "SecretsManagerMigration|Your secrets were created, but GitLab Duo couldn't start.",
                )
              }}
              <template v-if="session.errorMessage">{{ session.errorMessage }}</template>
              <gl-link v-else :href="$options.troubleshootPath">
                {{ s__('SecretsManagerMigration|Troubleshoot GitLab Duo') }}
              </gl-link>
            </span>
            <span v-else>
              {{
                s__(
                  "SecretsManagerMigration|GitLab Duo couldn't prepare the draft merge request. Your secrets were created.",
                )
              }}
              <gl-link :href="session.path">
                {{ s__('SecretsManagerMigration|View agent session') }}
              </gl-link>
            </span>
          </p>
          <gl-button
            v-if="canCreateSecret"
            size="small"
            class="gl-shrink-0"
            :loading="retryingSessionIds.includes(session.id)"
            data-testid="duo-try-again"
            @click="tryAgain(session)"
          >
            {{ s__('SecretsManagerMigration|Try again') }}
          </gl-button>
        </div>
      </li>
    </ul>
  </crud-component>
</template>
