<script>
import {
  GlAlert,
  GlBadge,
  GlButton,
  GlLoadingIcon,
  GlTableLite,
  GlTooltipDirective,
} from '@gitlab/ui';
import { formatNumber, s__, sprintf } from '~/locale';
import ClipboardButton from '~/vue_shared/components/clipboard_button.vue';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import UserDate from '~/vue_shared/components/user_date.vue';
import {
  MIGRATION_ITEM_STATE_CREATED,
  MIGRATION_ITEM_STATE_FAILED,
  MIGRATION_RUN_CREATED_SUMMARY,
  MIGRATION_RUN_FINISHED_TITLE,
  MIGRATION_RUN_STATE_INTERRUPTED,
  MIGRATION_RUN_STATE_RUNNING,
  MIGRATION_RUN_STOPPED_MESSAGE,
  MIGRATION_RUN_STOPPED_TITLE,
} from '../../constants';
import { ciVariableSecretYaml } from '../../utils';

// A retry of these fails again until the user fixes the cause.
const FAILURE_TOOLTIPS = {
  SECRET_EXISTS: s__(
    'SecretsManagerMigration|A secret with this name already exists. Delete that secret, then retry, or create the secret manually with another name.',
  ),
  VARIABLE_CHANGED: s__(
    'SecretsManagerMigration|The variable or the protected branch of the secret was deleted or changed after you selected it. If the variable still exists, undo the change, then retry, or import the variable again.',
  ),
};

