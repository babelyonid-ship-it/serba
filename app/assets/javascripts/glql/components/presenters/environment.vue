<script>
import { GlLink } from '@gitlab/ui';
import { environmentLabel } from '../../utils/common';

export default {
  name: 'EnvironmentPresenter',
  components: {
    GlLink,
  },
  props: {
    data: {
      required: true,
      type: Object,
    },
  },
  computed: {
    label() {
      return environmentLabel(this.data);
    },
  },
};
</script>
<template>
  <gl-link v-if="data.path" :href="data.path">{{ label }}</gl-link>
  <span v-else>{{ label }}</span>
</template>
