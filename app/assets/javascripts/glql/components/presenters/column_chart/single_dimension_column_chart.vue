<script>
import { GlColumnChart, GlStackedColumnChart } from '@gitlab/ui/src/charts';
import { stackedPresentationOptions } from '@gitlab/ui/src/utils/constants';
import { merge } from 'lodash-es';
import {
  CHART_STYLE_CLASSIC,
  CHART_STYLER_INJECT,
} from '~/explore/analytics_dashboards/components/visualizations/chart_styles';
import {
  baseFieldKeyOf,
  buildSeries,
  buildStackedByMetric,
  dimensionLabelFormatter,
  labelWithParameter,
  tooltipContentFromParams,
  tooltipTitleFromParams,
} from '../../../utils/chart_data';
import {
  axisFormatterFor,
  buildFormatterByLabel,
  buildSharedAxisFormatter,
  formatValueForLabel,
  isAdditiveMetric,
  valueFormatterFor,
  yAxisTitleFor,
} from '../../../utils/value_format';
import FormattedTooltipContent from '../chart/formatted_tooltip_content.vue';
import StyledTooltipContent from '../chart/styled_tooltip_content.vue';

export default {
  name: 'SingleDimensionColumnChart',
  components: {
    GlColumnChart,
    GlStackedColumnChart,
    FormattedTooltipContent,
    StyledTooltipContent,
  },
  inject: {
    getVisualizationTitle: { default: () => () => '' },
    fitChartToPanel: { default: false },
    styler: CHART_STYLER_INJECT,
  },
  props: {
    data: {
      required: true,
      type: Object,
    },
    dimension: {
      required: true,
      type: Object,
    },
    metrics: {
      required: true,
      type: Array,
    },
    stacked: {
      required: false,
      type: Boolean,
      default: false,
    },
  },
  computed: {
    visualizationTitle() {
      return this.getVisualizationTitle();
    },
    chartHeight() {
      return this.fitChartToPanel ? 'auto' : null;
    },
    // GlColumnChart renders 1 metric (single series) or 2 metrics on a dual y-axis.
    // 3+ metrics, or stacking 2+, go through GlStackedColumnChart on a single axis.
    // One metric has nothing to stack against, and would gain an unwanted legend.
    useSingleAxisChart() {
      return (this.stacked && this.metrics.length > 1) || this.metrics.length > 2;
    },
    hasSecondaryAxis() {
      return this.metrics.length === 2 && !this.useSingleAxisChart;
    },
    styled() {
      return this.styler.name !== CHART_STYLE_CLASSIC && !this.hasSecondaryAxis;
    },
    // GlChart keeps a series the new options drop, so a styled chart remounts when its series
    // change, and on a switch to or from unstyled. Unstyled charts keep one key: each remount
    // leaves an ECharts instance behind.
    chartKey() {
      if (!this.styled) return CHART_STYLE_CLASSIC;
      return this.styler.chartKey(this.multiMetricData.bars.map(({ name }) => name));
    },
    stackedChartProps() {
      if (this.styled) {
        return this.styler.columnChartProps(this.multiMetricData.bars, {
          stacked: this.stacked,
          option: this.chartOptions,
        });
      }
      return {
        bars: this.multiMetricData.bars,
        option: this.chartOptions,
        presentation: this.presentation,
        customPalette: null,
        includeLegendAvgMax: false,
      };
    },
    // Without a secondary axis the column chart has one metric, so it can take the per-metric bars.
    styledBars() {
      return this.styler.columnBars(this.multiMetricData.bars);
    },
    primaryBars() {
      return buildSeries(this.data.nodes, this.dimension, this.metrics[0]);
    },
    secondaryBars() {
      return buildSeries(this.data.nodes, this.dimension, this.metrics[1]);
    },
    multiMetricData() {
      return buildStackedByMetric(this.data.nodes, this.dimension, this.metrics);
    },
    formatterByLabel() {
      return buildFormatterByLabel(this.metrics);
    },
    sharedAxisFormatter() {
      return buildSharedAxisFormatter(this.metrics);
    },
    dimensionLabel() {
      return labelWithParameter(this.dimension);
    },
    categoryFormatter() {
      return dimensionLabelFormatter(this.data.nodes, this.dimension);
    },
    chartOptions() {
      const xAxis = { axisLabel: { formatter: this.categoryFormatter } };
      // Dual-axis: per-metric formatter on each axis. ECharts deep-merges yAxis
      // by index when given an array.
      if (this.hasSecondaryAxis) {
        return {
          xAxis,
          yAxis: [
            { axisLabel: { formatter: axisFormatterFor(baseFieldKeyOf(this.metrics[0])) } },
            { axisLabel: { formatter: axisFormatterFor(baseFieldKeyOf(this.metrics[1])) } },
          ],
        };
      }
      // Stacked single-axis: apply the formatter only when all metrics share a
      // unit. GlStackedColumnChart declares yAxis as an array, so we have to
      // pass an array for the merge to apply.
      if (this.useSingleAxisChart) {
        return this.sharedAxisFormatter
          ? { xAxis, yAxis: [{ axisLabel: { formatter: this.sharedAxisFormatter } }] }
          : { xAxis };
      }
      return {
        xAxis,
        yAxis: { axisLabel: { formatter: axisFormatterFor(baseFieldKeyOf(this.metrics[0])) } },
      };
    },
    styledOptions() {
      const option = this.styler.chartOption('column');
      // GlColumnChart takes a single y-axis object here, which an array would replace.
      return merge({}, { ...option, yAxis: option.yAxis[0] }, this.chartOptions, {
        xAxis: { data: this.multiMetricData.groups },
      });
    },
    // A sum is only meaningful when every metric has the same unit and adds up.
    formatTotal() {
      const summable =
        this.sharedAxisFormatter && this.metrics.every((metric) => isAdditiveMetric(metric));
      return this.stacked && summable ? valueFormatterFor(this.metrics[0]) : null;
    },
    presentation() {
      return this.stacked ? stackedPresentationOptions.stacked : stackedPresentationOptions.tiled;
    },
    yAxisTitle() {
      if (this.useSingleAxisChart) return yAxisTitleFor(this.metrics);
      return labelWithParameter(this.metrics[0]) ?? '';
    },
    secondaryDataTitle() {
      return labelWithParameter(this.metrics[1]);
    },
  },
  methods: {
    formatValueByLabel(label, value) {
      return formatValueForLabel(this.formatterByLabel, label, value);
    },
    tooltipTitle(params) {
      return tooltipTitleFromParams(params, {
        formatLabel: this.categoryFormatter,
        axisName: this.dimensionLabel,
      });
    },
    contentFromParams: tooltipContentFromParams,
  },
};
</script>

