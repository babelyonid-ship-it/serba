<script>
// `provide` runs once, when a component is created. The app creates this only once the config
// has loaded, so every page injects the loaded values.
export default {
  name: 'GitlabIntelligenceConfigProvider',
  provide() {
    const { dataSourceClickhouse } = this.config;

    return {
      // The dashboard panels of the analytics dashboards inject it too.
      dataSourceClickhouse,
    };
  },
  props: {
    config: {
      type: Object,
      required: true,
    },
  },
};
</script>

<template>
  <div>
    <slot />
  </div>
</template>
