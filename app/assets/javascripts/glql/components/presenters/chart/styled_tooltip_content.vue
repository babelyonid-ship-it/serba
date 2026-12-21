<script>
import { GlChartSeriesLabel } from '@gitlab/ui/src/charts';
import {
  formatTooltipValue,
  tooltipRows,
  tooltipTotal,
} from '~/explore/analytics_dashboards/components/visualizations/styled_chart_tooltip';
import FormattedTooltipContent from './formatted_tooltip_content.vue';

// The tooltip rows for a chart drawn with a styler, with an optional total.
export default {
  name: 'StyledTooltipContent',
  components: { FormattedTooltipContent, GlChartSeriesLabel },
  props: {
    params: {
      required: false,
      type: Object,
      default: null,
    },
    styler: {
      required: true,
      type: Object,
    },
    formatValue: {
      required: true,
      type: Function,
    },
    // Null hides the total.
    formatTotal: {
      required: false,
      type: Function,
      default: null,
    },
  },
  computed: {
    rows() {
      return tooltipRows(this.params, this.styler);
    },
    total() {
      return this.formatTotal ? tooltipTotal(this.params) : null;
    },
  },
  methods: {
    formatRowValue(label, value) {
      return value === null ? formatTooltipValue(value) : this.formatValue(label, value);
    },
  },
};
</script>

<template>
  <div>
    <formatted-tooltip-content :content="rows" :format-value="formatRowValue" />
    <div
      v-if="total !== null"
      class="gl-charts-tooltip-default-format-series gl-border-t gl-mt-2 gl-pt-2"
      data-testid="styled-tooltip-total"
    >
      <gl-chart-series-label color="" class="gl-charts-tooltip-default-format-series-label">{{
        __('Total')
      }}</gl-chart-series-label>
      <div class="gl-charts-tooltip-default-format-series-value">{{ formatTotal(total) }}</div>
    </div>
  </div>
</template>