<template>
  <gl-stacked-column-chart
    v-if="useSingleAxisChart"
    :key="`stacked:${chartKey}`"
    x-axis-type="category"
    :x-axis-title="dimensionLabel"
    :y-axis-title="yAxisTitle"
    :group-by="multiMetricData.groups"
    :accessible-title="visualizationTitle"
    :height="chartHeight"
    v-bind="stackedChartProps"
  >
    <template #tooltip-title="{ params }">{{ tooltipTitle(params) }}</template>
    <template #tooltip-content="{ params }">
      <styled-tooltip-content
        v-if="styled"
        :params="params"
        :styler="styler"
        :format-value="formatValueByLabel"
        :format-total="formatTotal"
      />
      <formatted-tooltip-content
        v-else
        :content="contentFromParams(params)"
        :format-value="formatValueByLabel"
      />
    </template>
  </gl-stacked-column-chart>
  <gl-column-chart
    v-else
    :key="`column:${chartKey}`"
    :bars="styled ? styledBars : primaryBars"
    :option="styled ? styledOptions : chartOptions"
    :accessible-title="visualizationTitle"
    :height="chartHeight"
    x-axis-type="category"
    :x-axis-title="dimensionLabel"
    :y-axis-title="yAxisTitle"
    :secondary-data="secondaryBars"
    :secondary-data-title="secondaryDataTitle"
  >
    <template #tooltip-title="{ params }">{{ tooltipTitle(params) }}</template>
    <template #tooltip-content="{ params }">
      <styled-tooltip-content
        v-if="styled"
        :params="params"
        :styler="styler"
        :format-value="formatValueByLabel"
      />
      <formatted-tooltip-content
        v-else
        :content="contentFromParams(params)"
        :format-value="formatValueByLabel"
      />
    </template>
  </gl-column-chart>
</template>
