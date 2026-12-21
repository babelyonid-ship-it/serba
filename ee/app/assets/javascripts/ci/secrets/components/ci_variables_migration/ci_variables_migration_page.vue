<script>
import { GlAlert, GlButton, GlIcon, GlLink, GlSprintf } from '@gitlab/ui';
import { s__ } from '~/locale';
import { createAlert } from '~/alert';
import { fetchPolicies } from '~/lib/graphql';
import { setupQueryPollingByVisibility } from '~/graphql_shared/utils';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { helpPagePath } from '~/helpers/help_page_helper';
import getOpenbaoHealthQuery from '../../graphql/queries/get_openbao_health.query.graphql';
import {
  INDEX_ROUTE_NAME,
  MIGRATION_ACCESS_LOST,
  MIGRATION_CANDIDATES_MAX_PAGES,
  MIGRATION_RUN_STATE_RUNNING,
  MIGRATION_SCAN_POLL_DURATION,
  MIGRATION_SCAN_STATUS_FAILED,
  MIGRATION_SCAN_STATUS_SCANNING,
  MIGRATION_RETRY_ERROR_MESSAGES,
  MIGRATION_START_ERROR_MESSAGES,
  MIGRATION_START_FAILED_MESSAGE,
  MIGRATION_STEP_CREATE,
  MIGRATION_STEP_REVIEW,
  MIGRATION_STEP_SELECT,
  SECRET_MANAGER_STATUS_ACTIVE,
} from '../../constants';
import {
  defaultSecretNames,
  migrationSelectionLimit,
  nextScanPollInterval,
  secretNameErrors,
  sortMigrationCandidates,
} from '../../utils';
import CreateSecretsStep from './create_secrets_step.vue';
import DuoSessions from './duo_sessions.vue';
import MigrationSteps from './migration_steps.vue';
import ReviewVariablesStep from './review_variables_step.vue';
import SelectVariablesStep from './select_variables_step.vue';
import UpdateJobsWithDuoCard from './update_jobs_with_duo_card.vue';

