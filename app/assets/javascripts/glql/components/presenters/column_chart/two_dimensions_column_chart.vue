<script>
import { GlStackedColumnChart } from '@gitlab/ui/src/charts';
import {
  CHART_STYLE_CLASSIC,
  CHART_STYLER_INJECT,
  EMPTY_VALUE,
} from '~/explore/analytics_dashboards/components/visualizations/chart_styles';
import { foldSeries } from '../bar_list/fold_tail';
import {
  buildStackedByDimension,
  dimensionLabelFormatter,
  pageOfStacked,
  tooltipContentFromParams,
  tooltipTitleFromParams,
  baseFieldKeyOf,
  labelWithParameter,
} from '../../../utils/chart_data';
import {
  formatterFor,
  axisFormatterFor,
  dimensionAxisTitleFor,
  isAdditiveMetric,
} from '../../../utils/value_format';
import FormattedTooltipContent from '../chart/formatted_tooltip_content.vue';
import StyledTooltipContent from '../chart/styled_tooltip_content.vue';

export default {
  name: 'TwoDimensionsColumnChart',
  components: { GlStackedColumnChart, FormattedTooltipContent, StyledTooltipContent },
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
    primaryDimension: {
      required: true,
      type: Object,
    },
    secondaryDimension: {
      required: true,
      type: Object,
    },
    metric: {
      required: true,
      type: Object,
    },
    maxSeries: {
      required: false,
      type: Number,
      default: null,
    },
    page: {
      required: false,
      type: Number,
      default: 0,
    },
    // How many groups each page shows. Null shows them all.
    pageSize: {
      required: false,
      type: Number,
      default: null,
    },
  },
  computed: {
    visualizationTitle() {
      return this.getVisualizationTitle();
    },
    chartHeight() {
      return this.fitChartToPanel ? 'auto' : null;
    },
    chart() {
      return buildStackedByDimension({
        nodes: this.data.nodes,
        primaryDim: this.primaryDimension,
        secondaryDim: this.secondaryDimension,
        metric: this.metric,
        // ECharts' empty marker; gitlab-ui's tooltip formatter throws on a bare null.
        missingValue: EMPTY_VALUE,
      });
    },
    // The biggest series by total keep their own segment; the rest fold into Other. Ranked over
    // every page, so a series keeps its segment and color from one page to the next.
    folded() {
      if (!this.maxSeries) return this.chart;

      return {
        groups: this.chart.groups,
        bars: foldSeries({
          bars: this.chart.bars,
          groups: this.chart.groups,
          max: this.maxSeries,
          missingValue: EMPTY_VALUE,
        }),
      };
    },
    shown() {
      return pageOfStacked(this.folded, this.page, this.pageSize);
    },
    styled() {
      return this.styler.name !== CHART_STYLE_CLASSIC;
    },
    // GlChart keeps a series the new options drop, so a styled chart remounts when its series
    // change, and on a switch to or from unstyled. Unstyled charts keep one key: each remount
    // leaves an ECharts instance behind.
    chartKey() {
      if (!this.styled) return CHART_STYLE_CLASSIC;
      return this.styler.chartKey(this.shown.bars.map(({ name }) => name));
    },
    chartProps() {
      if (this.styled) {
        return this.styler.columnChartProps(this.shown.bars, {
          stacked: true,
          option: this.chartOptions,
        });
      }
      return {
        bars: this.shown.bars,
        option: this.chartOptions,
        presentation: 'stacked',
        customPalette: null,
        includeLegendAvgMax: false,
      };
    },
    metricFormatter() {
      return formatterFor(baseFieldKeyOf(this.metric));
    },
    formatTotal() {
      return isAdditiveMetric(this.metric) ? this.metricFormatter : null;
    },
    metricAxisFormatter() {
      return axisFormatterFor(baseFieldKeyOf(this.metric));
    },
    xAxisTitle() {
      return dimensionAxisTitleFor(this.primaryDimension, this.secondaryDimension);
    },
    yAxisTitle() {
      return labelWithParameter(this.metric);
    },
    categoryFormatter() {
      return dimensionLabelFormatter(this.data.nodes, this.primaryDimension);
    },
    chartOptions() {
      // GlStackedColumnChart declares yAxis as an array; pass an array so the
      // formatter merges in. Axis uses the compact variant for counts; tooltip
      // keeps full-digit formatting via metricFormatter below.
      return {
        xAxis: { axisLabel: { formatter: this.categoryFormatter } },
        yAxis: [{ axisLabel: { formatter: this.metricAxisFormatter } }],
      };
    },
  },
  methods: {
    formatTooltipValue(_label, value) {
      return this.metricFormatter(value);
    },
    tooltipTitle(params) {
      return tooltipTitleFromParams(params, {
        formatLabel: this.categoryFormatter,
        axisName: this.xAxisTitle,
      });
    },
    contentFromParams(params) {
      const seriesData = params?.seriesData?.filter(({ value }) => value !== EMPTY_VALUE);
      return tooltipContentFromParams({ ...params, seriesData });
    },
  },
};
</script>

<template>
  <gl-stacked-column-chart
    :key="chartKey"
    x-axis-type="category"
    :x-axis-title="xAxisTitle"
    :y-axis-title="yAxisTitle"
    :group-by="shown.groups"
    :accessible-title="visualizationTitle"
    :height="chartHeight"
    v-bind="chartProps"
  >
    <template #tooltip-title="{ params }">{{ tooltipTitle(params) }}</template>
    <template #tooltip-content="{ params }">
      <styled-tooltip-content
        v-if="styled"
        :params="params"
        :styler="styler"
        :format-value="formatTooltipValue"
        :format-total="formatTotal"
      />
      <formatted-tooltip-content
        v-else
        :content="contentFromParams(params)"
        :format-value="formatTooltipValue"
      />
    </template>
  </gl-stacked-column-chart>
</template>
