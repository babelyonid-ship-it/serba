<script>
import {
  GlAlert,
  GlButton,
  GlDisclosureDropdown,
  GlToggle,
  GlToastMixin,
  GlTooltipDirective,
} from '@gitlab/ui';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { __, s__, sprintf } from '~/locale';
import { createAlert } from '~/alert';
import { parseErrorMessage } from '~/lib/utils/error_message';
import glAbilitiesMixin from '~/vue_shared/mixins/gl_abilities_mixin';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import ConfirmActionModal from '~/vue_shared/components/confirm_action_modal.vue';
import FlowTriggerEventTokens from 'ee/ai/duo_agents_platform/components/common/flow_trigger_event_tokens.vue';
import updateAiFlowTrigger from 'ee/ai/duo_agents_platform/graphql/mutations/update_ai_flow_trigger.mutation.graphql';
import deleteAiFlowTrigger from 'ee/ai/duo_agents_platform/graphql/mutations/delete_ai_flow_trigger.mutation.graphql';
import aiCatalogFlowQuery from 'ee/ai/catalog/graphql/queries/ai_catalog_flow.query.graphql';
import aiCatalogProjectConsumerQuery from 'ee/ai/catalog/graphql/queries/ai_catalog_project_consumer.query.graphql';
import AutomationModal from 'ee/ai/duo_agents_platform/pages/flow_triggers/components/automation_modal.vue';
import {
  canCreateAiFlowTriggers,
  canDeleteAiFlowTriggers,
  canUpdateAiFlowTriggers,
} from '../permissions';
import { isAiCatalogItemInheritedInGroup } from '../capabilities';
import { getRegistryItem } from '../item_type_registry';
import AiCatalogItemField from './ai_catalog_item_field.vue';