export default {
  name: 'CiVariablesMigrationPage',
  components: {
    CreateSecretsStep,
    DuoSessions,
    GlAlert,
    GlButton,
    GlIcon,
    GlLink,
    GlSprintf,
    MigrationSteps,
    ReviewVariablesStep,
    SelectVariablesStep,
    UpdateJobsWithDuoCard,
  },
  inject: [
    'canCreateSecret',
    'ciVariablesMigrationRun',
    'contextConfig',
    'fullPath',
    'hasCiVariablesMigrationRunError',
    'hasNoReadAccess',
    'isCiVariablesMigrationRunLoading',
    'secretManagerStatus',
  ],
  emits: ['ci-variables-migration-started'],
  data() {
    return {
      migration: null,
      selectedIds: [],
      scanStatus: null,
      isWaitingForScan: false,
      isScanWaitOver: false,
      localStep: MIGRATION_STEP_SELECT,
      secretNames: {},
      branches: {},
      isStarting: false,
      isLoadingMigration: false,
      // The app's run when an import started here; undefined until then.
      replacedRunId: undefined,
      useDuo: false,
      isDuoExpected: false,
      hasDuoSessions: false,
      isRetrying: false,
    };
  },
  apollo: {
    // Checks the status alone, so a check lists no secrets in OpenBao.
    scanStatus: {
      query() {
        return this.migrationConfig?.getScanStatus.query;
      },
      variables() {
        return { fullPath: this.fullPath };
      },
      fetchPolicy: fetchPolicies.NO_CACHE,
      // Each poll then reports a result, even when the status hasn't changed since the last check.
      notifyOnNetworkStatusChange: true,
      skip() {
        return !this.isWaitingForScan || this.isScanWaitOver;
      },
      update(data) {
        return data?.secretsManager?.ciVariablesSecretsMigration?.scanStatus;
      },
      result({ data, loading }) {
        if (loading || !data) return;
        if (this.scanStatus === MIGRATION_SCAN_STATUS_SCANNING) {
          this.startScanPolling();
          return;
        }

        this.stopScanPolling();
        this.loadMigration();
      },
      error(error) {
        Sentry.captureException(error);
        this.endScanWait();
      },
    },
  },
  computed: {
    migrationConfig() {
      return this.contextConfig.ciVariablesMigration;
    },
    isCreateStep() {
      return Number(this.$route.query.step) === MIGRATION_STEP_CREATE;
    },
    // A running import redirects to its progress, so the page waits for the run query before loading
    // candidates that would go unused.
    shouldLoadMigration() {
      return (
        !this.isUnavailable && !this.isCreateStep && !this.isWaitingForRun && !this.isRunRunning
      );
    },
    step() {
      return this.isCreateStep ? MIGRATION_STEP_CREATE : this.localStep;
    },
    isWaitingForRun() {
      return this.ciVariablesMigrationRun === undefined && !this.hasCiVariablesMigrationRunError;
    },
    // Step 1 waits for the scan, so its rows and selection don't change once they show.
    isLoading() {
      return (
        this.isWaitingForRun ||
        this.isWaitingForScan ||
        (this.isLoadingMigration && !this.migration)
      );
    },
    isScanning() {
      return this.migration?.scanStatus === MIGRATION_SCAN_STATUS_SCANNING;
    },
    isScanFailed() {
      return this.migration?.scanStatus === MIGRATION_SCAN_STATUS_FAILED;
    },
    candidateCount() {
      return this.migration?.potentialSecrets.count ?? 0;
    },
    candidates() {
      return sortMigrationCandidates(this.migration?.potentialSecrets.nodes ?? []);
    },
    branchOptions() {
      return this.migration?.branchOptions ?? [];
    },
    selectedCandidates() {
      return this.candidates.filter(({ variable }) => this.selectedIds.includes(variable.id));
    },
    defaultNames() {
      return defaultSecretNames(this.selectedCandidates, this.candidates);
    },
    reviewRows() {
      return this.selectedCandidates.map(({ variable, defaultBranch, jobNames }) => ({
        id: variable.id,
        key: variable.key,
        environmentScope: variable.environmentScope,
        isProtected: variable.protected,
        defaultName: this.defaultNames[variable.id],
        name: this.secretNames[variable.id] ?? this.defaultNames[variable.id],
        branch: this.branches[variable.id] ?? defaultBranch,
        jobNames,
      }));
    },
    nameErrors() {
      return secretNameErrors(this.reviewRows);
    },
    hasNameErrors() {
      return Object.keys(this.nameErrors).length > 0;
    },
    // Until the run query refetches, it can still hold the run that this import replaced, or none.
    currentRun() {
      const run = this.ciVariablesMigrationRun;
      const isReplaced =
        this.replacedRunId !== undefined && (run?.id ?? null) === this.replacedRunId;
      return isReplaced ? undefined : run;
    },
    isRunRunning() {
      return this.currentRun?.state === MIGRATION_RUN_STATE_RUNNING;
    },
    // GitLab Duo has nothing to update when no selected variable has a job. A null or missing `jobNames` is unknown.
    canUseDuo() {
      return (
        Boolean(this.migration?.duoAvailable) &&
        this.selectedCandidates.some(({ jobNames }) => !jobNames || jobNames.length > 0)
      );
    },
    isDuoChosen() {
      return this.useDuo && this.canUseDuo;
    },
    isUnavailable() {
      if (!this.migrationConfig) return true;
      // The app only queries the run while Secrets Manager is active.
      if (this.secretManagerStatus !== SECRET_MANAGER_STATUS_ACTIVE) return true;
      if (this.hasNoReadAccess) return true;
      if (!this.isCreateStep) return !this.canCreateSecret;

      return (
        this.currentRun === null &&
        !this.isCiVariablesMigrationRunLoading &&
        !this.hasCiVariablesMigrationRunError
      );
    },
  },
  watch: {
    // The app refetches the run after a retry starts, so Retry shows again once the run changes.
    currentRun() {
      this.isRetrying = false;
    },
    shouldLoadMigration: {
      handler(shouldLoadMigration) {
        if (!shouldLoadMigration) {
          this.stopLoadingMigration();
          return;
        }

        // A new selection, so the list stays loading until it is complete.
        this.isScanWaitOver = false;
        this.migration = null;
        this.localStep = MIGRATION_STEP_SELECT;
        this.loadMigration();
      },
      immediate: true,
    },
    isUnavailable: {
      handler(isUnavailable) {
        if (isUnavailable) this.redirectToIndex();
      },
      immediate: true,
    },
    // A project runs one import at a time, so show the running one instead of a new selection.
    isRunRunning: {
      handler(isRunRunning) {
        if (isRunRunning && !this.isCreateStep && !this.isUnavailable) this.showRunProgress();
      },
      immediate: true,
    },
  },
  beforeUnmount() {
    this.stopLoadingMigration();
    this.loadAlert?.dismiss();
    this.startAlert?.dismiss();
  },
  methods: {
    redirectToIndex() {
      this.$router.replace({ name: INDEX_ROUTE_NAME });
    },
    showRunProgress() {
      this.$router.replace({ query: { step: String(MIGRATION_STEP_CREATE) } });
    },
    // A time limit, because a lost scan job keeps the status at SCANNING for as long as it's read.
    waitForScan() {
      if (this.isWaitingForScan) {
        this.startScanPolling();
        return;
      }

      this.scanPollInterval = null;
      this.isWaitingForScan = true;
      this.scanWaitTimeout = setTimeout(() => this.endScanWait(), MIGRATION_SCAN_POLL_DURATION);
    },
    endScanWait() {
      this.isScanWaitOver = true;
      this.clearScanTimers();
      if (!this.isLoadingMigration) this.loadMigration();
    },
    // Each check that finds the scan running binds a longer wait. The interval survives
    // stopScanPolling, so a wait that restarts within one scan keeps growing.
    startScanPolling() {
      const interval = nextScanPollInterval(this.scanPollInterval);
      this.stopScanPolling();
      this.scanPollInterval = interval;
      this.unbindScanPolling = setupQueryPollingByVisibility(
        this.$apollo.queries.scanStatus,
        interval,
      );
    },
    // The visibility listener restarts polling when the tab is shown, so unbind it as well.
    stopScanPolling() {
      this.unbindScanPolling?.();
      this.unbindScanPolling = null;
      this.$apollo.queries.scanStatus?.stopPolling();
    },
    clearScanTimers() {
      clearTimeout(this.scanWaitTimeout);
      this.scanPollInterval = null;
      this.stopScanPolling();
    },
    // Loads every page before it replaces the list, so the sorted list and the preselection are
    // complete. A plain query, because fetchMore is for paging that the user drives.
    async fetchMigration(requestId) {
      let migration;
      let nodes = [];
      let after = null;
      let hasNextPage;
      let pageCount = 0;
      let withJobNames = true;

      do {
        // eslint-disable-next-line no-await-in-loop
        const { data } = await this.$apollo.query({
          query: this.migrationConfig.getCandidates.query,
          variables: { fullPath: this.fullPath, after, withJobNames },
          fetchPolicy: fetchPolicies.NO_CACHE,
        });
        const page = data?.secretsManager?.ciVariablesSecretsMigration;
        if (!page) return null;

        migration ??= page;
        nodes = [...nodes, ...page.potentialSecrets.nodes];
        // A timed-out configuration load isn't cached, so the later pages would each load it again.
        withJobNames &&= !page.potentialSecrets.nodes.some(({ jobNames }) => jobNames === null);
        // Each page lists the secrets in OpenBao. The list stays hidden while the scan runs and
        // loads again once it ends, so the other pages can wait.
        if (page.scanStatus === MIGRATION_SCAN_STATUS_SCANNING && !this.isScanWaitOver) break;
        ({ hasNextPage, endCursor: after } = page.potentialSecrets.pageInfo);
        pageCount += 1;
      } while (
        hasNextPage &&
        pageCount < MIGRATION_CANDIDATES_MAX_PAGES &&
        requestId === this.migrationRequestId
      );

      return { ...migration, potentialSecrets: { ...migration.potentialSecrets, nodes } };
    },
    async loadMigration() {
      this.migrationRequestId = (this.migrationRequestId ?? 0) + 1;
      const requestId = this.migrationRequestId;
      this.isLoadingMigration = true;

      try {
        const migration = await this.fetchMigration(requestId);
        if (requestId !== this.migrationRequestId) return;

        // Null when the flag is off, the user can't migrate here, or OpenBao failed.
        if (!migration) {
          this.redirectToIndex();
          return;
        }

        this.migration = migration;
        if (migration.scanStatus === MIGRATION_SCAN_STATUS_SCANNING && !this.isScanWaitOver) {
          this.waitForScan();
          return;
        }

        this.stopLoadingMigration();
        this.selectedIds = this.candidates
          .slice(0, migrationSelectionLimit(migration.remainingSecrets))
          .map(({ variable }) => variable.id);
      } catch (error) {
        if (requestId !== this.migrationRequestId) return;

        this.stopLoadingMigration();
        this.migration = null;
        this.loadAlert = createAlert({
          message: s__(
            'SecretsManagerMigration|Could not load your CI/CD variables. Reload the page to try again.',
          ),
          captureError: true,
          error,
        });
      } finally {
        if (requestId === this.migrationRequestId) this.isLoadingMigration = false;
      }
    },
    // Also stops a check, or a load of the candidates, that is still in flight from going on.
    stopLoadingMigration() {
      this.migrationRequestId = (this.migrationRequestId ?? 0) + 1;
      this.isLoadingMigration = false;
      this.isScanWaitOver = true;
      this.isWaitingForScan = false;
      this.clearScanTimers();
    },
    goToStep(step) {
      this.localStep = step;
    },
    updateName({ id, name }) {
      this.secretNames = { ...this.secretNames, [id]: name };
    },
    updateBranch({ id, branch }) {
      this.branches = { ...this.branches, [id]: branch };
    },
    showStartError(message, error) {
      this.startAlert = createAlert({ message, captureError: Boolean(error), error });
    },
    async startMigration() {
      this.startAlert?.dismiss();
      this.isStarting = true;

      try {
        const { mutation, lookup } = this.startConfig(this.isDuoChosen);
        const { data } = await this.$apollo.mutate({
          mutation,
          variables: {
            fullPath: this.fullPath,
            variables: this.reviewRows.map(({ id, name, branch }) => ({
              variableId: id,
              secretName: name.trim(),
              branch,
            })),
          },
        });
        const { errors, errorReason, reason, run } = lookup(data);

        if (run) {
          this.replacedRunId = this.ciVariablesMigrationRun?.id ?? null;
          this.isDuoExpected = this.isDuoChosen;
          this.$emit('ci-variables-migration-started');
          this.showRunProgress();
          return;
        }

        await this.handleStartDenial({ errors, errorReason, reason });
      } catch (error) {
        this.showStartError(MIGRATION_START_FAILED_MESSAGE, error);
      } finally {
        this.isStarting = false;
      }
    },
    // A created retry gets a GitLab Duo session of its own when the run's jobs are being updated.
    async retryItem(item) {
      this.startAlert?.dismiss();
      this.isRetrying = true;

      try {
        const { mutation, lookup } = this.startConfig(this.isDuoExpected || this.hasDuoSessions);
        const { data } = await this.$apollo.mutate({
          mutation,
          variables: { fullPath: this.fullPath, variables: [], retryItemIds: [item.id] },
        });
        const { errors, errorReason, reason, run } = lookup(data);

        if (run) {
          this.$emit('ci-variables-migration-started');
          return;
        }

        await this.handleStartDenial({ errors, errorReason, reason, isRetry: true });
      } catch (error) {
        this.showStartError(MIGRATION_START_FAILED_MESSAGE, error);
      }
      this.isRetrying = false;
    },
    // GitLab Duo has its own mutation, because a token also needs the GitLab Duo permission.
    startConfig(withDuo) {
      return withDuo ? this.migrationConfig.startWithDuo : this.migrationConfig.start;
    },
    async handleStartDenial({ errors, errorReason, reason, isRetry = false }) {
      // The capability lookup also fails closed when OpenBao is down. The health query below
      // writes to the shared cache, which makes the app's health check show its alert.
      if (errorReason === MIGRATION_ACCESS_LOST && !(await this.checkOpenbaoHealth())) return;

      if (reason) {
        this.showStartError(MIGRATION_START_ERROR_MESSAGES.ENTITLEMENT_BLOCKED);
      } else {
        this.showStartError(
          (isRetry && MIGRATION_RETRY_ERROR_MESSAGES[errorReason]) ||
            MIGRATION_START_ERROR_MESSAGES[errorReason] ||
            errors?.[0] ||
            MIGRATION_START_FAILED_MESSAGE,
        );
      }
    },
    async checkOpenbaoHealth() {
      try {
        const { data } = await this.$apollo.query({
          query: getOpenbaoHealthQuery,
          fetchPolicy: fetchPolicies.NETWORK_ONLY,
        });
        return Boolean(data.openbaoHealth);
      } catch {
        // Unknown health: explain the denial rather than show nothing.
        return true;
      }
    },
  },
  INDEX_ROUTE_NAME,
  MIGRATION_STEP_REVIEW,
  MIGRATION_STEP_SELECT,
  helpPath: helpPagePath('ci/secrets/secrets_manager/import_ci_cd_variables'),
};
</script>

