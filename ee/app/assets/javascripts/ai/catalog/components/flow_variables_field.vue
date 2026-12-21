<script>
import {
  GlBadge,
  GlButton,
  GlDisclosureDropdown,
  GlSprintf,
  GlTable,
  GlToastMixin,
} from '@gitlab/ui';
import { __, s__, sprintf } from '~/locale';
import { createAlert } from '~/alert';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import ConfirmActionModal from '~/vue_shared/components/confirm_action_modal.vue';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import updateItemConsumerVariables from '../graphql/mutations/update_ai_catalog_item_consumer_variables.mutation.graphql';
import aiCatalogFlowQuery from '../graphql/queries/ai_catalog_flow.query.graphql';
import FlowVariableModal from './flow_variable_modal.vue';

const SERVER_ERROR_PREFIX = /^Variables (key|value) /;
const KEY_ERROR_PREFIX = /^Variables key /;
// Keep in sync with Ai::Catalog::ItemConsumerVariable::MAX_VARIABLES_PER_CONSUMER.
const MAX_VARIABLES = 20;

const toFieldError = (message) =>
  message.replace(
    SERVER_ERROR_PREFIX,
    (_, field) => `${field === 'key' ? __('Key') : __('Value')} `,
  );

export default {
  name: 'FlowVariablesField',
  components: {
    ConfirmActionModal,
    CrudComponent,
    FlowVariableModal,
    GlBadge,
    GlButton,
    GlDisclosureDropdown,
    GlSprintf,
    GlTable,
    TimeAgoTooltip,
  },
  mixins: [GlToastMixin],
  props: {
    configuration: {
      type: Object,
      required: true,
    },
    flowName: {
      type: String,
      required: true,
    },
  },
  data() {
    return {
      modalVariable: null,
      isModalVisible: false,
      variableToDelete: null,
      isSaving: false,
      serverErrors: [],
      keyServerErrors: [],
      existingKeys: [],
    };
  },
  computed: {
    variables() {
      return [...(this.configuration.variables ?? [])].sort((a, b) => a.key.localeCompare(b.key));
    },
    canEdit() {
      return Boolean(this.configuration.userPermissions?.adminAiCatalogItemConsumer);
    },
    atLimit() {
      return this.variables.length >= MAX_VARIABLES;
    },
    fields() {
      const fields = [
        { key: 'key', label: __('Key') },
        { key: 'value', label: __('Value') },
        { key: 'updatedAt', label: __('Last updated') },
      ];
      if (this.canEdit) {
        fields.push({
          key: 'actions',
          label: __('Actions'),
          thClass: 'gl-sr-only',
          tdClass: 'gl-text-right',
        });
      }
      return fields;
    },
  },
  methods: {
    actionItems(variable) {
      return [
        { text: __('Edit'), action: () => this.openEdit(variable) },
        {
          text: __('Delete'),
          variant: 'danger',
          action: () => {
            this.variableToDelete = variable;
          },
        },
      ];
    },
    actionsLabel(variable) {
      return sprintf(s__('AICatalog|Actions for %{key}'), { key: variable.key });
    },
    openAdd() {
      this.openModal(null);
    },
    openEdit(variable) {
      this.openModal(variable);
    },
    openModal(variable) {
      this.modalVariable = variable;
      this.existingKeys = this.variables
        .filter((existing) => existing.id !== variable?.id)
        .map((existing) => existing.key);
      this.serverErrors = [];
      this.keyServerErrors = [];
      this.isModalVisible = true;
    },
    closeModal() {
      this.isModalVisible = false;
      this.serverErrors = [];
      this.keyServerErrors = [];
    },
    async mutate(variables) {
      const { data } = await this.$apollo.mutate({
        mutation: updateItemConsumerVariables,
        variables: { id: this.configuration.id, variables },
      });
      const errors = data?.aiCatalogItemConsumerUpdate?.errors ?? [];
      if (!errors.length) await this.refreshFlow();
      return errors;
    },
    async refreshFlow() {
      try {
        await this.$apollo.getClient().refetchQueries({ include: [aiCatalogFlowQuery] });
      } catch (error) {
        Sentry.captureException(error);
      }
    },
    async saveVariable(input) {
      this.isSaving = true;
      this.serverErrors = [];
      this.keyServerErrors = [];
      try {
        const errors = await this.mutate([input]);
        if (errors.length) {
          this.keyServerErrors = errors
            .filter((error) => KEY_ERROR_PREFIX.test(error))
            .map((error) => toFieldError(error));
          this.serverErrors = errors
            .filter((error) => !KEY_ERROR_PREFIX.test(error))
            .map((error) => toFieldError(error));
          return;
        }
        this.isModalVisible = false;
        this.$toast.show(
          input.id ? s__('AICatalog|Variable updated.') : s__('AICatalog|Variable added.'),
        );
      } catch (error) {
        Sentry.captureException(error);
        this.serverErrors = [s__('AICatalog|The variable could not be saved. Try again.')];
      } finally {
        this.isSaving = false;
      }
    },
    async deleteVariable() {
      const variable = this.variableToDelete;
      let errors;
      try {
        errors = await this.mutate([{ id: variable.id, destroy: true }]);
      } catch (error) {
        Sentry.captureException(error);
        throw s__('AICatalog|The variable could not be deleted. Try again.');
      }
      if (errors.length) {
        createAlert({ message: errors.map((error) => toFieldError(error)).join(' ') });
        return;
      }
      this.$toast.show(s__('AICatalog|Variable deleted.'));
    },
  },
};
</script>

