<script>
import { GlAlert, GlFormCheckbox, GlTableLite } from '@gitlab/ui';
import { formatNumber, n__, s__, sprintf } from '~/locale';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import { convertEnvironmentScope } from '~/ci/common/private/ci_environments_dropdown';
import {
  ALL_BRANCHES_TOGGLE_TEXT,
  MIGRATION_MAX_VARIABLES,
  MIGRATION_REASON_HIDDEN,
  MIGRATION_REASON_MASKED,
  MIGRATION_REASON_SECRET_DETECTION_RULE,
} from '../../constants';
import { migrationSelectionLimit } from '../../utils';

export default {
  name: 'SelectVariablesStep',
  components: {
    CrudComponent,
    GlAlert,
    GlFormCheckbox,
    GlTableLite,
  },
  props: {
    candidates: {
      type: Array,
      required: true,
    },
    count: {
      type: Number,
      required: true,
    },
    selectedIds: {
      type: Array,
      required: true,
    },
    // Null when the project has no secrets limit.
    remainingSecrets: {
      type: Number,
      required: false,
      default: null,
    },
    isLoading: {
      type: Boolean,
      required: false,
      default: false,
    },
    isScanning: {
      type: Boolean,
      required: false,
      default: false,
    },
    isScanFailed: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['select'],
  computed: {
    fields() {
      return [
        { key: 'select', label: '', thClass: 'gl-w-1/12', tdClass: 'gl-align-middle' },
        {
          key: 'key',
          label: s__('SecretsManagerMigration|Variable key'),
          thClass: 'gl-w-2/5',
          isRowHeader: true,
        },
        {
          key: 'environment',
          label: s__('SecretsManagerMigration|Environments'),
          thClass: 'gl-w-1/5',
        },
        { key: 'branches', label: s__('SecretsManagerMigration|Branches') },
      ];
    },
    selectedCount() {
      return this.candidates.filter((candidate) => this.isSelected(candidate)).length;
    },
    isSomeSelected() {
      return this.selectedCount > 0 && this.selectedCount < this.candidates.length;
    },
    selectionLimit() {
      return migrationSelectionLimit(this.remainingSecrets);
    },
    // Uses the API's count, because the page lists at most MIGRATION_MAX_VARIABLES candidates.
    limitMessage() {
      if (this.isLoading || this.count <= this.selectionLimit) return '';

      if (this.selectionLimit === 0) {
        return s__(
          "SecretsManagerMigration|This project can't store more secrets, so you can't select variables to import.",
        );
      }

      if (this.selectionLimit === this.remainingSecrets) {
        return sprintf(
          n__(
            "SecretsManagerMigration|This project can store up to %{count} new secret, so you can't select more variables to import.",
            "SecretsManagerMigration|This project can store up to %{count} new secrets, so you can't select more variables to import.",
            this.remainingSecrets,
          ),
          { count: formatNumber(this.remainingSecrets) },
        );
      }

      return sprintf(
        n__(
          'SecretsManagerMigration|You can import up to %{count} variable at a time, so only the newest %{count} is listed.',
          'SecretsManagerMigration|You can import up to %{count} variables at a time, so only the newest %{count} are listed.',
          MIGRATION_MAX_VARIABLES,
        ),
        { count: formatNumber(MIGRATION_MAX_VARIABLES) },
      );
    },
    description() {
      if (this.isLoading) {
        return s__(
          'SecretsManagerMigration|Checking your CI/CD variables for potential secrets. This can take a minute.',
        );
      }

      return sprintf(
        n__(
          'SecretsManagerMigration|%{count} of your project variables looks like it could be a secret.',
          'SecretsManagerMigration|%{count} of your project variables look like they could be secrets.',
          this.count,
        ),
        { count: formatNumber(this.count) },
      );
    },
    scanNotice() {
      if (this.isScanning) {
        return s__(
          'SecretsManagerMigration|The check for secrets in variable values has not finished, so some variables might be missing from this list.',
        );
      }
      if (this.isScanFailed) {
        return s__(
          'SecretsManagerMigration|The check for secrets in variable values failed, so some variables might be missing from this list.',
        );
      }
      return '';
    },
    emptyText() {
      return [s__('SecretsManagerMigration|No potential secrets found.'), this.scanNotice]
        .filter(Boolean)
        .join(' ');
    },
    loadedStatus() {
      if (this.isLoading) return '';

      return [this.description, this.scanNotice].filter(Boolean).join(' ');
    },
    selectedText() {
      return sprintf(s__('SecretsManagerMigration|%{selected} out of %{total} selected'), {
        selected: formatNumber(this.selectedCount),
        total: formatNumber(this.candidates.length),
      });
    },
  },
  methods: {
    isSelected(candidate) {
      return this.selectedIds.includes(candidate.variable.id);
    },
    canSelect(candidate) {
      return this.isSelected(candidate) || this.selectedCount < this.selectionLimit;
    },
    toggle(candidate, checked) {
      const { id } = candidate.variable;
      const otherIds = this.selectedIds.filter((selectedId) => selectedId !== id);
      this.$emit('select', checked ? [...otherIds, id] : otherIds);
    },
    toggleAll(checked) {
      if (!checked) {
        this.$emit('select', []);
        return;
      }

      const unselectedIds = this.candidates
        .filter((candidate) => !this.isSelected(candidate))
        .map(({ variable }) => variable.id);
      this.$emit('select', [
        ...this.selectedIds,
        ...unselectedIds.slice(0, this.selectionLimit - this.selectedCount),
      ]);
    },
    environmentText({ variable }) {
      return convertEnvironmentScope(variable.environmentScope);
    },
    branchesText({ variable }) {
      return variable.protected
        ? s__('SecretsManagerMigration|Protected only')
        : ALL_BRANCHES_TOGGLE_TEXT;
    },
    reasonText({ reasons, variable }) {
      const kinds = reasons.map(({ kind }) => kind);

      if (kinds.includes(MIGRATION_REASON_HIDDEN)) {
        return variable.protected
          ? s__('SecretsManagerMigration|Protected and hidden')
          : s__('SecretsManagerMigration|The value is hidden');
      }

      if (kinds.includes(MIGRATION_REASON_MASKED)) {
        return variable.protected
          ? s__('SecretsManagerMigration|Protected and masked')
          : s__('SecretsManagerMigration|The value is masked');
      }

      if (kinds.includes(MIGRATION_REASON_SECRET_DETECTION_RULE)) {
        return variable.protected
          ? s__('SecretsManagerMigration|Protected, and the value looks like a secret')
          : s__('SecretsManagerMigration|The value looks like a secret');
      }

      return '';
    },
    selectLabel(candidate) {
      return sprintf(s__('SecretsManagerMigration|Select variable %{key}, %{environment}'), {
        key: candidate.variable.key,
        environment: this.environmentText(candidate),
      });
    },
  },
};
</script>

<template>
  <div>
    <gl-alert
      v-if="limitMessage"
      variant="warning"
      :dismissible="false"
      class="gl-mb-5"
      data-testid="selection-limit-alert"
    >
      {{ limitMessage }}
    </gl-alert>
    <crud-component
      :title="s__('SecretsManagerMigration|Select potential secrets')"
      :description="description"
      :is-loading="isLoading"
      is-collapsible
    >
      <template v-if="!isLoading" #actions>
        <span class="gl-text-sm gl-text-subtle" data-testid="selected-count">{{
          selectedText
        }}</span>
      </template>

      <template v-if="!candidates.length" #empty>
        {{ emptyText }}
      </template>

      <div
        v-if="scanNotice"
        class="gl-border-b gl-px-5 gl-py-3 gl-text-sm gl-text-subtle"
        data-testid="scan-status"
      >
        {{ scanNotice }}
      </div>

      <!-- The row checkboxes have z-index 1, so the sticky header row sits above them. -->
      <div class="gl-max-h-62 gl-overflow-y-auto" data-testid="candidates-scroll-area">
        <gl-table-lite
          :fields="fields"
          :items="candidates"
          :tbody-tr-attr="{ 'data-testid': 'candidate-row' }"
          thead-tr-class="gl-z-2"
          class="gl-mb-0"
          stacked="md"
          sticky-header
          fixed
        >
          <template #head(select)>
            <gl-form-checkbox
              :checked="selectedCount > 0"
              :indeterminate="isSomeSelected"
              :disabled="!candidates.length || selectionLimit === 0"
              :aria-label="s__('SecretsManagerMigration|Select all potential secrets')"
              @change="toggleAll"
            />
          </template>

          <template #cell(select)="{ item }">
            <gl-form-checkbox
              :checked="isSelected(item)"
              :disabled="!canSelect(item)"
              :aria-label="selectLabel(item)"
              @change="toggle(item, $event)"
            />
          </template>

          <template #cell(key)="{ item }">
            <span class="gl-break-all">{{ item.variable.key }}</span>
            <p v-if="reasonText(item)" class="gl-mb-0 gl-text-sm gl-text-subtle">
              {{ reasonText(item) }}
            </p>
          </template>

          <template #cell(environment)="{ item }">
            {{ environmentText(item) }}
          </template>

          <template #cell(branches)="{ item }">
            {{ branchesText(item) }}
          </template>
        </gl-table-lite>
      </div>
    </crud-component>
    <!-- Outside the card, so it stays mounted while loading: screen readers can skip a status that mounts with its text. -->
    <div class="gl-sr-only" role="status" data-testid="loaded-status">
      {{ loadedStatus }}
    </div>
  </div>
</template>
