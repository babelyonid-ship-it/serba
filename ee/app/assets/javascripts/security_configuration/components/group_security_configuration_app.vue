<script>
export default {
  name: 'GroupSecurityConfigurationApp',
};
</script>

<template>
  <!-- Keyed by the top-level route, so a wizard keeps its state between its own steps. -->
  <router-view :key="$route.matched[0]?.path" />
</template>
