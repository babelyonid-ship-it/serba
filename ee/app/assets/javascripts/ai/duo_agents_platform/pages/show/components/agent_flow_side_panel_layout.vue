<script>
// Takes the slots AgentFlowDetails fills for DetailLayout on the page view
export default {
  name: 'AgentFlowSidePanelLayout',
};
</script>
<template>
  <div class="gl-flex gl-h-full gl-flex-col">
    <slot name="before" />
    <slot name="alerts" />
    <!-- eslint-disable tailwindcss/no-arbitrary-value -- the side panel's padding variable -->
    <div
      class="gl-flex gl-min-h-0 gl-grow gl-flex-col gl-px-[--container-padding-x]"
      data-testid="agent-flow-details-wrapper"
    >
      <slot />
    </div>
    <!-- eslint-enable tailwindcss/no-arbitrary-value -->
    <slot name="footer" />
  </div>
</template>
