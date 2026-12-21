<script>
import { GlBadge, GlLink, GlTableLite } from '@gitlab/ui';
import { s__, sprintf } from '~/locale';
import { helpPagePath } from '~/helpers/help_page_helper';
import { adminBackgroundMigrationPath } from '~/lib/utils/path_helpers/instance_admin';
import { severityVariant } from '../utils';
import DiagnosticsSection from './diagnostics_section.vue';

// Gitlab::Database::Diagnostics::Checks::BatchedBackgroundMigrations statuses.
const STATUS_FAILED = 'failed';
const STATUS_PAUSED = 'paused';
const STATUS_ACTIVE = 'active';
const STATUS_FINALIZING = 'finalizing';

const STATUS_SEVERITIES = { [STATUS_FAILED]: 'error' };

const BATCHED_BACKGROUND_MIGRATIONS_DOCS_URL = helpPagePath(
  'administration/postgresql/diagnostics',
  {
    anchor: 'batched-background-migrations-check',
  },
);

export default {
  name: 'DbBatchedBackgroundMigrationsSection',
  components: { GlBadge, GlLink, GlTableLite, DiagnosticsSection },
  props: {
    batchedBackgroundMigrations: {
      type: Object,
      required: true,
    },
    dbName: {
      type: String,
      required: true,
    },
  },
  computed: {
    findings() {
      return this.batchedBackgroundMigrations.findings || [];
    },
    // Rows arrive failed first, then by id, so no ordering is applied here.
    migrations() {
      return this.batchedBackgroundMigrations.migrations || [];
    },
    hasMigrations() {
      return this.migrations.length > 0;
    },
    cappedNote() {
      return sprintf(
        s__(
          'DatabaseDiagnostics|Only the first %{count} migrations are listed. The findings above count every migration.',
        ),
        { count: this.migrations.length },
      );
    },
  },
  methods: {
    // The ID is the value the gitlab:background_migrations:execute task takes: <database>_<id>.
    migrationId(item) {
      return `${this.dbName}_${item.id}`;
    },
    migrationPath(item) {
      return adminBackgroundMigrationPath(item.id, { database: this.dbName });
    },
    statusVariant(status) {
      return severityVariant(STATUS_SEVERITIES[status]);
    },
    statusLabel(status) {
      switch (status) {
        case STATUS_FAILED:
          return s__('DatabaseDiagnostics|Failed');
        case STATUS_PAUSED:
          return s__('DatabaseDiagnostics|Paused');
        case STATUS_ACTIVE:
          return s__('DatabaseDiagnostics|Active');
        case STATUS_FINALIZING:
          return s__('DatabaseDiagnostics|Finalizing');
        default:
          return status;
      }
    },
  },
  fields: [
    { key: 'id', label: s__('DatabaseDiagnostics|ID') },
    { key: 'job_class_name', label: s__('DatabaseDiagnostics|Job class') },
    { key: 'table_name', label: s__('DatabaseDiagnostics|Table') },
    { key: 'column_name', label: s__('DatabaseDiagnostics|Column') },
    { key: 'status', label: s__('DatabaseDiagnostics|Status') },
  ],
  batchedBackgroundMigrationsDocsUrl: BATCHED_BACKGROUND_MIGRATIONS_DOCS_URL,
};
</script>

<template>
  <section>
    <diagnostics-section
      :title="s__('DatabaseDiagnostics|Batched background migrations')"
      :severity="batchedBackgroundMigrations.severity"
      :findings="findings"
      testid-prefix="batched-background-migrations"
    >
      <template v-if="hasMigrations">
        <p class="gl-text-sm gl-text-subtle">
          {{
            s__(
              'DatabaseDiagnostics|Batched background migrations that failed or are not finished on this database. Failed migrations are listed first.',
            )
          }}
        </p>

        <gl-table-lite
          :items="migrations"
          :fields="$options.fields"
          stacked="md"
          data-testid="batched-background-migrations-table"
        >
          <template #cell(id)="{ item }">
            <gl-link :href="migrationPath(item)">
              <code>{{ migrationId(item) }}</code>
            </gl-link>
          </template>

          <template #cell(status)="{ item }">
            <gl-badge
              :variant="statusVariant(item.status)"
              :data-testid="`batched-background-migrations-status-${item.status}`"
            >
              {{ statusLabel(item.status) }}
            </gl-badge>
          </template>
        </gl-table-lite>

        <p
          v-if="batchedBackgroundMigrations.migrations_capped"
          class="gl-mt-3 gl-text-sm gl-text-subtle"
          data-testid="batched-background-migrations-capped"
        >
          {{ cappedNote }}
        </p>
      </template>

      <p
        v-else-if="!findings.length"
        class="gl-text-sm gl-text-subtle"
        data-testid="batched-background-migrations-empty"
      >
        {{ s__('DatabaseDiagnostics|All batched background migrations have finished.') }}
      </p>

      <p class="gl-mt-3 gl-text-sm">
        <gl-link :href="$options.batchedBackgroundMigrationsDocsUrl" target="_blank">{{
          s__('DatabaseDiagnostics|Learn more about batched background migrations.')
        }}</gl-link>
      </p>
    </diagnostics-section>
  </section>
</template>
