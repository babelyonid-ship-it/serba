<script>
import { GlButton } from '@gitlab/ui';

export default {
  name: 'AppLink',
  components: {
    GlButton,
  },
  props: {
    app: {
      type: Object,
      required: true,
    },
  },
};
</script>

<template>
  <gl-button :href="app.link" :icon="app.icon" size="small" category="tertiary">
    {{ app.title }}
  </gl-button>
</template>
