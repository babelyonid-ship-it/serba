<script>
import { GlButton, GlSprintf } from '@gitlab/ui';

export default {
  name: 'SaveBar',
  components: {
    GlButton,
    GlSprintf,
  },
  props: {
    dirty: {
      type: Boolean,
      required: true,
    },
    saving: {
      type: Boolean,
      required: true,
    },
    afterAllowed: {
      type: Number,
      required: true,
    },
    nowAllowed: {
      type: Number,
      required: true,
    },
    total: {
      type: Number,
      required: true,
    },
  },
  emits: ['save', 'cancel'],
};
</script>

<template>
  <div
    class="gl-mt-6 gl-flex gl-flex-wrap gl-items-center gl-gap-x-4 gl-gap-y-3 gl-border-t-1 gl-border-t-subtle gl-pt-5 gl-border-t-solid"
  >
    <gl-button
      variant="confirm"
      :disabled="!dirty || saving"
      :loading="saving"
      data-testid="save-button"
      @click="$emit('save')"
      >{{ s__('ModelBoundary|Save changes') }}</gl-button
    >
    <gl-button :disabled="!dirty || saving" data-testid="cancel-button" @click="$emit('cancel')">{{
      s__('ModelBoundary|Cancel')
    }}</gl-button>
    <span class="gl-text-sm gl-text-subtle" data-testid="save-state">
      <gl-sprintf
        v-if="dirty"
        :message="
          n__(
            'ModelBoundary|%{boldStart}Unsaved changes.%{boldEnd} After you save: %{after} of %{total} model allowed (now %{now}).',
            'ModelBoundary|%{boldStart}Unsaved changes.%{boldEnd} After you save: %{after} of %{total} models allowed (now %{now}).',
            total,
          )
        "
      >
        <template #bold="{ content }"
          ><strong class="gl-text-strong">{{ content }}</strong></template
        >
        <template #after>{{ afterAllowed }}</template>
        <template #total>{{ total }}</template>
        <template #now>{{ nowAllowed }}</template>
      </gl-sprintf>
      <template v-else>{{ s__('ModelBoundary|All changes saved.') }}</template>
    </span>
  </div>
</template>
