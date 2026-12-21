import * as echarts from 'echarts';
import { GlChartSeriesLabel, GlLineChart, GlStackedColumnChart } from '@gitlab/ui/src/charts';
import FormattedTooltipContent from '~/glql/components/presenters/chart/formatted_tooltip_content.vue';
import { CHART_STYLER_INJECT } from './chart_styles';
import { formatTooltipValue, tooltipRows, tooltipTotal } from './styled_chart_tooltip';

const FRAMES_TO_WAIT = 120;

// The chart and its legend render after mount, so poll for them. `isActive` stops the poll once
// the component unmounts, as GlChart keeps its ECharts instance on the detached tree.
const whenChartReady = (root, callback, { needsLegend, isActive, framesLeft = FRAMES_TO_WAIT }) => {
  if (!isActive()) return;

  const dom = root.querySelector('[data-testid^="styled-"][data-testid$="-chart"]');
  const chart = dom && echarts.getInstanceByDom(dom);
  if (chart && (!needsLegend || root.querySelector('[data-testid="gl-chart-legend"]'))) {
    callback(chart);
  } else if (framesLeft > 0) {
    requestAnimationFrame(() =>
      whenChartReady(root, callback, { needsLegend, isActive, framesLeft: framesLeft - 1 }),
    );
  }
};

const hideInLegend = (root, names) => {
  root.querySelectorAll('[data-testid="gl-chart-legend"] button').forEach((button) => {
    if (names.includes(button.textContent.trim())) button.click();
  });
};

// ECharts' axis pointer reads the offsets and GlChartTooltip reads `event.zrX`/`zrY`.
const hoverCategory = (chart, categoryIndex) => {
  const x = chart.convertToPixel({ xAxisIndex: 0 }, categoryIndex);
  const y = chart.convertToPixel({ yAxisIndex: 0 }, 0) - 8;
  chart.getZr().trigger('mousemove', { offsetX: x, offsetY: y, event: { zrX: x, zrY: y } });
};

/**
 * A GlStackedColumnChart or GlLineChart styled through the chart styler, the way the presenters
 * will be. Storybook-only: the production Vue build can't compile its `template` string.
 */
export const StyledChart = {
  name: 'StyledChart',
  components: { FormattedTooltipContent, GlChartSeriesLabel, GlLineChart, GlStackedColumnChart },
  inject: {
    styler: CHART_STYLER_INJECT,
  },
  props: {
    type: {
      type: String,
      required: true,
      validator: (value) => ['column', 'line'].includes(value),
    },
    stacked: {
      type: Boolean,
      default: true,
    },
    categories: {
      type: Array,
      required: true,
    },
    series: {
      type: Array,
      required: true,
    },
    xAxisTitle: {
      type: String,
      default: '',
    },
    yAxisTitle: {
      type: String,
      default: '',
    },
    height: {
      type: Number,
      default: undefined,
    },
    // For the visual regression stories: legend entries to click off and a category index to hover,
    // once mounted.
    hideOnLoad: {
      type: Array,
      default: () => [],
    },
    hoverOnLoad: {
      type: Number,
      default: null,
    },
  },
  computed: {
    // GlStackedColumnChart always shows its legend.
    hasLegend() {
      return this.type === 'column' || this.series.length > 1;
    },
    chartKey() {
      return this.styler.chartKey(this.series.map(({ name }) => name));
    },
    palette() {
      return this.series.map((_, index) => this.styler.color(index));
    },
    bars() {
      return this.styler.columnBars(this.series, { stacked: this.stacked });
    },
    columnOption() {
      return this.styler.chartOption('column');
    },
    // By row: ECharts reads a number on a category axis as its slot, but looks up a category by
    // value, so numeric or repeated categories would land on the wrong slot.
    lines() {
      return this.styler.lineSeries(
        this.series.map(({ name, data }) => ({
          name,
          data: data.map((value, row) => [row, value]),
        })),
      );
    },
    lineOption() {
      const option = this.styler.chartOption('line');
      return {
        ...option,
        xAxis: { ...option.xAxis, type: 'category', data: this.categories, name: this.xAxisTitle },
        yAxis: { ...option.yAxis, name: this.yAxisTitle },
      };
    },
  },
  mounted() {
    const hidesSeries = this.hideOnLoad.length > 0;
    if (hidesSeries && !this.hasLegend) {
      // eslint-disable-next-line no-console
      console.warn(
        'StyledChart: hideOnLoad needs a legend, and a line chart shows one only with more than one series.',
      );
    }

    const needsLegend = hidesSeries && this.hasLegend;
    if (!needsLegend && this.hoverOnLoad == null) return;

    whenChartReady(
      this.$el,
      (chart) => {
        if (needsLegend) hideInLegend(this.$el, this.hideOnLoad);
        if (this.hoverOnLoad != null) hoverCategory(chart, this.hoverOnLoad);
      },
      { needsLegend, isActive: () => !this.isUnmounted },
    );
  },
  beforeUnmount() {
    this.isUnmounted = true;
  },
  methods: {
    tooltipRows(params) {
      return tooltipRows(params, this.styler);
    },
    tooltipTotal(params) {
      return this.stacked ? tooltipTotal(params) : null;
    },
    formatRowValue(_seriesName, value) {
      return formatTooltipValue(value);
    },
    formatTooltipValue,
  },
  // The default tooltip takes a column's swatch from its border, which is the surface color in
  // the modern style, so the rows come from the styler.
  template: `
    <div>
      <gl-stacked-column-chart
        v-if="type === 'column'"
        :key="chartKey"
        :bars="bars"
        :group-by="categories"
        :option="columnOption"
        :presentation="stacked ? 'stacked' : 'tiled'"
        :custom-palette="palette"
        :include-legend-avg-max="false"
        x-axis-type="category"
        :x-axis-title="xAxisTitle"
        :y-axis-title="yAxisTitle"
        :height="height"
        responsive
        data-testid="styled-column-chart"
      >
        <template #tooltip-title="{ params }">{{ params && params.value }}</template>
        <template #tooltip-content="{ params }">
          <formatted-tooltip-content
            :content="tooltipRows(params)"
            :format-value="formatRowValue"
          />
          <div
            v-if="tooltipTotal(params) !== null"
            class="gl-charts-tooltip-default-format-series gl-border-t gl-mt-2 gl-pt-2"
          >
            <gl-chart-series-label
              color=""
              class="gl-charts-tooltip-default-format-series-label"
            >Total</gl-chart-series-label>
            <div class="gl-charts-tooltip-default-format-series-value">
              {{ formatTooltipValue(tooltipTotal(params)) }}
            </div>
          </div>
        </template>
      </gl-stacked-column-chart>
      <gl-line-chart
        v-else
        :key="'line:' + chartKey"
        :data="lines"
        :option="lineOption"
        :include-legend-avg-max="false"
        :show-legend="hasLegend"
        :height="height"
        responsive
        data-testid="styled-line-chart"
      >
        <template #tooltip-title="{ params }">{{ params && params.value }}</template>
        <template #tooltip-content="{ params }">
          <formatted-tooltip-content
            :content="tooltipRows(params)"
            :format-value="formatRowValue"
          />
        </template>
      </gl-line-chart>
    </div>`,
};
