<script>
import { formatRatio } from '../../utils/value_format';

export default {
  name: 'RatioPresenter',
  props: {
    data: {
      required: true,
      type: Number,
    },
  },
  computed: {
    formatted() {
      return formatRatio(this.data);
    },
  },
};
</script>
<template>
  <span>{{ formatted }}</span>
</template>
