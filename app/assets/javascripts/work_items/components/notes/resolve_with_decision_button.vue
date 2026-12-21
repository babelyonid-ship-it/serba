<script>
export default {
  name: 'ResolveWithDecisionButton',
};
</script>

<template>
  <!-- The decision log is an EE feature, so FOSS shows only the Resolve thread button. -->
  <div>
    <slot />
  </div>
</template>
