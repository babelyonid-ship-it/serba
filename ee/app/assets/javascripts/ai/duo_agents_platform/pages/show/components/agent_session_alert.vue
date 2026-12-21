<script>
import { GlAlert } from '@gitlab/ui';
import { dismissSessionAlert } from 'ee/ai/duo_agents_platform/utils/session_alert';

export default {
  name: 'AgentSessionAlert',
  components: {
    GlAlert,
  },
  inject: {
    isSidePanelView: { default: false },
  },
  props: {
    workflowId: {
      type: String,
      required: true,
    },
    alert: {
      type: Object,
      required: true,
    },
  },
  methods: {
    dismiss() {
      dismissSessionAlert(this.$apollo.provider.defaultClient, this.workflowId);
    },
  },
};
</script>
<template>
  <gl-alert
    :variant="alert.variant"
    :class="isSidePanelView ? 'gl-mx-[--container-padding-x] gl-mt-3' : ''"
    data-testid="session-alert"
    @dismiss="dismiss"
  >
    {{ alert.message }}
  </gl-alert>
</template>
