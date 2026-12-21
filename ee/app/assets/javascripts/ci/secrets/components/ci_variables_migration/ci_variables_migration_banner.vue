<script>
import { GlAlert, GlButton, GlLink, GlLoadingIcon, GlProgressBar, GlSprintf } from '@gitlab/ui';
import { throttle } from 'lodash-es';
import alertIllustrationUrl from '@gitlab/svgs/dist/illustrations/status/status-alert-sm.svg?url';
import variablesIllustrationUrl from '@gitlab/svgs/dist/illustrations/variables-sm.svg?url';
import { formatNumber, n__, s__, sprintf } from '~/locale';
import { helpPagePath } from '~/helpers/help_page_helper';
import { fetchPolicies } from '~/lib/graphql';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import LocalStorageSync from '~/vue_shared/components/local_storage_sync.vue';
import {
  IMPORT_VARIABLES_ROUTE_NAME,
  MIGRATION_LIST_REFRESH_INTERVAL,
  MIGRATION_RUN_CREATED_SUMMARY,
  MIGRATION_RUN_FINISHED_TITLE,
  MIGRATION_RUN_STATE_INTERRUPTED,
  MIGRATION_RUN_STATE_RUNNING,
  MIGRATION_RUN_STOPPED_MESSAGE,
  MIGRATION_RUN_STOPPED_TITLE,
  MIGRATION_SCAN_STATUS_FAILED,
  MIGRATION_SCAN_STATUS_SCANNING,
  MIGRATION_STEP_CREATE,
  SECRET_MANAGER_STATUS_ACTIVE,
} from '../../constants';