export default {
  name: 'TriggerFieldEE',
  components: {
    GlAlert,
    GlButton,
    GlDisclosureDropdown,
    GlToggle,
    AutomationModal,
    ConfirmActionModal,
    AiCatalogItemField,
    FlowTriggerEventTokens,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  mixins: [glAbilitiesMixin(), glFeatureFlagsMixin(), GlToastMixin],
  inject: {
    isGroupNamespace: { default: false },
    projectPath: { default: null },
  },
  props: {
    item: {
      type: Object,
      required: true,
    },
  },
  data() {
    return {
      togglingIds: [],
      triggerIdToDelete: null,
      triggerToEdit: null,
      isAddingTrigger: false,
      inheritedConfiguration: null,
    };
  },
  apollo: {
    inheritedConfiguration: {
      query: aiCatalogProjectConsumerQuery,
      skip() {
        return !this.checksInheritedConfiguration;
      },
      variables() {
        return { itemId: this.item.id, fullPath: this.projectPath };
      },
      update(data) {
        const consumer = data.project?.aiCatalogItemConsumerForItem;

        return isAiCatalogItemInheritedInGroup(consumer) ? consumer : null;
      },
      error(error) {
        Sentry.captureException(error);
      },
    },
  },
  computed: {
    itemRegistry() {
      return getRegistryItem(this.item.itemType);
    },
    // A project without its own configuration can inherit one from its top-level group.
    checksInheritedConfiguration() {
      return Boolean(
        !this.isGroupNamespace &&
        !this.item.configurationForProject &&
        this.projectPath &&
        this.glFeatures.aiCatalogGroupInheritedConsumers,
      );
    },
    isVisible() {
      return !this.checksInheritedConfiguration || Boolean(this.inheritedConfiguration);
    },
    isInherited() {
      return Boolean(this.inheritedConfiguration) && !this.item.configurationForProject;
    },
    canManageInherited() {
      return Boolean(this.inheritedConfiguration?.userPermissions?.adminAiCatalogItemConsumer);
    },
    inheritedToggleTooltip() {
      if (!this.isInherited) return null;

      const message = this.canManageInherited
        ? s__('AICatalog|Managed by %{groupName}.')
        : s__('AICatalog|Contact a maintainer of %{groupName} to edit.');

      return sprintf(message, { groupName: this.groupName }, false);
    },
    configuration() {
      if (this.isGroupNamespace) return this.item.configurationForGroup;

      return this.item.configurationForProject ?? this.inheritedConfiguration;
    },
    flowTriggers() {
      return this.configuration?.flowTriggers ?? [];
    },
    itemTypeLabel() {
      return this.itemRegistry.label;
    },
    canCreateTriggers() {
      return canCreateAiFlowTriggers({ glAbilities: this.glAbilities });
    },
    canUpdateTriggers() {
      return canUpdateAiFlowTriggers({ glAbilities: this.glAbilities });
    },
    canDeleteTriggers() {
      return canDeleteAiFlowTriggers({ glAbilities: this.glAbilities });
    },
    noAutomationWarning() {
      const params = { itemType: this.itemTypeLabel, groupName: this.groupName };

      return this.isGroupNamespace
        ? sprintf(
            s__(
              "AICatalog|This %{itemType} is enabled but has no automation, so it won't run in any project in %{groupName}.",
            ),
            params,
            false,
          )
        : sprintf(
            s__(
              "AICatalog|This %{itemType} is enabled but has no automation, so it won't run in this project.",
            ),
            params,
            false,
          );
    },
    groupName() {
      return this.configuration?.group?.fullName;
    },
    catalogItem() {
      const { configuration } = this;
      if (!configuration) return null;

      return {
        id: configuration.id,
        item: {
          id: this.item.id,
          name: this.item.name,
          itemType: this.item.itemType,
          acceptsTriggerGoal: this.item.acceptsTriggerGoal,
          foundationalFlowReference: this.item.foundationalFlowReference,
        },
        parentItemConsumer: null,
      };
    },
  },
  methods: {
    dropdownItems(flowTrigger) {
      if (this.isInherited) {
        return this.canManageInherited
          ? [
              {
                text: sprintf(
                  s__('AICatalog|Edit in %{groupName}'),
                  { groupName: this.groupName },
                  false,
                ),
                href: this.inheritedConfiguration.webPath,
              },
            ]
          : [];
      }

      const editItem = {
        text: __('Edit'),
        action: () => {
          this.triggerToEdit = flowTrigger;
        },
      };
      const deleteItem = {
        text: __('Delete'),
        extraAttrs: { class: '!gl-text-danger' },
        action: () => {
          this.triggerIdToDelete = flowTrigger.id;
        },
      };

      return [
        ...(this.canUpdateTriggers ? [editItem] : []),
        ...(this.canDeleteTriggers ? [deleteItem] : []),
      ];
    },
    isToggling(id) {
      return this.togglingIds.includes(id);
    },
    async toggleTrigger(id, active) {
      this.togglingIds = [...this.togglingIds, id];

      try {
        const { data } = await this.$apollo.mutate({
          mutation: updateAiFlowTrigger,
          variables: { input: { id, active } },
        });

        const { errors } = data.aiFlowTriggerUpdate;

        if (errors.length > 0) {
          createAlert({ message: errors.join(' ') });
          return;
        }

        this.$toast.show(
          active
            ? s__('DuoAgentsPlatform|Automation turned on')
            : s__('DuoAgentsPlatform|Automation turned off'),
        );
      } catch (error) {
        createAlert({
          message: parseErrorMessage(error, s__('DuoAgentsPlatform|Failed to update automation.')),
          error,
          captureError: true,
        });
      } finally {
        this.togglingIds = this.togglingIds.filter((togglingId) => togglingId !== id);
      }
    },
    // The update mutation does not return the name or target, so the cached trigger is stale.
    onTriggerSaved() {
      this.$apollo.getClient().refetchQueries({ include: [this.itemRegistry.queries.item] });
    },
    async deleteTrigger() {
      try {
        const { data } = await this.$apollo.mutate({
          mutation: deleteAiFlowTrigger,
          variables: { id: this.triggerIdToDelete },
          refetchQueries: [aiCatalogFlowQuery],
          awaitRefetchQueries: true,
        });

        const { errors } = data.aiFlowTriggerDelete;

        if (errors.length > 0) {
          createAlert({ message: errors.join(' ') });
          return;
        }

        this.$toast.show(s__('DuoAgentsPlatform|Automation deleted successfully.'));
      } catch (error) {
        createAlert({
          message: parseErrorMessage(error, s__('DuoAgentsPlatform|Failed to delete automation.')),
          error,
          captureError: true,
        });
      } finally {
        this.triggerIdToDelete = null;
      }
    },
  },
};
</script>

<template>
  <ai-catalog-item-field v-if="isVisible" :title="s__('DuoAgentsPlatform|Automations')">
    <div class="gl-mt-3 gl-flex gl-flex-col gl-gap-3">
      <div
        v-for="flowTrigger in flowTriggers"
        :key="flowTrigger.id"
        class="gl-border gl-flex gl-items-center gl-justify-between gl-rounded-lg gl-p-3"
      >
        <flow-trigger-event-tokens :flow-trigger="flowTrigger" />
        <div
          v-if="
            flowTrigger.id &&
            !item.foundational &&
            (isInherited || canUpdateTriggers || canDeleteTriggers)
          "
          class="gl-flex gl-items-center gl-gap-3 gl-whitespace-nowrap"
        >
          <span
            v-gl-tooltip="inheritedToggleTooltip"
            :tabindex="inheritedToggleTooltip ? 0 : null"
            data-testid="flow-trigger-toggle-wrapper"
          >
            <gl-toggle
              :value="flowTrigger.active"
              :is-loading="isToggling(flowTrigger.id)"
              :disabled="isInherited || !canUpdateTriggers"
              :label="s__('DuoAgentsPlatform|Automation active')"
              label-position="hidden"
              data-testid="flow-trigger-active-toggle"
              @change="(active) => toggleTrigger(flowTrigger.id, active)"
            />
          </span>
          <gl-disclosure-dropdown
            v-if="dropdownItems(flowTrigger).length"
            :items="dropdownItems(flowTrigger)"
            :toggle-text="__('More actions')"
            text-sr-only
            icon="ellipsis_v"
            category="tertiary"
            no-caret
            placement="bottom-end"
            data-testid="flow-trigger-actions-dropdown"
          />
        </div>
      </div>
      <template v-if="!flowTriggers.length">
        <gl-alert
          v-if="configuration"
          variant="warning"
          :dismissible="false"
          data-testid="no-automations-warning"
        >
          {{ noAutomationWarning }}
        </gl-alert>
        <div
          class="gl-border gl-flex gl-items-center gl-justify-between gl-gap-3 gl-rounded-lg gl-p-4"
          data-testid="no-automations-empty-state"
        >
          <span class="gl-text-subtle">{{ s__('AICatalog|No automations.') }}</span>
          <gl-button
            v-if="canCreateTriggers && !isInherited"
            class="gl-whitespace-nowrap"
            size="small"
            data-testid="add-automation-button"
            @click="isAddingTrigger = true"
          >
            {{ s__('AICatalog|Add automation') }}
          </gl-button>
        </div>
      </template>
    </div>
    <automation-modal
      v-if="triggerToEdit || isAddingTrigger"
      :automation="triggerToEdit"
      :catalog-item="catalogItem"
      @saved="onTriggerSaved"
      @hidden="
        triggerToEdit = null;
        isAddingTrigger = false;
      "
    />
    <confirm-action-modal
      v-if="triggerIdToDelete"
      modal-id="delete-flow-trigger-modal"
      variant="danger"
      :title="s__('DuoAgentsPlatform|Delete automation')"
      :action-fn="deleteTrigger"
      :action-text="__('Delete')"
      @close="triggerIdToDelete = null"
    >
      {{
        s__(
          'DuoAgentsPlatform|Are you sure you want to delete this automation? This action cannot be undone.',
        )
      }}
    </confirm-action-modal>
  </ai-catalog-item-field>
</template>
