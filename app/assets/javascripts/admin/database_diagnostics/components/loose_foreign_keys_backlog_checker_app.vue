<script>
import { GlAlert, GlButton, GlSkeletonLoader } from '@gitlab/ui';
import { HTTP_STATUS_NOT_FOUND } from '@gitlab/frontend-utils';
import axios from '~/lib/utils/axios_utils';
import { __, s__, sprintf, createListFormat } from '~/locale';
import { localeDateFormat } from '~/lib/utils/datetime_utility';
import { isResultOfJob, severityVariant } from '../utils';
import LfkBacklogResults from './lfk_backlog_results.vue';

export default {
  name: 'LooseForeignKeysBacklogCheckerApp',
  components: {
    GlAlert,
    GlButton,
    GlSkeletonLoader,
    LfkBacklogResults,
  },
  retryIntervalMs: 5000, // 5 seconds
  maxRetryAttempts: 60, // 5 minutes total (60 × 5 seconds)
  // Keyed by the finding codes of Gitlab::Database::LooseForeignKeysBacklogChecker.
  findingMessages: {
    lfk_backlog_stale: s__(
      'DatabaseDiagnostics|Cleanup of records deleted from %{tables} on the %{database} database is more than a day behind. Before you upgrade, contact GitLab Support.',
    ),
    lfk_backlog_incomplete: s__(
      'DatabaseDiagnostics|Some backlog queries on the %{database} database timed out, so the result for this database is incomplete. Run the check again. If the queries keep timing out, contact GitLab Support.',
    ),
  },
  inject: ['runLfkBacklogCheckUrl', 'lfkBacklogCheckResultsUrl'],
  data() {
    return {
      isLoading: false,
      dbDiagnostics: null,
      error: null,
      fetchRetryIds: [],
      retryAttempts: 0,
      jobId: null,
      previousJobId: null,
    };
  },
  computed: {
    formattedLastRunAt() {
      if (!this.dbDiagnostics?.metadata?.last_run_at) return '';

      const timestamp = localeDateFormat.asDateTime.format(
        new Date(this.dbDiagnostics.metadata.last_run_at),
      );

      return sprintf(s__('DatabaseDiagnostics|Last checked: %{timestamp}'), { timestamp });
    },
    hasDbDiagnostics() {
      return Boolean(this.dbDiagnostics?.connections);
    },
    // During an upgrade, a node on the previous version can answer with a result that has no findings.
    findings() {
      return this.dbDiagnostics?.findings ?? [];
    },
  },
  created() {
    this.fetchDbDiagnostics();
  },
  beforeUnmount() {
    this.clearFetchRetries();
  },
  methods: {
    async fetchDbDiagnostics({ retry = false } = {}) {
      this.isLoading = true;
      this.error = null;

      try {
        const { data } = await axios.get(this.lfkBacklogCheckResultsUrl);

        if (!isResultOfJob(data, this.jobId, this.previousJobId)) {
          this.retryFetchDbDiagnostics();
          return;
        }

        this.jobId = null;
        this.previousJobId = null;

        if (data?.error) {
          // The worker caches a { error, message } payload on failure, served with a 200.
          this.dbDiagnostics = null;
          this.error = data.message;
        } else if (data?.connections) {
          this.dbDiagnostics = data;
        }
        this.isLoading = false;
      } catch (error) {
        if (error.response?.status === HTTP_STATUS_NOT_FOUND) {
          if (retry) {
            this.retryFetchDbDiagnostics();
          } else {
            this.isLoading = false;
          }
        } else {
          this.clearFetchRetries();
          this.error =
            error.response?.data?.error ?? __('An error occurred while fetching results');
        }
      }
    },
    retryFetchDbDiagnostics() {
      if (this.retryAttempts >= this.$options.maxRetryAttempts) {
        this.clearFetchRetries();
        this.error = s__(
          'DatabaseDiagnostics|The database diagnostic job is taking longer than expected. You can check back later or try running it again.',
        );
      } else {
        this.retryAttempts += 1;
        this.fetchRetryIds.push(
          setTimeout(() => this.fetchDbDiagnostics({ retry: true }), this.$options.retryIntervalMs),
        );
      }
    },
    async runDatabaseDiagnostics() {
      this.isLoading = true;
      this.error = null;
      this.retryAttempts = 0;

      try {
        const { data } = await axios.post(this.runLfkBacklogCheckUrl);
        this.jobId = data?.job_id ?? null;
        this.previousJobId = data?.previous_job_id ?? null;
        await this.fetchDbDiagnostics({ retry: true });
      } catch (error) {
        this.clearFetchRetries();
        this.error =
          error.response?.data?.error ??
          s__('DatabaseDiagnostics|An error occurred while starting diagnostics');
      }
    },
    severityVariant,
    // The backend sorts findings worst first, so the first one for the database is its worst.
    connectionSeverity(connectionName) {
      return this.findings.find((finding) => finding.database === connectionName)?.severity ?? null;
    },
    // During an upgrade, a node on the next version can answer with a code that has no message here.
    // A result from the previous version, cached or from another node, has a stale finding per table.
    findingMessage({ code, database, parent_tables: parentTables, parent_table: parentTable }) {
      const message = this.$options.findingMessages[code];
      const tables = parentTables
        ? createListFormat({ type: 'conjunction' }).format(parentTables)
        : parentTable;

      return message ? sprintf(message, { tables, database }) : code;
    },
    clearFetchRetries() {
      this.fetchRetryIds.forEach(clearTimeout);

      this.fetchRetryIds = [];
      this.isLoading = false;
      this.retryAttempts = 0;
      this.jobId = null;
      this.previousJobId = null;
    },
  },
};
</script>

<template>
  <main>
    <section class="gl-mb-5">
      <h2 data-testid="title">
        {{ s__('DatabaseDiagnostics|Loose foreign keys cleanup backlog') }}
      </h2>
      <p>
        {{
          s__(
            'DatabaseDiagnostics|Detect loose foreign key deleted records that are not being cleaned up. A growing backlog, especially an old one, can eventually break database migrations.',
          )
        }}
      </p>
      <p v-if="formattedLastRunAt" class="gl-text-sm gl-text-subtle" data-testid="last-run">
        {{ formattedLastRunAt }}
      </p>

      <gl-button
        :disabled="isLoading"
        data-testid="run-diagnostics-button"
        @click="runDatabaseDiagnostics"
      >
        {{ s__('DatabaseDiagnostics|Run backlog check') }}
      </gl-button>
    </section>

    <p v-if="isLoading">
      <gl-skeleton-loader>
        <rect style="width: 100%" height="20" y="0" />
        <rect style="width: 100%" height="15" y="25" />
        <rect style="width: 100%" height="5" y="50" />
        <rect style="width: 100%" height="5" y="60" />
      </gl-skeleton-loader>
    </p>

    <gl-alert v-else-if="error" variant="danger" data-testid="error-alert" @dismiss="error = null">
      {{ error }}
    </gl-alert>

    <template v-else-if="hasDbDiagnostics">
      <gl-alert
        v-for="(finding, index) in findings"
        :key="`${finding.code}-${index}`"
        :variant="severityVariant(finding.severity)"
        :dismissible="false"
        class="gl-mb-4"
        :data-testid="`lfk-finding-${finding.code}`"
      >
        {{ findingMessage(finding) }}
      </gl-alert>

      <lfk-backlog-results
        v-for="(backlog, connectionName) in dbDiagnostics.connections"
        :key="connectionName"
        :connection-name="connectionName"
        :backlog="backlog"
        :severity="connectionSeverity(connectionName)"
      />
    </template>
  </main>
</template>