export default {
  name: 'CiVariablesMigrationBanner',
  components: {
    GlAlert,
    GlButton,
    GlLink,
    GlLoadingIcon,
    GlProgressBar,
    GlSprintf,
    LocalStorageSync,
  },
  inject: [
    'canCreateSecret',
    'ciVariablesMigrationRun',
    'contextConfig',
    'fullPath',
    'hasCiVariablesMigrationRunError',
    'hasNoReadAccess',
    'hasWatchedCiVariablesMigrationRun',
    'isOpenbaoHealthy',
    'secretManagerStatus',
  ],
  emits: ['ci-variables-migration-run-dismissed', 'secrets-created'],
  data() {
    return {
      migration: null,
      dismissedCount: null,
    };
  },
  apollo: {
    migration: {
      query() {
        return this.contextConfig.ciVariablesMigration.getCount.query;
      },
      fetchPolicy: fetchPolicies.NETWORK_ONLY,
      skip() {
        return !this.canMigrate;
      },
      variables() {
        return { fullPath: this.fullPath };
      },
      update(data) {
        return data.secretsManager?.ciVariablesSecretsMigration ?? null;
      },
      error(error) {
        Sentry.captureException(error);
      },
    },
  },
  computed: {
    canMigrate() {
      return (
        this.canCreateSecret &&
        !this.hasNoReadAccess &&
        this.isOpenbaoHealthy &&
        this.secretManagerStatus === SECRET_MANAGER_STATUS_ACTIVE
      );
    },
    count() {
      return this.migration?.potentialSecrets.count ?? null;
    },
    // Until a scan finishes, the count can leave out the variables that match a Secret Detection rule.
    isCountIncomplete() {
      return [MIGRATION_SCAN_STATUS_SCANNING, MIGRATION_SCAN_STATUS_FAILED].includes(
        this.migration?.scanStatus,
      );
    },
    countDescription() {
      const message = this.isCountIncomplete
        ? n__(
            'SecretsManagerMigration|At least %{count} project variable looks like a secret.',
            'SecretsManagerMigration|At least %{count} project variables look like secrets.',
            this.count,
          )
        : n__(
            'SecretsManagerMigration|%{count} project variable looks like a secret.',
            'SecretsManagerMigration|%{count} project variables look like secrets.',
            this.count,
          );

      return sprintf(message, { count: formatNumber(this.count) });
    },
    reviewText() {
      return sprintf(
        n__(
          'SecretsManagerMigration|Review %{count} variable',
          'SecretsManagerMigration|Review %{count} variables',
          this.count,
        ),
        { count: formatNumber(this.count) },
      );
    },
    run() {
      return this.ciVariablesMigrationRun;
    },
    isRunning() {
      return this.run?.state === MIGRATION_RUN_STATE_RUNNING;
    },
    // An ended run stays on screen until it's dismissed, but only once this app has seen it running.
    // After a run query error the run is stale, so the call to action shows instead.
    showProgress() {
      return (
        Boolean(this.run) &&
        !this.hasNoReadAccess &&
        !this.hasCiVariablesMigrationRunError &&
        (this.isRunning || this.hasWatchedCiVariablesMigrationRun)
      );
    },
    // Waits for the run query, so a running import doesn't flash the call to action first.
    showCallToAction() {
      return (
        this.canMigrate &&
        (this.run !== undefined || this.hasCiVariablesMigrationRunError) &&
        !this.showProgress &&
        this.count > 0 &&
        this.count !== this.dismissedCount
      );
    },
    dismissalStorageKey() {
      return `secrets-manager-ci-variables-import-dismissed-${this.fullPath}`;
    },
    total() {
      const { waitingCount, createdCount, failedCount } = this.run;
      return waitingCount + createdCount + failedCount;
    },
    processedCount() {
      return this.run.createdCount + this.run.failedCount;
    },
    isInterrupted() {
      return this.run.state === MIGRATION_RUN_STATE_INTERRUPTED;
    },
    progressTitle() {
      if (this.isInterrupted) return MIGRATION_RUN_STOPPED_TITLE;
      if (!this.isRunning) return MIGRATION_RUN_FINISHED_TITLE;

      return sprintf(
        n__(
          'SecretsManagerMigration|Creating %{count} secret from your CI/CD variables',
          'SecretsManagerMigration|Creating %{count} secrets from your CI/CD variables',
          this.total,
        ),
        { count: formatNumber(this.total) },
      );
    },
    progressDescription() {
      if (this.isInterrupted) return MIGRATION_RUN_STOPPED_MESSAGE;
      if (!this.isRunning) return '';

      return s__(
        'SecretsManagerMigration|Secrets appear in the list below once they are created. Leaving this page will not interrupt secret creation.',
      );
    },
    progressSummary() {
      return sprintf(MIGRATION_RUN_CREATED_SUMMARY, {
        created: formatNumber(this.run.createdCount),
        total: formatNumber(this.total),
      });
    },
    progressVariant() {
      if (this.run.failedCount) return 'warning';
      if (this.isRunning) return 'default';
      return this.processedCount === this.total ? 'success' : 'warning';
    },
  },
  watch: {
    run(run, previousRun) {
      if (!run || run.id !== previousRun?.id) return;

      if (previousRun.state === MIGRATION_RUN_STATE_RUNNING && !this.isRunning) {
        this.emitSecretsCreated.cancel();
        this.$emit('secrets-created');
        this.$apollo.queries.migration.refetch()?.catch(() => {});
      } else if (run.createdCount > previousRun.createdCount) {
        this.emitSecretsCreated();
      }
    },
  },
  created() {
    this.emitSecretsCreated = throttle(
      () => this.$emit('secrets-created'),
      MIGRATION_LIST_REFRESH_INTERVAL,
    );
  },
  beforeUnmount() {
    this.emitSecretsCreated.cancel();
  },
  methods: {
    viewDetails() {
      this.$router.push(this.$options.detailsRoute);
    },
  },
  alertIllustrationUrl,
  variablesIllustrationUrl,
  detailsRoute: {
    name: IMPORT_VARIABLES_ROUTE_NAME,
    query: { step: String(MIGRATION_STEP_CREATE) },
  },
  importRoute: { name: IMPORT_VARIABLES_ROUTE_NAME },
  helpPath: helpPagePath('ci/secrets/secrets_manager/_index'),
};
</script>

