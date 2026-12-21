<script>
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import { isAiCatalogItemInheritedInGroup } from '../capabilities';
import { FOUNDATIONAL_FLOW_REFERENCE_CODE_REVIEW } from '../constants';
import { getByVersionKey } from '../utils';
import AiCatalogItemField from './ai_catalog_item_field.vue';
import AiCatalogItemFieldServiceAccount from './ai_catalog_item_field_service_account.vue';
import TriggerField from './trigger_field.vue';
import FormFlowDefinition from './form_flow_definition.vue';
import FormSection from './form_section.vue';
import FlowVariablesField from './flow_variables_field.vue';

export default {
  name: 'AiCatalogFlowDetails',
  components: {
    AiCatalogItemField,
    AiCatalogItemFieldServiceAccount,
    FlowVariablesField,
    FormFlowDefinition,
    FormSection,
    TriggerField,
  },
  mixins: [glFeatureFlagsMixin()],
  inject: {
    isGroupNamespace: { default: false },
    projectPath: { default: null },
  },
  props: {
    item: {
      type: Object,
      required: true,
    },
    versionKey: {
      type: String,
      required: true,
    },
  },
  computed: {
    hasProjectConfiguration() {
      return Boolean(this.item.configurationForProject);
    },
    hasGroupConfiguration() {
      return Boolean(this.item.configurationForGroup);
    },
    // Project pages also fetch the root group's configuration, but its triggers are only
    // manageable from the group.
    hasConsumerConfiguration() {
      return this.hasProjectConfiguration || (this.isGroupNamespace && this.hasGroupConfiguration);
    },
    mayInheritConfiguration() {
      return Boolean(
        this.projectPath &&
        !this.hasProjectConfiguration &&
        !this.item.foundational &&
        this.glFeatures.aiCatalogGroupInheritedConsumers,
      );
    },
    definition() {
      return getByVersionKey(this.item, this.versionKey).definition;
    },
    serviceAccount() {
      if (this.hasProjectConfiguration && !this.item.foundational) {
        return this.item.configurationForProject?.flowTriggers?.[0]?.user;
      }
      return this.item.configurationForGroup?.serviceAccount;
    },
    isCodeReviewFoundational() {
      return (
        this.item.foundational &&
        this.item.foundationalFlowReference === FOUNDATIONAL_FLOW_REFERENCE_CODE_REVIEW
      );
    },
    showProjectVariables() {
      return Boolean(
        this.glFeatures.aiCatalogFlowVariables &&
        !this.isGroupNamespace &&
        this.item.configurationForProject?.userPermissions?.readAiCatalogItemConsumerVariable &&
        this.item.configurationForProject?.variables,
      );
    },
    showGroupVariablesNote() {
      return Boolean(
        this.glFeatures.aiCatalogFlowVariables &&
        this.isGroupNamespace &&
        // Inheriting projects cannot hold their own configuration, so they have no variables.
        !isAiCatalogItemInheritedInGroup(this.item.configurationForGroup) &&
        (this.hasGroupConfiguration || !this.item.foundational),
      );
    },
    hasConfigurationContent() {
      if (this.showProjectVariables || this.showGroupVariablesNote) return true;
      if (this.isCodeReviewFoundational) return false;
      return Boolean(this.hasConsumerConfiguration || !this.item.foundational);
    },
  },
};
</script>

<template>
  <div v-if="hasConfigurationContent || serviceAccount">
    <h2 class="gl-heading-3 gl-mt-0 gl-font-semibold">
      {{ s__('AICatalog|Flow configuration') }}
    </h2>
    <div class="gl-flex gl-flex-col gl-gap-7">
      <form-section v-if="hasConfigurationContent" is-display data-testid="configuration-section">
        <trigger-field
          v-if="(hasConsumerConfiguration || mayInheritConfiguration) && !isCodeReviewFoundational"
          :item="item"
        />
        <flow-variables-field
          v-if="showProjectVariables"
          :configuration="item.configurationForProject"
          :flow-name="item.name"
        />
        <ai-catalog-item-field
          v-if="showGroupVariablesNote"
          :title="s__('AICatalog|Variables')"
          :value="
            s__(
              'AICatalog|Variables are set per project. Open this flow in each project to add them.',
            )
          "
          data-testid="group-variables-note"
        />
        <ai-catalog-item-field
          v-if="!item.foundational"
          :title="s__('AICatalog|YAML configuration')"
          data-testid="configuration-field"
        >
          <form-flow-definition :value="definition" read-only class="gl-mt-3" />
        </ai-catalog-item-field>
      </form-section>
      <form-section v-if="serviceAccount" is-display>
        <ai-catalog-item-field-service-account
          :service-account="serviceAccount"
          :item-type="item.itemType"
          :foundational-flow-reference="item.foundationalFlowReference"
          data-testid="service-account-field"
        />
      </form-section>
    </div>
  </div>
</template>
