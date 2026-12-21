import { computed, nextTick, ref } from 'vue';
import { GlChartSeriesLabel, GlColumnChart, GlStackedColumnChart } from '@gitlab/ui/src/charts';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import {
  CHART_STYLE_CLASSIC,
  CHART_STYLE_MODERN,
  CHART_STYLER_INJECTION_KEY,
  createStyler,
} from '~/explore/analytics_dashboards/components/visualizations/chart_styles';
import SingleDimensionColumnChart from '~/glql/components/presenters/column_chart/single_dimension_column_chart.vue';
import StyledTooltipContent from '~/glql/components/presenters/chart/styled_tooltip_content.vue';
import { chartTooltipStub, hoverRealChart, realChartStubs } from '../../../chart_helpers';

const DIMENSION = { key: 'language', label: 'Language', name: 'language', type: 'dimension' };
const TOTAL_COUNT = {
  key: 'totalCount',
  label: 'Total count',
  name: 'totalCount',
  type: 'metric',
};
const ACCEPTANCE_RATE = {
  key: 'acceptanceRate',
  label: 'Acceptance rate',
  name: 'acceptanceRate',
  type: 'metric',
};
const DURATION_QUANTILE = {
  key: 'durationQuantile',
  label: 'p95',
  name: 'durationQuantile',
  type: 'metric',
};
const SHOWN = { key: 'shownCount', label: 'Shown', name: 'shownCount', type: 'metric' };
const ACCEPTED = { key: 'acceptedCount', label: 'Accepted', name: 'acceptedCount', type: 'metric' };
const REJECTED = { key: 'rejectedCount', label: 'Rejected', name: 'rejectedCount', type: 'metric' };
const SUCCESS_RATE = {
  key: 'successRate',
  label: 'Success rate',
  name: 'successRate',
  type: 'metric',
};
const FAILURE_RATE = {
  key: 'failureRate',
  label: 'Failure rate',
  name: 'failureRate',
  type: 'metric',
};
const DATA = {
  nodes: [
    {
      language: 'ruby',
      totalCount: 21,
      acceptanceRate: 0.625,
      shownCount: 8,
      acceptedCount: 5,
      rejectedCount: 8,
    },
    {
      language: 'python',
      totalCount: 14,
      acceptanceRate: 0.333,
      shownCount: 6,
      acceptedCount: 2,
      rejectedCount: 6,
    },
  ],
};