<template>
  <div>
    <local-storage-sync
      :storage-key="dismissalStorageKey"
      :value="dismissedCount"
      @input="dismissedCount = $event"
    />

    <section
      v-if="showProgress"
      class="gl-border gl-mb-5 gl-flex gl-items-start gl-gap-5 gl-rounded-xl gl-border-default gl-bg-default gl-p-5"
      data-testid="migration-progress"
    >
      <!-- eslint-disable-next-line @gitlab/vue-require-i18n-attribute-strings -->
      <img :src="$options.variablesIllustrationUrl" alt="" class="gl-h-11 gl-w-11 gl-shrink-0" />
      <div class="gl-flex gl-min-w-0 gl-grow gl-flex-col gl-gap-3">
        <div>
          <h2 class="gl-heading-4 gl-mb-1">{{ progressTitle }}</h2>
          <p v-if="progressDescription" class="gl-mb-0">{{ progressDescription }}</p>
        </div>
        <gl-progress-bar
          :value="processedCount"
          :max="total"
          :variant="progressVariant"
          :aria-label="s__('SecretsManagerMigration|Secret creation progress')"
        />
        <span class="gl-flex gl-items-center gl-gap-2" role="status" data-testid="progress-summary">
          <gl-loading-icon v-if="isRunning" size="sm" aria-hidden="true" />
          {{ progressSummary }}
        </span>
        <gl-alert
          v-if="run.failedCount"
          variant="danger"
          :dismissible="false"
          :primary-button-text="__('View details')"
          @primary-action="viewDetails"
        >
          {{
            s__(
              'SecretsManagerMigration|Some variables failed to import into GitLab Secrets Manager.',
            )
          }}
        </gl-alert>
        <div v-else>
          <gl-button :to="$options.detailsRoute" data-testid="view-details-button">
            {{ isRunning ? s__('SecretsManagerMigration|View progress') : __('View details') }}
          </gl-button>
        </div>
      </div>
      <gl-button
        v-if="!isRunning"
        category="tertiary"
        size="small"
        icon="close"
        :aria-label="__('Dismiss')"
        data-testid="dismiss-progress-button"
        @click="$emit('ci-variables-migration-run-dismissed')"
      />
    </section>

    <section
      v-else-if="showCallToAction"
      class="gl-border gl-mb-5 gl-flex gl-items-start gl-gap-5 gl-rounded-xl gl-border-default gl-bg-default gl-p-5"
      data-testid="migration-call-to-action"
    >
      <!-- eslint-disable-next-line @gitlab/vue-require-i18n-attribute-strings -->
      <img :src="$options.alertIllustrationUrl" alt="" class="gl-h-11 gl-w-11 gl-shrink-0" />
      <div class="gl-flex gl-min-w-0 gl-grow gl-flex-col gl-gap-3">
        <div>
          <h2 class="gl-heading-4 gl-mb-1">
            {{
              s__(
                'SecretsManagerMigration|Import your sensitive CI/CD variables into GitLab Secrets Manager',
              )
            }}
          </h2>
          <p class="gl-mb-0">
            {{ countDescription }}
            <gl-sprintf
              :message="
                s__(
                  'SecretsManagerMigration|Import your sensitive variables into %{linkStart}GitLab Secrets Manager%{linkEnd} for better encryption, auditing, and access controls. Your CI/CD variables won\'t be deleted.',
                )
              "
            >
              <template #link="{ content }">
                <gl-link :href="$options.helpPath">{{ content }}</gl-link>
              </template>
            </gl-sprintf>
          </p>
        </div>
        <div class="gl-flex gl-flex-wrap gl-gap-3">
          <gl-button
            variant="confirm"
            :to="$options.importRoute"
            data-testid="review-variables-button"
          >
            {{ reviewText }}
          </gl-button>
          <gl-button v-if="run" :to="$options.detailsRoute" data-testid="view-last-run-button">
            {{ s__('SecretsManagerMigration|View last run') }}
          </gl-button>
        </div>
      </div>
      <gl-button
        category="tertiary"
        size="small"
        icon="close"
        :aria-label="__('Dismiss')"
        data-testid="dismiss-call-to-action-button"
        @click="dismissedCount = count"
      />
    </section>
  </div>
</template>
