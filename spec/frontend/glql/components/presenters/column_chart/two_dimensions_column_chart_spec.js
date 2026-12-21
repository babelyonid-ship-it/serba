import { computed, nextTick, ref } from 'vue';
import { GlChartSeriesLabel, GlStackedColumnChart } from '@gitlab/ui/src/charts';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import {
  CHART_STYLE_CLASSIC,
  CHART_STYLE_MODERN,
  CHART_STYLER_INJECTION_KEY,
  createStyler,
} from '~/explore/analytics_dashboards/components/visualizations/chart_styles';
import TwoDimensionsColumnChart from '~/glql/components/presenters/column_chart/two_dimensions_column_chart.vue';
import StyledTooltipContent from '~/glql/components/presenters/chart/styled_tooltip_content.vue';
import { chartTooltipStub, hoverRealChart, realChartStubs } from '../../../chart_helpers';

const PRIMARY_DIM = { key: 'user', label: 'User', name: 'user', type: 'dimension' };
const SECONDARY_DIM = { key: 'language', label: 'Language', name: 'language', type: 'dimension' };
const METRIC = { key: 'totalCount', label: 'Total count', name: 'totalCount', type: 'metric' };
const DATA = {
  nodes: [
    { user: 'u0', language: 'ruby', totalCount: 12 },
    { user: 'u0', language: 'python', totalCount: 6 },
    { user: 'u2', language: 'ruby', totalCount: 6 },
    { user: 'u2', language: 'python', totalCount: 5 },
  ],
};

const PAGE_NODES = [
  { user: 'u0', language: 'ruby', totalCount: 1 },
  { user: 'u1', language: 'go', totalCount: 9 },
  { user: 'u1', language: 'ruby', totalCount: 2 },
  { user: 'u2', language: 'python', totalCount: 1 },
  { user: 'u2', language: 'rust', totalCount: 1 },
];

