<script>
import { GlSkeletonLoader, GlTableLite, GlIcon, GlTooltipDirective } from '@gitlab/ui';
import { formatDate } from '~/lib/utils/datetime_utility';
import { formatNumber } from '~/locale';
import { VSD_COMPARISON_TABLE_TRACKING_PROPERTY } from 'ee/explore/analytics_dashboards/metrics/constants';
import TrendLine from '~/explore/analytics_dashboards/components/visualizations/data_table/trend_line.vue';
import MetricLabel from '~/explore/analytics_dashboards/components/visualizations/data_table/metric_label.vue';
import TrendIndicator from '~/explore/analytics_dashboards/metrics/components/trend_indicator.vue';
import {
  buildMetricLink,
  generateDashboardTableFields,
} from '~/explore/analytics_dashboards/metrics/utils';
import MetricCellError from './metric_cell_error.vue';
import MetricRetryButton from './metric_retry_button.vue';

export default {
  name: 'ComparisonTable',
  components: {
    GlSkeletonLoader,
    GlTableLite,
    MetricCellError,
    MetricLabel,
    MetricRetryButton,
    TrendIndicator,
    TrendLine,
    GlIcon,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  props: {
    requestPath: {
      type: String,
      required: true,
    },
    isProject: {
      type: Boolean,
      required: true,
    },
    tableData: {
      type: Array,
      required: true,
    },
    now: {
      type: Date,
      required: true,
    },
    filterLabels: {
      type: Array,
      required: false,
      default: () => [],
    },
    failedMetrics: {
      type: Array,
      required: false,
      default: () => [],
    },
    failedChartMetrics: {
      type: Array,
      required: false,
      default: () => [],
    },
  },
  emits: ['retry'],
  computed: {
    dashboardTableFields() {
      return generateDashboardTableFields(this.now);
    },
    metricLinks() {
      return Object.fromEntries(
        this.tableData.map(({ metric: { identifier } }) => [
          identifier,
          buildMetricLink({
            identifier,
            isProject: this.isProject,
            namespace: this.requestPath,
            filterLabels: this.filterLabels,
          }),
        ]),
      );
    },
  },
  methods: {
    formatDate(date) {
      return formatDate(date, 'mmm d');
    },
    rowAttributes({ metric: { identifier } }) {
      return {
        'data-testid': `dora-chart-metric-${identifier.replaceAll('_', '-')}`,
      };
    },
    isFailed(identifier) {
      return (
        this.failedMetrics.includes(identifier) || this.failedChartMetrics.includes(identifier)
      );
    },
    retry(identifier) {
      // The Retry button unmounts once the retry starts, which would drop keyboard focus to the page
      this.$refs[`metric-name-${identifier}`]?.focus();
      this.$emit('retry');
    },
    getMetricLink(identifier) {
      return this.metricLinks[identifier] ?? '';
    },
    formatNumber,
  },
  VSD_COMPARISON_TABLE_TRACKING_PROPERTY,
};
</script>
<template>
  <gl-table-lite
    :fields="dashboardTableFields"
    :items="tableData"
    table-class="gl-my-0 gl-table-fixed"
    :tbody-tr-attr="rowAttributes"
  >
    <template #head()="{ field: { label, start, end } }">
      <template v-if="!start || !end">
        {{ label }}
      </template>
      <template v-else>
        <div class="gl-mb-2">{{ label }}</div>
        <div class="gl-font-normal">{{ formatDate(start) }} - {{ formatDate(end) }}</div>
      </template>
    </template>

    <template
      #cell()="{
        value: { value, change, valueLimitMessage, unavailableMessage },
        item: {
          trendStyle,
          metric: { identifier },
        },
      }"
    >
      <metric-cell-error v-if="value === undefined && failedMetrics.includes(identifier)" />
      <span v-else-if="value === undefined" data-testid="metric-comparison-skeleton">
        <gl-skeleton-loader :lines="1" :width="100" />
      </span>
      <template v-else>
        {{ formatNumber(value) }}
        <gl-icon
          v-if="valueLimitMessage"
          v-gl-tooltip.hover
          class="gl-text-blue-600"
          name="information-o"
          :title="valueLimitMessage"
          data-testid="metric-max-value-info-icon"
        />
        <gl-icon
          v-else-if="unavailableMessage"
          v-gl-tooltip.hover
          class="gl-text-blue-600"
          name="information-o"
          :title="unavailableMessage"
          data-testid="metric-unavailable-info-icon"
        />
        <trend-indicator
          v-else-if="change"
          :change="change"
          :trend-style="trendStyle"
          data-testid="metric-trend-indicator"
          class="gl-ml-3"
        />
      </template>
    </template>

    <template #cell(metric)="{ value: { identifier, value: metricLabel } }">
      <div
        :ref="`metric-name-${identifier}`"
        class="focus-visible:gl-focus"
        :class="{
          'gl-flex gl-items-center gl-gap-x-3 gl-whitespace-nowrap': isFailed(identifier),
        }"
        tabindex="-1"
      >
        <metric-label
          :data-testid="`${identifier}-metric-cell`"
          :identifier="identifier"
          :link="getMetricLink(identifier)"
          :tracking-property="$options.VSD_COMPARISON_TABLE_TRACKING_PROPERTY"
        />
        <metric-retry-button
          v-if="isFailed(identifier)"
          :metric-label="metricLabel"
          @retry="retry(identifier)"
        />
      </div>
    </template>

    <template
      #cell(chart)="{
        value: { data, tooltipLabel },
        item: {
          trendStyle,
          metric: { identifier },
        },
      }"
    >
      <trend-line
        v-if="data"
        :data="data"
        :tooltip-label="tooltipLabel"
        :trend-style="trendStyle"
      />
      <div
        v-else-if="!failedChartMetrics.includes(identifier)"
        class="gl-py-4"
        data-testid="metric-chart-skeleton"
      >
        <gl-skeleton-loader :lines="1" :width="100" />
      </div>
    </template>
  </gl-table-lite>
</template>
