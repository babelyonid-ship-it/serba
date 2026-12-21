<script>
import { GlBadge, GlFormGroup, GlFormInput, GlLabel, GlTableLite } from '@gitlab/ui';
import { __, s__, sprintf } from '~/locale';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import { convertEnvironmentScope } from '~/ci/common/private/ci_environments_dropdown';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import {
  ALL_BRANCHES_TOGGLE_TEXT,
  SCOPED_LABEL_COLOR,
  SECRET_NAME_MAX_LENGTH,
} from '../../constants';
import SecretBranchListbox from './secret_branch_listbox.vue';

export default {
  name: 'ReviewVariablesStep',
  components: {
    CrudComponent,
    GlBadge,
    GlFormGroup,
    GlFormInput,
    GlLabel,
    GlTableLite,
    SecretBranchListbox,
  },
  props: {
    rows: {
      type: Array,
      required: true,
    },
    branchOptions: {
      type: Array,
      required: true,
    },
    errors: {
      type: Object,
      required: true,
    },
  },
  emits: ['update-name', 'update-branch'],
  computed: {
    fields() {
      return [
        {
          key: 'key',
          label: s__('SecretsManagerMigration|Variable key'),
          thClass: 'gl-w-1/4',
          isRowHeader: true,
        },
        {
          key: 'secretName',
          label: s__('SecretsManagerMigration|Secret name'),
          thClass: 'gl-w-1/3',
        },
        { key: 'branches', label: s__('SecretsManagerMigration|Branches') },
        { key: 'jobNames', label: s__('SecretsManagerMigration|Pipeline impact') },
      ];
    },
  },
  methods: {
    environmentText(row) {
      return convertEnvironmentScope(row.environmentScope);
    },
    environmentLabel(row) {
      return `${__('env')}::${this.environmentText(row)}`;
    },
    branchBadgeText(row) {
      return row.isProtected
        ? s__('SecretsManagerMigration|Protected only')
        : ALL_BRANCHES_TOGGLE_TEXT;
    },
    inputId(row) {
      return `secret-name-${getIdFromGraphQLId(row.id)}`;
    },
    nameLabel(row) {
      return sprintf(s__('SecretsManagerMigration|Secret name for %{key}, %{environment}'), {
        key: row.key,
        environment: this.environmentText(row),
      });
    },
    hasNumberedDefault(row) {
      return row.defaultName !== row.key;
    },
    nameHelp(row) {
      return this.hasNumberedDefault(row) && !this.errors[row.id]
        ? s__('SecretsManagerMigration|Secret name must be unique.')
        : null;
    },
    nameFeedback(row) {
      return this.errors[row.id]?.message;
    },
    nameState(row) {
      return this.errors[row.id] ? false : null;
    },
  },
  SCOPED_LABEL_COLOR,
  SECRET_NAME_MAX_LENGTH,
};
</script>

<template>
  <crud-component :title="s__('SecretsManagerMigration|Confirm variables')">
    <gl-table-lite
      :fields="fields"
      :items="rows"
      :tbody-tr-attr="{ 'data-testid': 'review-row' }"
      primary-key="id"
      class="gl-mb-0"
      stacked="md"
      fixed
    >
      <template #cell(key)="{ item }">
        <div class="gl-flex gl-flex-col gl-items-start gl-gap-3">
          <span class="gl-break-all">{{ item.key }}</span>
          <div class="gl-flex gl-flex-wrap gl-items-center gl-gap-2">
            <gl-label
              :title="environmentLabel(item)"
              :background-color="$options.SCOPED_LABEL_COLOR"
              scoped
            />
            <gl-badge variant="info" icon="branch" icon-size="sm">
              {{ branchBadgeText(item) }}
            </gl-badge>
          </div>
        </div>
      </template>

      <template #cell(secretName)="{ item }">
        <gl-form-group
          :label="nameLabel(item)"
          :label-for="inputId(item)"
          :description="nameHelp(item)"
          :invalid-feedback="nameFeedback(item)"
          :state="nameState(item)"
          label-sr-only
          class="gl-mb-0"
        >
          <gl-form-input
            :id="inputId(item)"
            :value="item.name"
            :state="nameState(item)"
            :maxlength="$options.SECRET_NAME_MAX_LENGTH"
            autocomplete="off"
            @input="$emit('update-name', { id: item.id, name: $event })"
          />
        </gl-form-group>
      </template>

      <template #cell(branches)="{ item }">
        <secret-branch-listbox
          :branch-options="branchOptions"
          :selected="item.branch"
          :secret-name="item.name.trim() || item.key"
          @select="$emit('update-branch', { id: item.id, branch: $event })"
        />
      </template>

      <template #cell(jobNames)="{ item }">
        <span v-if="!item.jobNames" class="gl-text-subtle">
          {{
            s__("SecretsManagerMigration|Couldn't check the jobs. Reload the page and try again.")
          }}
        </span>
        <ul v-else-if="item.jobNames.length" class="gl-m-0 gl-pl-5" data-testid="job-names">
          <li v-for="job in item.jobNames" :key="job" class="gl-break-all">{{ job }}</li>
        </ul>
        <span v-else class="gl-text-subtle">{{ s__('SecretsManagerMigration|No jobs') }}</span>
      </template>
    </gl-table-lite>
  </crud-component>
</template>
