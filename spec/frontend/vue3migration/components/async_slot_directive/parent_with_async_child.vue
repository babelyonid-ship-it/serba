<script>
const testDirective = {
  bind(el) {
    el.dataset.directiveApplied = 'true';
  },
  inserted(el) {
    el.dataset.directiveInserted = 'true';
  },
};

export default {
  name: 'ParentWithAsyncChild',
  directives: {
    testDirective,
  },
  components: {
    // Tests how @vue/compat converts a plain loader.
    // eslint-disable-next-line local-rules/vue-require-define-async-component
    AsyncChild: () => import('./child_with_slot.vue'),
  },
};
</script>

<template>
  <div>
    <async-child>
      <template #content>
        <span v-test-directive data-testid="slot-content">{{ __('Content') }}</span>
      </template>
    </async-child>
  </div>
</template>