describe('SingleDimensionColumnChart', () => {
  let wrapper;

  const createComponent = (props = {}, provide = {}) => {
    wrapper = shallowMountExtended(SingleDimensionColumnChart, {
      provide,
      propsData: {
        data: DATA,
        dimension: DIMENSION,
        metrics: [TOTAL_COUNT],
        ...props,
      },
    });
  };

  const findColumnChart = () => wrapper.findComponent(GlColumnChart);
  const findStackedChart = () => wrapper.findComponent(GlStackedColumnChart);

  describe('with 1 metric', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders GlColumnChart', () => {
      expect(findColumnChart().exists()).toBe(true);
      expect(findStackedChart().exists()).toBe(false);
    });

    it('labels the y-axis with the metric name', () => {
      expect(findColumnChart().props('yAxisTitle')).toBe('Total count');
    });

    it('passes the primary bar series', () => {
      expect(findColumnChart().props('bars')).toEqual([
        {
          name: 'Total count',
          data: [
            ['ruby', 21],
            ['python', 14],
          ],
        },
      ]);
    });

    it('passes empty secondary data', () => {
      expect(findColumnChart().props('secondaryData')).toEqual([]);
    });
  });

  describe('with a time dimension', () => {
    const TIME_DIMENSION = {
      key: 'finished',
      label: 'Finished',
      name: 'finishedAt',
      type: 'dimension',
      parameters: { granularity: 'weekly' },
    };

    it('includes granularity in the x-axis title for GlColumnChart', () => {
      createComponent({ dimension: TIME_DIMENSION });

      expect(findColumnChart().props('xAxisTitle')).toBe('Finished (weekly)');
    });

    it('includes granularity in the x-axis title for GlStackedColumnChart', () => {
      createComponent({
        dimension: TIME_DIMENSION,
        metrics: [SHOWN, ACCEPTED, REJECTED],
      });

      expect(findStackedChart().props('xAxisTitle')).toBe('Finished (weekly)');
    });
  });

  describe('with 2 metrics (default — dual-axis)', () => {
    beforeEach(() => {
      createComponent({ metrics: [TOTAL_COUNT, ACCEPTANCE_RATE] });
    });

    it('renders GlColumnChart with dual-axis data', () => {
      expect(findColumnChart().exists()).toBe(true);
      expect(findStackedChart().exists()).toBe(false);
    });

    it('labels the left axis with metric[0] and right axis with metric[1]', () => {
      expect(findColumnChart().props('yAxisTitle')).toBe('Total count');
      expect(findColumnChart().props('secondaryDataTitle')).toBe('Acceptance rate');
    });

    it('passes metric[1] as secondary data', () => {
      expect(findColumnChart().props('secondaryData')).toEqual([
        {
          name: 'Acceptance rate',
          data: [
            ['ruby', 0.625],
            ['python', 0.333],
          ],
        },
      ]);
    });
  });

  describe('with 3+ metrics (grouped)', () => {
    beforeEach(() => {
      createComponent({ metrics: [SHOWN, ACCEPTED, REJECTED] });
    });

    it('renders GlStackedColumnChart in tiled presentation', () => {
      expect(findStackedChart().exists()).toBe(true);
      expect(findColumnChart().exists()).toBe(false);
      expect(findStackedChart().props('presentation')).toBe('tiled');
    });

    describe('when all metrics have the same unit', () => {
      it('labels the y-axis with the shared unit', () => {
        expect(findStackedChart().props('yAxisTitle')).toBe('Count');
      });
    });

    it('maps each metric to its own bar series', () => {
      expect(findStackedChart().props('bars')).toEqual([
        { name: 'Shown', data: [8, 6] },
        { name: 'Accepted', data: [5, 2] },
        { name: 'Rejected', data: [8, 6] },
      ]);
    });
  });

  describe('with 1 metric and stacked=true', () => {
    beforeEach(() => {
      createComponent({ stacked: true });
    });

    it('renders GlColumnChart, since a single series has nothing to stack against', () => {
      expect(findColumnChart().exists()).toBe(true);
      expect(findStackedChart().exists()).toBe(false);
    });

    it('labels the y-axis with the metric name', () => {
      expect(findColumnChart().props('yAxisTitle')).toBe('Total count');
    });
  });

  describe('with 2 metrics and stacked=true', () => {
    beforeEach(() => {
      createComponent({ metrics: [TOTAL_COUNT, ACCEPTANCE_RATE], stacked: true });
    });

    it('renders GlStackedColumnChart in stacked presentation', () => {
      expect(findStackedChart().exists()).toBe(true);
      expect(findStackedChart().props('presentation')).toBe('stacked');
    });

    describe('when metrics have mixed units', () => {
      it('leaves the y-axis title empty', () => {
        expect(findStackedChart().props('yAxisTitle')).toBe('');
      });
    });
  });

  describe('with 3+ metrics and stacked=true', () => {
    beforeEach(() => {
      createComponent({ metrics: [SHOWN, ACCEPTED, REJECTED], stacked: true });
    });

    it('renders GlStackedColumnChart in stacked presentation', () => {
      expect(findStackedChart().props('presentation')).toBe('stacked');
    });

    it('labels the y-axis with the shared unit', () => {
      expect(findStackedChart().props('yAxisTitle')).toBe('Count');
    });
  });

  describe('y-axis and tooltip formatting', () => {
    const yAxisOption = (chartWrapper) => chartWrapper.props('option').yAxis;

    it('formats the y-axis with the compact count formatter', () => {
      createComponent();

      expect(yAxisOption(findColumnChart()).axisLabel.formatter(2500000)).toBe('2.5M');
    });

    describe('when the metric is a quantile', () => {
      beforeEach(() => {
        createComponent({
          metrics: [DURATION_QUANTILE],
          data: { nodes: [{ language: 'ruby', durationQuantile: 90 }] },
        });
      });

      it('formats the y-axis as a compact duration', () => {
        expect(yAxisOption(findColumnChart()).axisLabel.formatter(10000)).toBe('2.8h');
      });
    });

    describe('when the metric is a rate', () => {
      beforeEach(() => {
        createComponent({
          metrics: [ACCEPTANCE_RATE],
          data: { nodes: [{ language: 'ruby', acceptanceRate: 0.5 }] },
        });
      });

      it('formats the y-axis as a percentage', () => {
        expect(yAxisOption(findColumnChart()).axisLabel.formatter(0.42)).toBe('42%');
      });
    });

    it('uses per-axis formatters in dual-axis mode (compact for count, % for rate)', () => {
      createComponent({ metrics: [TOTAL_COUNT, ACCEPTANCE_RATE] });

      const [primaryAxis, secondaryAxis] = yAxisOption(findColumnChart());
      expect(primaryAxis.axisLabel.formatter(2500000)).toBe('2.5M');
      expect(secondaryAxis.axisLabel.formatter(0.5)).toBe('50%');
    });

    describe('when all metrics share a unit', () => {
      let yAxis;

      beforeEach(() => {
        createComponent({ metrics: [SUCCESS_RATE, FAILURE_RATE], stacked: true });
        ({ yAxis } = findStackedChart().props('option'));
      });

      it('applies the shared formatter on a stacked chart', () => {
        expect(Array.isArray(yAxis)).toBe(true);
        expect(yAxis[0].axisLabel.formatter(0.42)).toBe('42%');
      });
    });

    describe('when 3+ count metrics share a unit', () => {
      let yAxis;

      beforeEach(() => {
        createComponent({ metrics: [SHOWN, ACCEPTED, REJECTED] });
        ({ yAxis } = findStackedChart().props('option'));
      });

      it('also applies the shared (compact) count formatter', () => {
        expect(Array.isArray(yAxis)).toBe(true);
        expect(yAxis[0].axisLabel.formatter(1500000)).toBe('1.5M');
      });
    });

    it('omits the y-axis formatter on a stacked chart with mixed units', () => {
      createComponent({ metrics: [SUCCESS_RATE, DURATION_QUANTILE, TOTAL_COUNT] });

      expect(findStackedChart().props('option').yAxis).toBeUndefined();
    });

    it('omits the y-axis formatter for 2 stacked metrics with mixed units', () => {
      createComponent({ metrics: [TOTAL_COUNT, ACCEPTANCE_RATE], stacked: true });

      expect(findStackedChart().props('option').yAxis).toBeUndefined();
    });
  });

  describe('with an unaliased parameterised metric', () => {
    const PARAMETERISED_METRIC = {
      key: 'durationQuantile',
      field: 'durationQuantile',
      label: 'Duration quantile',
      type: 'metric',
      parameters: { quantile: 0.5 },
    };

    it('uses the parameterised label as the y-axis title', () => {
      createComponent({
        metrics: [PARAMETERISED_METRIC],
        data: { nodes: [{ language: 'ruby', durationQuantile: 3661 }] },
      });

      expect(findColumnChart().props('yAxisTitle')).toBe('Duration quantile (0.5)');
    });

    it('names the bar series with the parameterised label', () => {
      createComponent({
        metrics: [PARAMETERISED_METRIC],
        data: { nodes: [{ language: 'ruby', durationQuantile: 3661 }] },
      });

      expect(findColumnChart().props('bars')).toEqual([
        { name: 'Duration quantile (0.5)', data: [['ruby', 3661]] },
      ]);
    });

    it('uses the parameterised label as the secondary data title in dual-axis mode', () => {
      createComponent({ metrics: [TOTAL_COUNT, PARAMETERISED_METRIC] });

      expect(findColumnChart().props('secondaryDataTitle')).toBe('Duration quantile (0.5)');
    });
  });

  describe('with an aliased parameterised metric', () => {
    const ALIASED_METRIC = {
      key: 'p50',
      field: 'durationQuantile',
      label: 'Duration P50',
      type: 'metric',
      parameters: { quantile: 0.5 },
    };

    it('uses the alias label as-is for the y-axis title', () => {
      createComponent({
        metrics: [ALIASED_METRIC],
        data: { nodes: [{ language: 'ruby', p50: 3661 }] },
      });

      expect(findColumnChart().props('yAxisTitle')).toBe('Duration P50');
    });

    it('resolves the formatter from the base field name, not the alias', () => {
      createComponent({
        metrics: [ALIASED_METRIC],
        data: { nodes: [{ language: 'ruby', p50: 3661 }] },
      });

      const { yAxis } = findColumnChart().props('option');
      expect(yAxis.axisLabel.formatter(10000)).toBe('2.8h');
    });

    it('uses per-axis formatters in dual-axis mode with an aliased metric', () => {
      createComponent({ metrics: [ALIASED_METRIC, ACCEPTANCE_RATE] });

      const [primaryAxis, secondaryAxis] = findColumnChart().props('option').yAxis;
      expect(primaryAxis.axisLabel.formatter(10000)).toBe('2.8h');
      expect(secondaryAxis.axisLabel.formatter(0.5)).toBe('50%');
    });
  });

  describe('rendered tooltip', () => {
    // Stub the chart and render its `#tooltip-content` slot with fixed params,
    // so we can assert on the resulting tooltip DOM rather than reaching into
    // component internals.
    const mountWithTooltip = ({ metrics, stacked = false, seriesData, data = DATA }) => {
      const stub = chartTooltipStub({ seriesData });
      return mountExtended(SingleDimensionColumnChart, {
        propsData: { data, dimension: DIMENSION, metrics, stacked },
        stubs: { GlColumnChart: stub, GlStackedColumnChart: stub },
      });
    };

    describe('when units differ across metrics', () => {
      let w;

      beforeEach(() => {
        w = mountWithTooltip({
          metrics: [ACCEPTANCE_RATE, DURATION_QUANTILE],
          seriesData: [
            { seriesName: 'Acceptance rate', value: ['ruby', 0.819], color: '#aaa' },
            { seriesName: 'p95', value: ['ruby', 5252], color: '#bbb' },
          ],
        });
      });

      it('formats each series with its own unit', () => {
        expect(w.text()).toContain('81.9%');
        expect(w.text()).toContain('1h 27m 32s');
      });
    });

    it('renders unknown series labels through identity (no unit mapping)', () => {
      const w = mountWithTooltip({
        metrics: [DURATION_QUANTILE],
        seriesData: [{ seriesName: 'Unknown', value: ['ruby', 3661], color: '#aaa' }],
      });

      expect(w.text()).toContain('3661');
      expect(w.text()).not.toContain('1h 1m 1s');
    });

    it('formats tooltip values per-series on the stacked chart (scalar params)', () => {
      const w = mountWithTooltip({
        metrics: [SHOWN, ACCEPTED, REJECTED],
        seriesData: [
          { seriesName: 'Shown', value: 1234, color: '#aaa' },
          { seriesName: 'Accepted', value: 567, color: '#bbb' },
        ],
      });

      expect(w.text()).toContain('1,234');
      expect(w.text()).toContain('567');
    });
  });

  describe('accessible title', () => {
    it('names the chart with the panel title inside a dashboard panel', () => {
      createComponent({}, { getVisualizationTitle: () => 'Panel title' });

      expect(findColumnChart().attributes('accessible-title')).toBe('Panel title');
    });

    it('has no chart title outside a dashboard panel', () => {
      createComponent();

      expect(findColumnChart().attributes('accessible-title')).toBe('');
    });
  });

  describe('chart height', () => {
    it.each`
      case                       | metrics                           | findChart
      ${'one metric'}            | ${[TOTAL_COUNT]}                  | ${findColumnChart}
      ${'two metrics'}           | ${[TOTAL_COUNT, ACCEPTANCE_RATE]} | ${findColumnChart}
      ${'three or more metrics'} | ${[TOTAL_COUNT, SHOWN, ACCEPTED]} | ${findStackedChart}
    `('fits the tile inside a dashboard panel with $case', ({ metrics, findChart }) => {
      createComponent({ metrics }, { fitChartToPanel: true });

      expect(findChart().props('height')).toBe('auto');
    });

    describe('when stacked', () => {
      beforeEach(() => {
        createComponent(
          { metrics: [TOTAL_COUNT, SHOWN], stacked: true },
          { fitChartToPanel: true },
        );
      });

      it('fits the tile', () => {
        expect(findStackedChart().props('height')).toBe('auto');
      });
    });

    it('keeps the default height outside a dashboard panel', () => {
      createComponent();

      expect(findColumnChart().props('height')).toBeNull();
    });
  });

  describe('chart style', () => {
    const withStyle = (style) => ({ [CHART_STYLER_INJECTION_KEY]: createStyler(style) });
    const findTooltipSwatches = () =>
      wrapper.findComponent(StyledTooltipContent).findAllComponents(GlChartSeriesLabel);
    const valuesOf = ({ data }) => data.map(({ value }) => value);
    const capsOf = ({ data }) => data.map(({ itemStyle }) => itemStyle.borderRadius);

    describe('when the style is modern with a single metric', () => {
      beforeEach(() => {
        createComponent({}, withStyle(CHART_STYLE_MODERN));
      });

      it('places each value on its category', () => {
        const [bar] = findColumnChart().props('bars');

        expect(bar.name).toBe('Total count');
        expect(valuesOf(bar)).toEqual([21, 14]);
        expect(findColumnChart().props('option').xAxis.data).toEqual(['ruby', 'python']);
      });

      it('rounds the top of each column', () => {
        const [bar] = findColumnChart().props('bars');

        expect(capsOf(bar)).toEqual([
          [8, 8, 0, 0],
          [8, 8, 0, 0],
        ]);
      });

      it('merges the column chart option under its own axes', () => {
        const { xAxis, yAxis } = findColumnChart().props('option');

        expect(xAxis.axisPointer.type).toBe('shadow');
        expect(yAxis.axisLabel.formatter(2500000)).toBe('2.5M');
      });
    });

    describe('when the style is modern with a single metric and stacked', () => {
      beforeEach(() => {
        createComponent({ stacked: true }, withStyle(CHART_STYLE_MODERN));
      });

      it('draws every bar without a stack gap border', () => {
        const [bar] = findColumnChart().props('bars');

        expect(bar.data.map(({ itemStyle }) => itemStyle.borderWidth)).toEqual([0, 0]);
      });
    });

    describe('when the style is modern with stacked metrics', () => {
      beforeEach(() => {
        createComponent(
          { metrics: [SHOWN, ACCEPTED], stacked: true },
          withStyle(CHART_STYLE_MODERN),
        );
      });

      it('rounds only the top segment of a stacked column', () => {
        const [shown, accepted] = findStackedChart().props('bars');

        expect(capsOf(shown)[0]).toBe(0);
        expect(capsOf(accepted)[0]).toEqual([8, 8, 0, 0]);
      });

      it('colors each series from the styler palette', () => {
        expect(findStackedChart().props('customPalette')).toEqual([
          'light-dark(#1f73ca, #3f8edd)',
          'light-dark(#c74816, #e95f21)',
        ]);
      });

      it('formats the y-axis with the compact formatter', () => {
        expect(findStackedChart().props('option').yAxis[0].axisLabel.formatter(2500000)).toBe(
          '2.5M',
        );
      });
    });

    describe('when the style is modern and the top metric of a category is zero', () => {
      beforeEach(() => {
        createComponent(
          {
            metrics: [SHOWN, ACCEPTED],
            stacked: true,
            data: {
              nodes: [
                { language: 'ruby', shownCount: 8, acceptedCount: 5 },
                { language: 'go', shownCount: 3, acceptedCount: 0 },
              ],
            },
          },
          withStyle(CHART_STYLE_MODERN),
        );
      });

      it('rounds the segment below it instead', () => {
        const [shown, accepted] = findStackedChart().props('bars');

        expect(capsOf(shown)[1]).toEqual([8, 8, 0, 0]);
        expect(capsOf(accepted)[1]).toBe(0);
      });
    });

    describe('when the style is modern with three metrics', () => {
      beforeEach(() => {
        createComponent({ metrics: [SHOWN, ACCEPTED, REJECTED] }, withStyle(CHART_STYLE_MODERN));
      });

      it('rounds every grouped column', () => {
        expect(
          findStackedChart()
            .props('bars')
            .map((bar) => capsOf(bar)[0]),
        ).toEqual([
          [8, 8, 0, 0],
          [8, 8, 0, 0],
          [8, 8, 0, 0],
        ]);
      });
    });

    describe('when the style is modern with a secondary y-axis', () => {
      beforeEach(() => {
        createComponent({ metrics: [TOTAL_COUNT, ACCEPTANCE_RATE] }, withStyle(CHART_STYLE_MODERN));
      });

      it('passes the unstyled bars', () => {
        expect(findColumnChart().props('bars')).toEqual([
          {
            name: 'Total count',
            data: [
              ['ruby', 21],
              ['python', 14],
            ],
          },
        ]);
      });

      it('passes the unstyled option', () => {
        expect(findColumnChart().props('option').xAxis.axisPointer).toBeUndefined();
      });
    });

    describe('when the style is modern and the tooltip opens', () => {
      const mountWithTooltip = ({ metrics, seriesData, stacked = true }) => {
        const stub = chartTooltipStub({ seriesData });
        wrapper = mountExtended(SingleDimensionColumnChart, {
          propsData: { data: DATA, dimension: DIMENSION, metrics, stacked },
          provide: withStyle(CHART_STYLE_MODERN),
          stubs: { GlColumnChart: stub, GlStackedColumnChart: stub },
        });
      };
      const findTotal = () => wrapper.findByTestId('styled-tooltip-total');

      describe('with stacked metrics that share a unit', () => {
        beforeEach(() => {
          mountWithTooltip({
            metrics: [SHOWN, ACCEPTED],
            seriesData: [
              { seriesName: 'Shown', seriesIndex: 0, value: 1234 },
              { seriesName: 'Accepted', seriesIndex: 1, value: 567 },
            ],
          });
        });

        it('adds a total', () => {
          expect(findTotal().text()).toContain('1,801');
        });
      });

      describe('with stacked rates', () => {
        beforeEach(() => {
          mountWithTooltip({
            metrics: [SUCCESS_RATE, FAILURE_RATE],
            seriesData: [
              { seriesName: 'Success rate', seriesIndex: 0, value: 0.75 },
              { seriesName: 'Failure rate', seriesIndex: 1, value: 0.25 },
            ],
          });
        });

        it('leaves out the total, as rates do not add up', () => {
          expect(findTotal().exists()).toBe(false);
        });
      });

      describe('with a stacked sum and mean of the same unit', () => {
        beforeEach(() => {
          mountWithTooltip({
            metrics: [
              { ...TOTAL_COUNT, key: 'createdMrCountSum', label: 'Created MRs' },
              { ...TOTAL_COUNT, key: 'createdMrCountMean', label: 'Mean created MRs' },
            ],
            seriesData: [
              { seriesName: 'Created MRs', seriesIndex: 0, value: 12 },
              { seriesName: 'Mean created MRs', seriesIndex: 1, value: 3 },
            ],
          });
        });

        it('leaves out the total, as a mean does not add up', () => {
          expect(findTotal().exists()).toBe(false);
        });
      });

      describe('with a stacked count and sum of different units', () => {
        beforeEach(() => {
          mountWithTooltip({
            metrics: [TOTAL_COUNT, { ...TOTAL_COUNT, key: 'creditsUsedSum', label: 'Credits' }],
            seriesData: [
              { seriesName: 'Total count', seriesIndex: 0, value: 21 },
              { seriesName: 'Credits', seriesIndex: 1, value: 4.5 },
            ],
          });
        });

        it('leaves out the total, as the units differ', () => {
          expect(findTotal().exists()).toBe(false);
        });
      });

      describe('with grouped metrics that share a unit', () => {
        beforeEach(() => {
          mountWithTooltip({
            metrics: [SHOWN, ACCEPTED, REJECTED],
            stacked: false,
            seriesData: [
              { seriesName: 'Shown', seriesIndex: 0, value: 8 },
              { seriesName: 'Accepted', seriesIndex: 1, value: 5 },
              { seriesName: 'Rejected', seriesIndex: 2, value: 8 },
            ],
          });
        });

        it('leaves out the total', () => {
          expect(findTotal().exists()).toBe(false);
        });
      });

      describe('with stacked metrics of mixed units', () => {
        beforeEach(() => {
          mountWithTooltip({
            metrics: [TOTAL_COUNT, ACCEPTANCE_RATE],
            seriesData: [
              { seriesName: 'Total count', seriesIndex: 0, value: 21 },
              { seriesName: 'Acceptance rate', seriesIndex: 1, value: 0.625 },
            ],
          });
        });

        it('shows each value in its own unit', () => {
          expect(wrapper.text()).toContain('62.5%');
        });

        it('leaves out the total', () => {
          expect(findTotal().exists()).toBe(false);
        });
      });
    });

    describe('when the style is modern and the real chart is hovered', () => {
      beforeEach(async () => {
        wrapper = mountExtended(SingleDimensionColumnChart, {
          propsData: { data: DATA, dimension: DIMENSION, metrics: [TOTAL_COUNT] },
          provide: withStyle(CHART_STYLE_MODERN),
          stubs: realChartStubs(),
        });

        await hoverRealChart(wrapper, { row: 0, name: 'ruby' });
      });

      it('titles the tooltip with the category', () => {
        expect(wrapper.text()).toContain('ruby (Language)');
      });

      it('lists the formatted value', () => {
        expect(wrapper.text()).toContain('21');
      });

      it('colors the swatch with the series color', () => {
        expect(findTooltipSwatches().at(0).props('color')).toBe('light-dark(#1f73ca, #3f8edd)');
      });
    });

    describe('when the style is classic', () => {
      beforeEach(() => {
        createComponent(
          { metrics: [SHOWN, ACCEPTED], stacked: true },
          withStyle(CHART_STYLE_CLASSIC),
        );
      });

      it('passes the unstyled bars', () => {
        expect(findStackedChart().props('bars')).toEqual([
          { name: 'Shown', data: [8, 6] },
          { name: 'Accepted', data: [5, 2] },
        ]);
      });

      it('passes no palette and the unstyled option', () => {
        expect(findStackedChart().props('customPalette')).toBeNull();
        expect(findStackedChart().props('option').xAxis.axisPointer).toBeUndefined();
      });
    });

    describe('when the style changes from modern to classic', () => {
      let drawnBefore;

      beforeEach(async () => {
        const style = ref(CHART_STYLE_MODERN);
        createComponent(
          { metrics: [SHOWN, ACCEPTED], stacked: true },
          { [CHART_STYLER_INJECTION_KEY]: computed(() => createStyler(style.value)) },
        );
        drawnBefore = findStackedChart().element;

        style.value = CHART_STYLE_CLASSIC;
        await nextTick();
      });

      it('passes the classic bars', () => {
        expect(findStackedChart().props('bars')).toEqual([
          { name: 'Shown', data: [8, 6] },
          { name: 'Accepted', data: [5, 2] },
        ]);
        expect(findStackedChart().props('customPalette')).toBeNull();
      });

      it('draws a new chart, as GlChart would merge into the old options', () => {
        expect(findStackedChart().element).not.toBe(drawnBefore);
      });
    });

    describe('when the style changes from classic to modern', () => {
      let drawnBefore;

      beforeEach(async () => {
        const style = ref(CHART_STYLE_CLASSIC);
        createComponent(
          { metrics: [SHOWN, ACCEPTED], stacked: true },
          { [CHART_STYLER_INJECTION_KEY]: computed(() => createStyler(style.value)) },
        );
        drawnBefore = findStackedChart().element;

        style.value = CHART_STYLE_MODERN;
        await nextTick();
      });

      it('passes the modern palette', () => {
        expect(findStackedChart().props('customPalette')).toEqual([
          'light-dark(#1f73ca, #3f8edd)',
          'light-dark(#c74816, #e95f21)',
        ]);
      });

      it('draws a new chart, as GlChart would merge into the old options', () => {
        expect(findStackedChart().element).not.toBe(drawnBefore);
      });
    });

    describe('when the style changes from modern to classic with a secondary y-axis', () => {
      let drawnBefore;

      beforeEach(async () => {
        const style = ref(CHART_STYLE_MODERN);
        createComponent(
          { metrics: [TOTAL_COUNT, ACCEPTANCE_RATE] },
          { [CHART_STYLER_INJECTION_KEY]: computed(() => createStyler(style.value)) },
        );
        drawnBefore = findColumnChart().element;

        style.value = CHART_STYLE_CLASSIC;
        await nextTick();
      });

      it('keeps the chart, as a chart with a secondary y-axis is not styled', () => {
        expect(findColumnChart().element).toBe(drawnBefore);
      });
    });

    describe('when the style changes from modern to classic with a single metric', () => {
      let drawnBefore;

      beforeEach(async () => {
        const style = ref(CHART_STYLE_MODERN);
        createComponent(
          {},
          { [CHART_STYLER_INJECTION_KEY]: computed(() => createStyler(style.value)) },
        );
        drawnBefore = findColumnChart().element;

        style.value = CHART_STYLE_CLASSIC;
        await nextTick();
      });

      it('passes the classic bars', () => {
        expect(findColumnChart().props('bars')).toEqual([
          {
            name: 'Total count',
            data: [
              ['ruby', 21],
              ['python', 14],
            ],
          },
        ]);
      });

      it('draws a new chart, as GlChart would merge into the old options', () => {
        expect(findColumnChart().element).not.toBe(drawnBefore);
      });
    });

    describe('when the style is modern and a stacked metric is removed', () => {
      let drawnBefore;

      beforeEach(async () => {
        createComponent(
          { metrics: [SHOWN, ACCEPTED, REJECTED], stacked: true },
          withStyle(CHART_STYLE_MODERN),
        );
        drawnBefore = findStackedChart().element;

        await wrapper.setProps({ metrics: [SHOWN, ACCEPTED] });
      });

      it('draws a new chart, as GlChart would keep drawing the removed series', () => {
        expect(findStackedChart().element).not.toBe(drawnBefore);
      });
    });

    describe('when the style is modern and only the data of stacked metrics changes', () => {
      let drawnBefore;

      beforeEach(async () => {
        createComponent(
          { metrics: [SHOWN, ACCEPTED], stacked: true },
          withStyle(CHART_STYLE_MODERN),
        );
        drawnBefore = findStackedChart().element;

        await wrapper.setProps({ data: { nodes: DATA.nodes.slice(0, 1) } });
      });

      it('keeps the chart and passes the new data', () => {
        expect(findStackedChart().element).toBe(drawnBefore);
        expect(findStackedChart().props('groupBy')).toHaveLength(1);
      });
    });

    describe('when the style is modern and the single metric changes', () => {
      let drawnBefore;

      beforeEach(async () => {
        createComponent({}, withStyle(CHART_STYLE_MODERN));
        drawnBefore = findColumnChart().element;

        await wrapper.setProps({ metrics: [SHOWN] });
      });

      it('draws a new chart, as GlChart would keep drawing the old series', () => {
        expect(findColumnChart().element).not.toBe(drawnBefore);
      });
    });
  });
});
