<script>
import { GlLink } from '@gitlab/ui';

export default {
  name: 'ReportTypeCommit',
  components: {
    GlLink,
  },
  inject: ['commitPathTemplate'],
  props: {
    value: {
      type: String,
      required: true,
    },
  },
  computed: {
    commitPath() {
      return this.commitPathTemplate.replaceAll('$COMMIT_SHA', this.value);
    },
  },
};
</script>

<template>
  <gl-link :href="commitPath">{{ value }}</gl-link>
</template>