export default {
  name: 'CreateSecretsStep',
  components: {
    ClipboardButton,
    CrudComponent,
    GlAlert,
    GlBadge,
    GlButton,
    GlLoadingIcon,
    GlTableLite,
    UserDate,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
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
    hasError: {
      type: Boolean,
      required: false,
      default: false,
    },
    isRetrying: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['retry'],
  computed: {
    fields() {
      return [
        {
          key: 'secretName',
          label: s__('SecretsManagerMigration|Secret name'),
          thClass: 'gl-w-2/5',
          isRowHeader: true,
        },
        { key: 'state', label: s__('SecretsManagerMigration|Status') },
        { key: 'createdOn', label: s__('SecretsManagerMigration|Created on') },
      ];
    },
    items() {
      return this.run?.items?.nodes ?? null;
    },
    isInterrupted() {
      return this.run?.state === MIGRATION_RUN_STATE_INTERRUPTED;
    },
    isFinished() {
      return (
        Boolean(this.run) && !this.isInterrupted && this.run.state !== MIGRATION_RUN_STATE_RUNNING
      );
    },
    title() {
      if (this.isInterrupted) return MIGRATION_RUN_STOPPED_TITLE;
      if (this.isFinished) return MIGRATION_RUN_FINISHED_TITLE;

      return s__('SecretsManagerMigration|Creating secrets');
    },
    // RetryService refuses while the run creates secrets, so Retry waits until it stops.
    canRetry() {
      return (
        this.canCreateSecret &&
        Boolean(this.run) &&
        this.run.state !== MIGRATION_RUN_STATE_RUNNING &&
        !this.isRetrying
      );
    },
    description() {
      if (this.isInterrupted) return MIGRATION_RUN_STOPPED_MESSAGE;
      if (this.isFinished) return '';

      return s__(
        'SecretsManagerMigration|Check the progress below. Leaving this page will not interrupt secret creation.',
      );
    },
    summary() {
      const { waitingCount, createdCount, failedCount } = this.run;
      const counts = {
        created: formatNumber(createdCount),
        total: formatNumber(waitingCount + createdCount + failedCount),
        failed: formatNumber(failedCount),
      };

      return failedCount
        ? sprintf(
            s__('SecretsManagerMigration|%{created} of %{total} created, %{failed} failed'),
            counts,
          )
        : sprintf(MIGRATION_RUN_CREATED_SUMMARY, counts);
    },
  },
  methods: {
    ciVariableSecretYaml,
    isCreated(item) {
      return item.state === MIGRATION_ITEM_STATE_CREATED;
    },
    isFailed(item) {
      return item.state === MIGRATION_ITEM_STATE_FAILED;
    },
    failureTooltip({ failureReason }) {
      return (
        FAILURE_TOOLTIPS[failureReason] ??
        s__(
          'SecretsManagerMigration|Secret creation failed. Retry, and if it keeps failing, create the secret manually.',
        )
      );
    },
    retryLabel(item) {
      return sprintf(s__('SecretsManagerMigration|Retry %{name}'), { name: item.secretName });
    },
    copyTitle(item) {
      return sprintf(s__('SecretsManagerMigration|Copy YAML snippet for %{name}'), {
        name: item.secretName,
      });
    },
  },
};
</script>

<template>
  <div>
    <gl-alert v-if="hasError" variant="danger" :dismissible="false" class="gl-mb-5">
      {{
        s__(
          'SecretsManagerMigration|Could not load the import progress. Reload the page to try again.',
        )
      }}
    </gl-alert>
    <crud-component
      v-if="items || !hasError"
      :title="title"
      :description="description"
      :is-loading="!items"
    >
      <template v-if="run" #actions>
        <span class="gl-text-sm gl-text-subtle" role="status" data-testid="run-summary">
          {{ summary }}
        </span>
      </template>

      <div class="gl-max-h-62 gl-overflow-y-auto">
        <gl-table-lite
          :fields="fields"
          :items="items"
          :tbody-tr-attr="{ 'data-testid': 'run-item-row' }"
          primary-key="id"
          class="gl-mb-0"
          stacked="md"
          sticky-header
          fixed
        >
          <template #cell(secretName)="{ item }">
            <div class="gl-flex gl-flex-wrap gl-items-center gl-gap-3">
              <span class="gl-break-all">{{ item.secretName }}</span>
              <clipboard-button
                v-if="isCreated(item)"
                :text="ciVariableSecretYaml(item)"
                :title="copyTitle(item)"
                icon=""
                variant="link"
                size="small"
                class="!gl-text-sm"
              >
                {{ s__('SecretsManagerMigration|Copy YAML snippet') }}
              </clipboard-button>
            </div>
          </template>

          <template #cell(state)="{ item }">
            <gl-badge v-if="isCreated(item)" variant="success" icon="check-circle-filled">
              {{ s__('SecretsManagerMigration|Created') }}
            </gl-badge>
            <span v-else-if="isFailed(item)" class="gl-flex gl-items-center gl-gap-3">
              <button
                v-gl-tooltip
                type="button"
                class="gl-border-0 gl-bg-transparent gl-p-0 gl-leading-0"
                :title="failureTooltip(item)"
                data-testid="failed-badge"
              >
                <gl-badge variant="danger" icon="warning-solid">
                  {{ s__('SecretsManagerMigration|Failed') }}
                </gl-badge>
              </button>
              <gl-button
                v-if="canRetry"
                v-gl-tooltip
                category="tertiary"
                size="small"
                icon="retry"
                :title="s__('SecretsManagerMigration|Retry')"
                :aria-label="retryLabel(item)"
                data-testid="retry-button"
                @click="$emit('retry', item)"
              />
            </span>
            <gl-badge v-else-if="isInterrupted" variant="neutral">
              {{ s__('SecretsManagerMigration|Not created') }}
            </gl-badge>
            <gl-badge v-else variant="neutral">
              <gl-loading-icon size="sm" inline aria-hidden="true" class="gl-mr-1" />
              {{ s__('SecretsManagerMigration|Creation in progress') }}
            </gl-badge>
          </template>

          <template #cell(createdOn)="{ item }">
            <user-date v-if="isCreated(item)" :date="item.updatedAt" />
          </template>
        </gl-table-lite>
      </div>
    </crud-component>
  </div>
</template>
