<script>
export default {
  name: 'ParentWithAsyncDefaultVModel',
  components: {
    // Tests how @vue/compat converts a plain loader.
    // eslint-disable-next-line local-rules/vue-require-define-async-component
    AsyncInputDefault: () => import('./async_input_default.vue'),
  },
  data() {
    return {
      inputValue: '',
    };
  },
};
</script>
<template>
  <div>
    <async-input-default v-model="inputValue" data-testid="async-input" />
    <span data-testid="output">{{ inputValue }}</span>
  </div>
</template>