<template>
  <div>
    <crud-component
      :title="s__('AICatalog|Variables')"
      :count="variables.length"
      :description="
        s__(
          'AICatalog|Only this flow in this project receives these variables. To use one credential in several flows, store it in Secrets Manager.',
        )
      "
      title-tag="h3"
      body-class="!gl-p-0"
      data-testid="flow-variables-field"
    >
      <template v-if="canEdit" #actions>
        <span v-if="atLimit" class="gl-text-sm gl-text-subtle" data-testid="variables-limit">
          {{ s__('AICatalog|You can add up to 20 variables.') }}
        </span>
        <gl-button
          size="small"
          :disabled="atLimit"
          data-testid="add-variable-button"
          @click="openAdd"
        >
          {{ s__('AICatalog|Add variable') }}
        </gl-button>
      </template>

      <template v-if="!variables.length" #empty>
        <p class="gl-m-0 gl-p-5">
          {{
            s__(
              'AICatalog|No variables yet. Add the API keys, tokens, and settings this flow needs to work with other services.',
            )
          }}
        </p>
      </template>

      <gl-table :items="variables" :fields="fields" stacked="md" class="gl-mb-0">
        <template #cell(key)="{ item }">
          <span class="gl-font-monospace gl-font-bold" data-testid="variable-key">
            {{ item.key }}
          </span>
        </template>
        <template #cell(value)="{ item }">
          <div class="gl-flex gl-items-center gl-gap-2">
            <template v-if="item.masked">
              <span class="gl-font-monospace gl-text-subtle" aria-hidden="true">*****</span>
              <gl-badge variant="neutral">{{ s__('AICatalog|Masked') }}</gl-badge>
            </template>
            <span v-else class="gl-break-all gl-font-monospace" data-testid="variable-value">
              {{ item.value }}
            </span>
          </div>
        </template>
        <template #cell(updatedAt)="{ item }">
          <time-ago-tooltip :time="item.updatedAt" class="gl-text-subtle" />
        </template>
        <template #cell(actions)="{ item }">
          <gl-disclosure-dropdown
            :items="actionItems(item)"
            :toggle-text="actionsLabel(item)"
            icon="ellipsis_v"
            category="tertiary"
            placement="bottom-end"
            text-sr-only
            no-caret
          />
        </template>
      </gl-table>
    </crud-component>

    <flow-variable-modal
      :visible="isModalVisible"
      :variable="modalVariable"
      :existing-keys="existingKeys"
      :server-errors="serverErrors"
      :key-server-errors="keyServerErrors"
      :loading="isSaving"
      @submit="saveVariable"
      @hidden="closeModal"
    />

    <confirm-action-modal
      v-if="variableToDelete"
      modal-id="delete-flow-variable-modal"
      variant="danger"
      :title="s__('AICatalog|Delete variable')"
      :action-text="s__('AICatalog|Delete variable')"
      :action-fn="deleteVariable"
      @close="variableToDelete = null"
    >
      <gl-sprintf
        :message="
          s__(
            'AICatalog|Do you want to delete the variable %{key}? Runs of %{flow} that use it can fail.',
          )
        "
      >
        <template #key>
          <strong>{{ variableToDelete.key }}</strong>
        </template>
        <template #flow>{{ flowName }}</template>
      </gl-sprintf>
    </confirm-action-modal>
  </div>
</template>