describe('TwoDimensionsColumnChart', () => {
  let wrapper;

  const createComponent = (props = {}, provide = {}) => {
    wrapper = shallowMountExtended(TwoDimensionsColumnChart, {
      provide,
      propsData: {
        data: DATA,
        primaryDimension: PRIMARY_DIM,
        secondaryDimension: SECONDARY_DIM,
        metric: METRIC,
        ...props,
      },
    });
  };

  const findChart = () => wrapper.findComponent(GlStackedColumnChart);

  beforeEach(() => {
    createComponent();
  });

  it('renders GlStackedColumnChart with stacked presentation', () => {
    expect(findChart().exists()).toBe(true);
    expect(findChart().props('presentation')).toBe('stacked');
  });

  it('groups by the primary dimension with the secondary dimension as bar names', () => {
    expect(findChart().props('groupBy')).toEqual(['u0', 'u2']);
    expect(findChart().props('bars')).toEqual([
      { name: 'ruby', data: [12, 6] },
      { name: 'python', data: [6, 5] },
    ]);
  });

  it('leaves pairs with no row empty rather than zero', () => {
    createComponent({ data: { nodes: DATA.nodes.slice(0, 3) } });

    expect(findChart().props('bars')[1]).toEqual({ name: 'python', data: [6, '-'] });
  });

  describe('with a page', () => {
    it('slices the groups but keeps every series, so order and color hold across pages', () => {
      createComponent({ data: { nodes: PAGE_NODES }, page: 1, pageSize: 1 });

      expect(findChart().props('groupBy')).toEqual(['u1']);
      expect(findChart().props('bars')).toEqual([
        { name: 'ruby', data: [2] },
        { name: 'go', data: [9] },
        { name: 'python', data: ['-'] },
        { name: 'rust', data: ['-'] },
      ]);
    });

    it('ranks and folds series over every page, not only the one shown', () => {
      createComponent({ data: { nodes: PAGE_NODES }, maxSeries: 2, page: 0, pageSize: 1 });

      expect(findChart().props('groupBy')).toEqual(['u0']);
      expect(findChart().props('bars')).toEqual([
        { name: 'go', data: ['-'] },
        { name: 'ruby', data: [1] },
        { name: 'Other (2)', data: ['-'] },
      ]);
    });
  });

  describe('with maxSeries', () => {
    const nodes = [
      { user: 'u0', language: 'go', totalCount: 1 },
      { user: 'u0', language: 'ruby', totalCount: 12 },
      { user: 'u0', language: 'python', totalCount: 6 },
      { user: 'u0', language: 'rust', totalCount: 2 },
      { user: 'u2', language: 'ruby', totalCount: 6 },
      { user: 'u2', language: 'python', totalCount: 5 },
      { user: 'u2', language: 'rust', totalCount: 3 },
    ];

    it('keeps the biggest series and folds the rest into Other, skipping empty cells', () => {
      createComponent({ data: { nodes }, maxSeries: 2 });

      expect(findChart().props('bars')).toEqual([
        { name: 'ruby', data: [12, 6] },
        { name: 'python', data: [6, 5] },
        { name: 'Other (2)', data: [3, 3] },
      ]);
    });

    describe('when none of the folded series have a value in a cell', () => {
      beforeEach(() => {
        createComponent({
          data: {
            nodes: [
              { user: 'u0', language: 'ruby', totalCount: 12 },
              { user: 'u0', language: 'go', totalCount: 1 },
              { user: 'u0', language: 'rust', totalCount: 2 },
              { user: 'u2', language: 'ruby', totalCount: 6 },
            ],
          },
          maxSeries: 1,
        });
      });

      it('keeps a cell empty', () => {
        expect(findChart().props('bars')).toEqual([
          { name: 'ruby', data: [12, 6] },
          { name: 'Other (2)', data: [3, '-'] },
        ]);
      });
    });

    it('leaves a single series past the limit as-is', () => {
      createComponent({ data: { nodes }, maxSeries: 3 });

      expect(
        findChart()
          .props('bars')
          .map(({ name }) => name),
      ).toEqual(['ruby', 'python', 'rust', 'go']);
    });
  });

  it('labels the axes from both dimensions and the metric', () => {
    expect(findChart().props('xAxisTitle')).toBe('User by Language');
    expect(findChart().props('yAxisTitle')).toBe('Total count');
  });

  describe('with a time dimension', () => {
    it('includes granularity in the x-axis title', () => {
      const timeDim = {
        key: 'finished',
        label: 'Finished',
        name: 'finishedAt',
        type: 'dimension',
        parameters: { granularity: 'monthly' },
      };

      createComponent({ primaryDimension: timeDim });

      expect(findChart().props('xAxisTitle')).toBe('Finished (monthly) by Language');
    });
  });

  describe('y-axis and tooltip formatting', () => {
    const yAxisOption = () => findChart().props('option').yAxis;

    it('passes yAxis as an array (so the formatter merges) and uses compact count notation', () => {
      expect(Array.isArray(yAxisOption())).toBe(true);
      expect(yAxisOption()[0].axisLabel.formatter(2500000)).toBe('2.5M');
    });

    describe('when the metric is a quantile', () => {
      beforeEach(() => {
        wrapper = shallowMountExtended(TwoDimensionsColumnChart, {
          propsData: {
            data: DATA,
            primaryDimension: PRIMARY_DIM,
            secondaryDimension: SECONDARY_DIM,
            metric: {
              key: 'durationQuantile',
              label: 'p95',
              name: 'durationQuantile',
              type: 'metric',
            },
          },
        });
      });

      it('formats the y-axis as a compact duration', () => {
        expect(yAxisOption()[0].axisLabel.formatter(10000)).toBe('2.8h');
      });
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
      createComponent({ metric: PARAMETERISED_METRIC });

      expect(findChart().props('yAxisTitle')).toBe('Duration quantile (0.5)');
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

    it('resolves the formatter from the base field name, not the alias', () => {
      createComponent({ metric: ALIASED_METRIC });

      const { yAxis } = findChart().props('option');
      expect(yAxis[0].axisLabel.formatter(10000)).toBe('2.8h');
    });

    it('uses the alias label as-is for the y-axis title', () => {
      createComponent({ metric: ALIASED_METRIC });

      expect(findChart().props('yAxisTitle')).toBe('Duration P50');
    });
  });

  describe('rendered tooltip', () => {
    it('formats tooltip values with the metric unit, regardless of series label', () => {
      const w = mountExtended(TwoDimensionsColumnChart, {
        propsData: {
          data: DATA,
          primaryDimension: PRIMARY_DIM,
          secondaryDimension: SECONDARY_DIM,
          metric: METRIC,
        },
        stubs: {
          GlStackedColumnChart: chartTooltipStub({
            seriesData: [
              { seriesName: 'ruby', value: ['u0', 1234], color: '#aaa' },
              { seriesName: 'python', value: ['u0', 567], color: '#bbb' },
            ],
          }),
        },
      });

      expect(w.text()).toContain('1,234');
      expect(w.text()).toContain('567');
    });

    it('omits padded pairs but keeps genuine zeros', () => {
      const w = mountExtended(TwoDimensionsColumnChart, {
        propsData: {
          data: DATA,
          primaryDimension: PRIMARY_DIM,
          secondaryDimension: SECONDARY_DIM,
          metric: METRIC,
        },
        stubs: {
          GlStackedColumnChart: chartTooltipStub({
            seriesData: [
              { seriesName: 'ruby', value: 0, color: '#aaa' },
              { seriesName: 'python', value: '-', color: '#bbb' },
            ],
          }),
        },
      });

      expect(w.text()).toContain('ruby');
      expect(w.text()).not.toContain('python');
    });
  });

  describe('accessible title', () => {
    it('names the chart with the panel title inside a dashboard panel', () => {
      createComponent({}, { getVisualizationTitle: () => 'Panel title' });

      expect(findChart().attributes('accessible-title')).toBe('Panel title');
    });

    it('has no chart title outside a dashboard panel', () => {
      createComponent();

      expect(findChart().attributes('accessible-title')).toBe('');
    });
  });

  describe('chart height', () => {
    it('fits the tile inside a dashboard panel', () => {
      createComponent({}, { fitChartToPanel: true });

      expect(findChart().props('height')).toBe('auto');
    });

    it('keeps the default height outside a dashboard panel', () => {
      expect(findChart().props('height')).toBeNull();
    });
  });

  describe('chart style', () => {
    const withStyle = (style) => ({ [CHART_STYLER_INJECTION_KEY]: createStyler(style) });
    const findTooltipSwatches = () =>
      wrapper.findComponent(StyledTooltipContent).findAllComponents(GlChartSeriesLabel);
    const PARTIAL_DATA = { nodes: DATA.nodes.slice(0, 3) };
    const GAP_DATA = {
      nodes: [
        { user: 'u0', language: 'ruby', totalCount: 12 },
        { user: 'u0', language: 'python', totalCount: 6 },
        { user: 'u2', language: 'python', totalCount: 5 },
      ],
    };
    const valuesOf = ({ data }) => data.map(({ value }) => value);
    const capsOf = ({ data }) => data.map(({ itemStyle }) => itemStyle.borderRadius);
    const propsFor = (data) => ({
      data,
      primaryDimension: PRIMARY_DIM,
      secondaryDimension: SECONDARY_DIM,
      metric: METRIC,
    });

    describe('when the style is modern', () => {
      beforeEach(() => {
        createComponent({ data: PARTIAL_DATA }, withStyle(CHART_STYLE_MODERN));
      });

      it('keeps the values of each series, leaving empty cells empty', () => {
        const [ruby, python] = findChart().props('bars');

        expect(ruby.data.map(({ value }) => value)).toEqual([12, 6]);
        expect(python.data.map(({ value }) => value)).toEqual([6, '-']);
      });

      it('rounds the top segment of each stack', () => {
        const [ruby, python] = findChart().props('bars');

        expect(python.data[0].itemStyle.borderRadius).toEqual([8, 8, 0, 0]);
        expect(ruby.data[1].itemStyle.borderRadius).toEqual([8, 8, 0, 0]);
        expect(ruby.data[0].itemStyle.borderRadius).toBe(0);
      });

      it('merges the column chart option under its own axes', () => {
        const { xAxis, yAxis } = findChart().props('option');

        expect(xAxis.axisPointer).toMatchObject({ type: 'shadow' });
        expect(yAxis[0].axisLabel.formatter(2500000)).toBe('2.5M');
      });

      it('colors each series from the styler palette', () => {
        expect(findChart().props('customPalette')).toEqual([
          'light-dark(#1f73ca, #3f8edd)',
          'light-dark(#c74816, #e95f21)',
        ]);
      });
    });

    describe('when the style is modern and the real chart is hovered on a gap', () => {
      beforeEach(async () => {
        wrapper = mountExtended(TwoDimensionsColumnChart, {
          propsData: propsFor(GAP_DATA),
          provide: withStyle(CHART_STYLE_MODERN),
          stubs: realChartStubs(),
        });

        await hoverRealChart(wrapper, { row: 1, name: 'u2' });
      });

      it('titles the tooltip with the category and both dimensions', () => {
        expect(wrapper.text()).toContain('u2 (User by Language)');
      });

      it('lists the series without a value last, as no data', () => {
        expect(wrapper.text()).toMatch(/python\s+5\s+ruby\s+No data/);
      });

      it('colors each swatch with its series color', () => {
        const colors = findTooltipSwatches().wrappers.map((label) => label.props('color'));

        expect(colors).toEqual(['light-dark(#c74816, #e95f21)', 'light-dark(#1f73ca, #3f8edd)']);
      });

      it('shows no total, as only one series has a value', () => {
        expect(wrapper.findByTestId('styled-tooltip-total').exists()).toBe(false);
      });
    });

    describe('when the style is modern and the real chart is hovered on two values', () => {
      beforeEach(async () => {
        wrapper = mountExtended(TwoDimensionsColumnChart, {
          propsData: propsFor(PARTIAL_DATA),
          provide: withStyle(CHART_STYLE_MODERN),
          stubs: realChartStubs(),
        });

        await hoverRealChart(wrapper, { row: 0, name: 'u0' });
      });

      it('shows the total of both series', () => {
        expect(wrapper.findByTestId('styled-tooltip-total').text()).toContain('18');
      });
    });

    describe('when the style is modern and the tooltip opens on two values', () => {
      const CREDITS_SUM = { ...METRIC, key: 'Credits', field: 'creditsUsedSum', label: 'Credits' };
      const MR_COUNT_MEAN = { ...METRIC, key: 'createdMrCountMean', label: 'Mean MRs' };
      const DURATION_P50 = {
        ...METRIC,
        key: 'durationQuantile',
        label: 'Duration quantile',
        parameters: { quantile: 0.5 },
      };

      const mountWithMetric = (metric) => {
        wrapper = mountExtended(TwoDimensionsColumnChart, {
          propsData: { ...propsFor(DATA), metric },
          provide: withStyle(CHART_STYLE_MODERN),
          stubs: {
            GlStackedColumnChart: chartTooltipStub({
              seriesData: [
                { seriesName: 'ruby', seriesIndex: 0, value: 12 },
                { seriesName: 'python', seriesIndex: 1, value: 6 },
              ],
            }),
          },
        });
      };
      const findTotal = () => wrapper.findByTestId('styled-tooltip-total');

      describe.each`
        description         | metric
        ${'a count'}        | ${METRIC}
        ${'an aliased sum'} | ${CREDITS_SUM}
      `('with $description', ({ metric }) => {
        beforeEach(() => {
          mountWithMetric(metric);
        });

        it('shows the total', () => {
          expect(findTotal().exists()).toBe(true);
        });
      });

      describe.each`
        description     | metric
        ${'a mean'}     | ${MR_COUNT_MEAN}
        ${'a quantile'} | ${DURATION_P50}
      `('with $description', ({ metric }) => {
        beforeEach(() => {
          mountWithMetric(metric);
        });

        it('leaves out the total, as it does not add up', () => {
          expect(findTotal().exists()).toBe(false);
        });
      });

      const USERS_COUNT = { ...METRIC, key: 'usersCount', label: 'Users' };
      const RETURNING_USERS = {
        ...METRIC,
        key: 'Returning',
        field: 'returningUsersCount',
        label: 'Returning',
      };

      describe.each`
        description                           | metric
        ${'a count of unique users'}          | ${USERS_COUNT}
        ${'an aliased count of unique users'} | ${RETURNING_USERS}
      `('with $description', ({ metric }) => {
        beforeEach(() => {
          mountWithMetric(metric);
        });

        it('leaves out the total, as a user in two series would be counted twice', () => {
          expect(findTotal().exists()).toBe(false);
        });
      });
    });

    describe('when the style is modern with a page', () => {
      beforeEach(() => {
        createComponent(
          { data: { nodes: PAGE_NODES }, page: 1, pageSize: 1 },
          withStyle(CHART_STYLE_MODERN),
        );
      });

      it('draws only the rows of the page, with every series', () => {
        const bars = findChart().props('bars');

        expect(findChart().props('groupBy')).toEqual(['u1']);
        expect(bars.map((bar) => valuesOf(bar))).toEqual([[2], [9], ['-'], ['-']]);
      });

      it('rounds only the segments that have a value', () => {
        const bars = findChart().props('bars');

        expect(bars.map((bar) => capsOf(bar))).toEqual([[0], [[8, 8, 0, 0]], [0], [0]]);
      });
    });

    describe('when the style is classic', () => {
      beforeEach(() => {
        createComponent({ data: PARTIAL_DATA }, withStyle(CHART_STYLE_CLASSIC));
      });

      it('passes the unstyled bars', () => {
        expect(findChart().props('bars')).toEqual([
          { name: 'ruby', data: [12, 6] },
          { name: 'python', data: [6, '-'] },
        ]);
      });

      it('passes no palette and the unstyled option', () => {
        expect(findChart().props('customPalette')).toBeNull();
        expect(findChart().props('option').xAxis.axisPointer).toBeUndefined();
      });
    });

    describe('when the style changes from classic to modern', () => {
      let drawnBefore;

      beforeEach(async () => {
        const style = ref(CHART_STYLE_CLASSIC);
        createComponent(
          { data: PARTIAL_DATA },
          { [CHART_STYLER_INJECTION_KEY]: computed(() => createStyler(style.value)) },
        );
        drawnBefore = findChart().element;

        style.value = CHART_STYLE_MODERN;
        await nextTick();
      });

      it('passes the modern palette', () => {
        expect(findChart().props('customPalette')).toEqual([
          'light-dark(#1f73ca, #3f8edd)',
          'light-dark(#c74816, #e95f21)',
        ]);
      });

      it('draws a new chart, as GlChart would merge into the old options', () => {
        expect(findChart().element).not.toBe(drawnBefore);
      });
    });

    describe('when the style changes from modern to classic', () => {
      let drawnBefore;

      beforeEach(async () => {
        const style = ref(CHART_STYLE_MODERN);
        createComponent(
          { data: PARTIAL_DATA },
          { [CHART_STYLER_INJECTION_KEY]: computed(() => createStyler(style.value)) },
        );
        drawnBefore = findChart().element;

        style.value = CHART_STYLE_CLASSIC;
        await nextTick();
      });

      it('passes the classic bars and no palette', () => {
        expect(findChart().props('bars')).toEqual([
          { name: 'ruby', data: [12, 6] },
          { name: 'python', data: [6, '-'] },
        ]);
        expect(findChart().props('customPalette')).toBeNull();
      });

      it('draws a new chart, as GlChart would merge into the old options', () => {
        expect(findChart().element).not.toBe(drawnBefore);
      });
    });

    describe('when the style is modern and a series drops out of the data', () => {
      let drawnBefore;

      beforeEach(async () => {
        createComponent({}, withStyle(CHART_STYLE_MODERN));
        drawnBefore = findChart().element;

        await wrapper.setProps({
          data: { nodes: DATA.nodes.filter(({ language }) => language === 'ruby') },
        });
      });

      it('draws a new chart, as GlChart would keep drawing the dropped series', () => {
        expect(findChart().element).not.toBe(drawnBefore);
      });
    });

    describe('when the style is modern and the page changes', () => {
      let drawnBefore;

      beforeEach(async () => {
        createComponent(
          { data: { nodes: PAGE_NODES }, pageSize: 1 },
          withStyle(CHART_STYLE_MODERN),
        );
        drawnBefore = findChart().element;

        await wrapper.setProps({ page: 1 });
      });

      it('keeps the chart and shows the new page, as every page has the same series', () => {
        expect(findChart().element).toBe(drawnBefore);
        expect(findChart().props('groupBy')).toEqual(['u1']);
      });
    });
  });
});
