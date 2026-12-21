<script>
import { GlButton } from '@gitlab/ui';
import { s__, sprintf } from '~/locale';

export default {
  name: 'MetricRetryButton',
  components: {
    GlButton,
  },
  props: {
    metricLabel: {
      type: String,
      required: true,
    },
  },
  emits: ['retry'],
  computed: {
    retryLabel() {
      return sprintf(
        s__('DORA4Metrics|Retry loading %{metric}'),
        { metric: this.metricLabel },
        false,
      );
    },
  },
};
</script>

<template>
  <gl-button
    variant="link"
    data-testid="metric-retry-button"
    :aria-label="retryLabel"
    @click="$emit('retry')"
  >
    {{ __('Retry') }}
  </gl-button>
</template>
