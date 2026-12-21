<script>
import { activeWorkItemIds } from '~/work_items/utils';
import AiPanel from './ai_panel.vue';

export default {
  name: 'AiPanelRoot',
  components: {
    AiPanel,
  },
  props: {
    // Every AIPanel prop except `resourceId`, which follows the open work item.
    panelProps: {
      type: Object,
      required: true,
    },
    defaultResourceId: {
      type: String,
      required: false,
      default: null,
    },
  },
  computed: {
    resourceId() {
      return activeWorkItemIds.value[activeWorkItemIds.value.length - 1] ?? this.defaultResourceId;
    },
  },
};
</script>

<template>
  <ai-panel v-bind="panelProps" :resource-id="resourceId" />
</template>
