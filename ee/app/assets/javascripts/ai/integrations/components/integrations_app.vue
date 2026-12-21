<script>
import PageHeading from '~/vue_shared/components/page_heading.vue';
import AnthropicComplianceCard from './anthropic_compliance_card.vue';
import ClaudeCard from './claude_card.vue';

export default {
  name: 'AiIntegrationsApp',
  components: {
    AnthropicComplianceCard,
    ClaudeCard,
    PageHeading,
  },
  props: {
    groupFullPath: {
      type: String,
      required: true,
    },
    auditEventsPath: {
      type: String,
      required: false,
      default: '',
    },
    keyPagePath: {
      type: String,
      required: true,
    },
    canManage: {
      type: Boolean,
      required: false,
      default: false,
    },
    complianceApiAvailable: {
      type: Boolean,
      required: false,
      default: false,
    },
    claudeAvailable: {
      type: Boolean,
      required: false,
      default: false,
    },
    claudeCanManage: {
      type: Boolean,
      required: false,
      default: false,
    },
    claudeSetupPath: {
      type: String,
      required: false,
      default: '',
    },
    claudeEditPath: {
      type: String,
      required: false,
      default: '',
    },
    claudeUsersPath: {
      type: String,
      required: false,
      default: '',
    },
  },
};
</script>

<template>
  <div>
    <page-heading :heading="s__('AiGovernance|Integrations')" />

    <div class="gl-grid gl-grid-cols-1 gl-gap-4 @lg/panel:gl-grid-cols-2">
      <anthropic-compliance-card
        v-if="complianceApiAvailable"
        :group-full-path="groupFullPath"
        :audit-events-path="auditEventsPath"
        :key-page-path="keyPagePath"
        :can-manage="canManage"
      />
      <claude-card
        v-if="claudeAvailable"
        :group-full-path="groupFullPath"
        :can-manage="claudeCanManage"
        :setup-path="claudeSetupPath"
        :edit-path="claudeEditPath"
        :users-path="claudeUsersPath"
      />
    </div>
  </div>
</template>