<template>
  <div class="gl-pb-7">
    <h1 class="page-title gl-text-size-h-display">
      {{ s__('SecretsManagerMigration|Import sensitive variables into GitLab Secrets Manager') }}
    </h1>
    <p>
      <gl-sprintf
        :message="
          s__(
            'SecretsManagerMigration|Import your sensitive variables into %{secretsLinkStart}GitLab Secrets Manager%{secretsLinkEnd} and secure your sensitive information. Save your variables as secrets with the same key values, environments, and protected branches. %{docsLinkStart}Learn more%{docsLinkEnd}.',
          )
        "
      >
        <template #secretsLink="{ content }">
          <gl-link :to="{ name: $options.INDEX_ROUTE_NAME }">{{ content }}</gl-link>
        </template>
        <template #docsLink="{ content }">
          <gl-link :href="$options.helpPath">{{ content }}</gl-link>
        </template>
      </gl-sprintf>
    </p>

    <migration-steps :current-step="step" class="gl-mb-5" />

    <template v-if="!isCreateStep && (isLoading || migration)">
      <select-variables-step
        v-if="step === $options.MIGRATION_STEP_SELECT"
        :candidates="candidates"
        :count="candidateCount"
        :selected-ids="selectedIds"
        :remaining-secrets="migration ? migration.remainingSecrets : null"
        :is-loading="isLoading"
        :is-scanning="isScanning"
        :is-scan-failed="isScanFailed"
        @select="selectedIds = $event"
      />
      <template v-else>
        <review-variables-step
          :rows="reviewRows"
          :branch-options="branchOptions"
          :errors="nameErrors"
          @update-name="updateName"
          @update-branch="updateBranch"
        />
        <update-jobs-with-duo-card v-if="canUseDuo" :checked="useDuo" @change="useDuo = $event" />
      </template>
    </template>
    <template v-else-if="isCreateStep">
      <create-secrets-step
        :run="currentRun"
        :can-create-secret="canCreateSecret"
        :has-error="hasCiVariablesMigrationRunError"
        :is-retrying="isRetrying"
        @retry="retryItem"
      />
      <duo-sessions
        v-if="migrationConfig"
        :run="currentRun"
        :can-create-secret="canCreateSecret"
        :is-expected="isDuoExpected"
        @has-sessions="hasDuoSessions = $event"
      />
    </template>

    <gl-alert variant="info" :dismissible="false" class="gl-my-5">
      {{
        s__(
          "SecretsManagerMigration|Your CI/CD variables won't be deleted. Your jobs keep using them until you update the jobs to use your secrets.",
        )
      }}
    </gl-alert>

    <gl-button
      v-if="isCreateStep"
      variant="confirm"
      :to="{ name: $options.INDEX_ROUTE_NAME }"
      data-testid="view-secrets-manager-button"
    >
      {{ s__('SecretsManagerMigration|View GitLab Secrets Manager') }}
    </gl-button>
    <div v-else-if="migration && !isLoading" class="gl-flex gl-gap-3">
      <gl-button
        v-if="step === $options.MIGRATION_STEP_SELECT"
        variant="confirm"
        :disabled="!selectedIds.length"
        data-testid="review-button"
        @click="goToStep($options.MIGRATION_STEP_REVIEW)"
      >
        {{ s__('SecretsManagerMigration|Review') }}
        <gl-icon name="arrow-right" />
      </gl-button>
      <template v-else>
        <gl-button data-testid="back-button" @click="goToStep($options.MIGRATION_STEP_SELECT)">
          {{ __('Back') }}
        </gl-button>
        <gl-button
          variant="confirm"
          :disabled="hasNameErrors || !reviewRows.length"
          :loading="isStarting"
          data-testid="create-secrets-button"
          @click="startMigration"
        >
          {{ s__('SecretsManagerMigration|Create secrets') }}
          <gl-icon name="arrow-right" />
        </gl-button>
      </template>
    </div>
  </div>
</template>
