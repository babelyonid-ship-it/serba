<script>
import { GlIcon, GlTooltipDirective } from '@gitlab/ui';
import { s__ } from '~/locale';

export default {
  name: 'MetricCellError',
  components: {
    GlIcon,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  i18n: {
    message: s__("DORA4Metrics|Couldn't load this metric. Retry."),
  },
};
</script>

<template>
  <gl-icon
    v-gl-tooltip="$options.i18n.message"
    :aria-label="$options.i18n.message"
    name="warning"
    variant="danger"
    class="focus-visible:gl-focus"
    tabindex="0"
    data-testid="metric-cell-error"
  />
</template>
