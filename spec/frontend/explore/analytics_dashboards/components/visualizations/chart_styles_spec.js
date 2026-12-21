import { isPlainObject, pickBy, union } from 'lodash-es';
import { markRaw, nextTick } from 'vue';
import * as echarts from 'echarts';
import { GlPopover } from '@gitlab/ui';
import { GlChart, GlLineChart, GlStackedColumnChart } from '@gitlab/ui/src/charts';
import {
  GL_COLOR_BLUE_400,
  GL_COLOR_BLUE_500,
  GL_COLOR_GREEN_400,
  GL_COLOR_GREEN_500,
  GL_COLOR_ORANGE_400,
  GL_COLOR_ORANGE_500,
} from '@gitlab/ui/src/tokens/build/js/tokens';
import { mount } from '@vue/test-utils';
import { stubComponent } from 'helpers/stub_component';
import FormattedTooltipContent from '~/glql/components/presenters/chart/formatted_tooltip_content.vue';
import {
  CHART_STYLE_PRESETS,
  CHART_STYLES,
  createStyler,
  isChartStyle,
  translucent,
} from '~/explore/analytics_dashboards/components/visualizations/chart_styles';
import {
  formatTooltipValue,
  tooltipRows,
} from '~/explore/analytics_dashboards/components/visualizations/styled_chart_tooltip';

const mockReducedMotion = (matches) => {
  jest.spyOn(window, 'matchMedia').mockReturnValue({ matches });
};

const modernMotion = {
  animationDuration: 700,
  animationEasing: 'cubicOut',
  animationDurationUpdate: 200,
  animationEasingUpdate: 'cubicOut',
};
const classicMotion = {
  animationDuration: 1000,
  animationEasing: 'cubicInOut',
  animationDurationUpdate: 500,
  animationEasingUpdate: 'cubicInOut',
};
const motionOf = (option) => pickBy(option, (_, key) => key.startsWith('animation'));

describe('isChartStyle', () => {
  it.each(['classic', 'modern', 'patterned'])('accepts %s', (name) => {
    expect(isChartStyle(name)).toBe(true);
  });

  it.each(['neon', '', undefined])('rejects %s', (name) => {
    expect(isChartStyle(name)).toBe(false);
  });
});

describe('translucent', () => {
  it('mixes the color with transparency at the given strength', () => {
    expect(translucent('#ff0000', 40)).toBe('color-mix(in srgb, #ff0000 40%, transparent)');
  });
});

describe('createStyler', () => {
  beforeEach(() => mockReducedMotion(false));

  it.each(['neon', undefined])('falls back to the classic style for %s', (name) => {
    expect(createStyler(name).name).toBe('classic');
  });

  it('starts the modern palette with the Pajamas blue for each color mode', () => {
    expect(createStyler('modern').color(0)).toBe(
      `light-dark(${GL_COLOR_BLUE_500}, ${GL_COLOR_BLUE_400})`,
    );
  });

  it('gives seven modern series their own color before repeating', () => {
    const { color } = createStyler('modern');
    const colors = Array.from({ length: 8 }, (_, index) => color(index));

    expect(new Set(colors.slice(0, 7)).size).toBe(7);
    expect(colors[7]).toBe(colors[0]);
  });

  it('leaves animation on with the ECharts timing by default', () => {
    expect(createStyler('classic').animation()).toEqual(classicMotion);
  });

  it('uses the modern motion in the modern style', () => {
    expect(createStyler('modern').animation()).toEqual(modernMotion);
  });

  // GlChart merges options, so a key one style leaves out keeps the other style's value.
  it('sets the same motion keys in every style', () => {
    const [first, ...rest] = CHART_STYLES.map((name) =>
      Object.keys(createStyler(name).animation()),
    );

    rest.forEach((keys) => expect(keys).toEqual(first));
  });

  it('draws marks together in the classic style', () => {
    expect(createStyler('classic').stagger()).toBe(0);
  });

  it('reverses the heat map ramp in dark mode', () => {
    const { ramp } = createStyler('classic').heatMap;

    expect(ramp(true).values).toEqual([...ramp(false).values].reverse());
  });

  describe.each(CHART_STYLES)('%s', (name) => {
    it('turns animation off for people who ask for reduced motion', () => {
      mockReducedMotion(true);
      const styler = createStyler(name);

      expect(styler.animation()).toEqual({ animation: false });
      expect(styler.stagger()).toBe(0);
    });

    it('gives neighbouring series different colors', () => {
      const styler = createStyler(name);

      expect(styler.color(0)).not.toBe(styler.color(1));
    });

    it('adds patterns to series only in a textured style', () => {
      expect(Boolean(createStyler(name).decal(0))).toBe(CHART_STYLE_PRESETS[name].texture);
    });
  });
});

describe('dashboard chrome', () => {
  it.each`
    name         | softChrome | countUp  | fadeIn
    ${'classic'} | ${false}   | ${false} | ${false}
    ${'modern'}  | ${true}    | ${true}  | ${true}
  `(
    '$name: soft chrome $softChrome, count-up $countUp, heat map fade $fadeIn',
    ({ name, softChrome, countUp, fadeIn }) => {
      mockReducedMotion(false);

      const styler = createStyler(name);

      expect(styler.softChrome).toBe(softChrome);
      expect(styler.singleStat.countUp).toBe(countUp);
      expect(styler.heatMap.fadeIn).toBe(fadeIn);
    },
  );

  it('turns the count-up and heat map fade off for people who ask for reduced motion', () => {
    mockReducedMotion(true);

    const styler = createStyler('modern');

    expect(styler.singleStat.countUp).toBe(false);
    expect(styler.heatMap.fadeIn).toBe(false);
  });
});

describe('styler chart functions', () => {
  // `Other` is 0 on Tue, so the cap passes down to `Review`. `Chat` has a gap on Wed.
  const threeBars = [
    { name: 'Chat', data: [3, 4, null] },
    { name: 'Review', data: [2, 5, 1] },
    { name: 'Other', data: [1, 0, 2] },
  ];
  const radiiAt = (bars, row) => bars.map(({ data }) => data[row].itemStyle.borderRadius);
  const rounded = [8, 8, 0, 0];

  beforeEach(() => mockReducedMotion(false));

  describe('columnBars', () => {
    let modern;

    beforeEach(() => {
      modern = createStyler('modern');
    });

    it('rounds only the top segment with a value in each stacked column', () => {
      const bars = modern.columnBars(threeBars, { stacked: true });

      expect(radiiAt(bars, 0)).toEqual([0, 0, rounded]);
      expect(radiiAt(bars, 1)).toEqual([0, rounded, 0]);
    });

    describe('when not stacked', () => {
      let bars;

      beforeEach(() => {
        bars = modern.columnBars(threeBars);
      });

      it('rounds every column', () => {
        expect(radiiAt(bars, 1)).toEqual([rounded, rounded, rounded]);
      });

      it('puts no bar in a stack', () => {
        expect(bars.map(({ stack }) => stack)).toEqual([undefined, undefined, undefined]);
      });
    });

    it('draws anything but a number as a gap', () => {
      const bars = modern.columnBars([{ name: 'Chat', data: [3, null, undefined, 'x'] }]);

      expect(bars[0].data.map(({ value }) => value)).toEqual([3, '-', '-', '-']);
    });

    it('separates stacked segments, and only stacked ones, with a gap', () => {
      const borderAt = (bars) => bars[0].data[0].itemStyle.borderWidth;

      expect(borderAt(modern.columnBars(threeBars, { stacked: true }))).toBe(1.5);
      expect(borderAt(modern.columnBars(threeBars))).toBe(0);
    });

    it('keeps the bar keys it does not style', () => {
      const [bar] = modern.columnBars([{ name: 'Chat', data: [3], yAxisIndex: 1 }]);

      expect(bar).toMatchObject({ name: 'Chat', yAxisIndex: 1 });
    });

    it('stacks, narrows and staggers the bars, with hover highlight off', () => {
      const bars = modern.columnBars(threeBars, { stacked: true });

      expect(bars[0]).toMatchObject({
        stack: 'total',
        barMaxWidth: 32,
        emphasis: { disabled: true },
      });
      expect([0, 1, 2].map((column) => bars[0].animationDelay(column))).toEqual([0, 40, 80]);
    });

    it('starts every segment of a column together', () => {
      const bars = modern.columnBars(threeBars, { stacked: true });

      expect(bars.map(({ animationDelay }) => animationDelay(2))).toEqual([80, 80, 80]);
    });

    it("keeps the chart's hover highlight and clears the stagger in the classic style", () => {
      const [bar] = createStyler('classic').columnBars(threeBars);

      expect(bar).toMatchObject({ emphasis: { disabled: false } });
      expect(bar).toHaveProperty('animationDelay', 0);
    });

    it('fills patterned columns with the series color, under the pattern', () => {
      const patterned = createStyler('patterned');
      const bars = patterned.columnBars(threeBars);

      expect(bars.map(({ data }) => data[0].itemStyle.color)).toEqual(
        [0, 1, 2].map((index) => patterned.color(index)),
      );
      expect(bars.map(({ data }) => data[0].itemStyle.decal)).toEqual(
        [0, 1, 2].map((index) => patterned.decal(index)),
      );
    });

    it('keeps every column square in the classic style', () => {
      const bars = createStyler('classic').columnBars(threeBars, { stacked: true });

      expect(radiiAt(bars, 1)).toEqual([0, 0, 0]);
    });
  });

  describe('lineSeries', () => {
    const lines = (count, name = 'modern') =>
      createStyler(name).lineSeries(
        threeBars.slice(0, count).map(({ name: seriesName, data }) => ({
          name: seriesName,
          data: data.map((value, row) => [row, value]),
        })),
      );

    it('draws anything but a number as a gap, and keeps the x values', () => {
      expect(lines(1)[0].data).toEqual([
        [0, 3],
        [1, 4],
        [2, '-'],
      ]);
    });

    it.each`
      count | name         | washed
      ${1}  | ${'modern'}  | ${true}
      ${2}  | ${'modern'}  | ${true}
      ${3}  | ${'modern'}  | ${false}
      ${1}  | ${'classic'} | ${false}
    `('$name with $count series: wash $washed', ({ count, name, washed }) => {
      expect(Boolean(lines(count, name)[0].areaStyle)).toBe(washed);
    });

    it('keeps the markers in the classic style, without the hover ring', () => {
      expect(lines(1, 'classic')[0]).toMatchObject({
        showSymbol: true,
        itemStyle: { borderWidth: 0 },
      });
    });

    it('turns hover highlight off in the modern style only', () => {
      expect(lines(1)[0].emphasis).toEqual({ disabled: true });
      expect(lines(1, 'classic')[0].emphasis).toEqual({ disabled: false });
    });

    describe('marker shapes and dashes', () => {
      const linesOf = (count, name) =>
        createStyler(name).lineSeries(
          Array.from({ length: count }, (_, index) => ({
            name: `Series ${index}`,
            data: [[0, index + 1]],
          })),
        );
      const shapesOf = (series) =>
        series.map(({ symbol, lineStyle }) => [symbol, JSON.stringify(lineStyle.type)]);
      // The dash as drawn. zrender scales the named dashes by the line width (`normalizeLineDash`),
      // and canvas and SVG repeat an odd-length list, so `'dotted'` at width 2 draws as `[2, 2]`.
      const drawnDash = ({ type, width }) => {
        const named = { solid: [], dashed: [4 * width, 2 * width], dotted: [width] };
        const dash = named[type] ?? type;
        return JSON.stringify(dash.length % 2 ? [...dash, ...dash] : dash);
      };

      it('gives each of six patterned series its own marker shape and drawn dash', () => {
        const series = linesOf(6, 'patterned');

        expect(new Set(series.map(({ symbol }) => symbol)).size).toBe(6);
        expect(new Set(series.map(({ lineStyle }) => drawnDash(lineStyle))).size).toBe(6);
      });

      it('starts the shapes and dashes over from the seventh patterned series', () => {
        const shapes = shapesOf(linesOf(7, 'patterned'));

        expect(shapes[6]).toEqual(shapes[0]);
      });

      it('shows the patterned markers', () => {
        expect(linesOf(1, 'patterned')[0].showSymbol).toBe(true);
      });

      it('draws classic lines solid, with circle markers', () => {
        expect(shapesOf(linesOf(3, 'classic'))).toEqual(
          Array(3).fill(['circle', JSON.stringify('solid')]),
        );
      });

      it('dashes only the second modern line, with circle markers', () => {
        expect(shapesOf(linesOf(3, 'modern'))).toEqual([
          ['circle', JSON.stringify('solid')],
          ['circle', JSON.stringify('dashed')],
          ['circle', JSON.stringify('solid')],
        ]);
      });
    });

    describe('values with a gap on both sides', () => {
      const markPointOf = (values, name = 'modern') =>
        createStyler(name).lineSeries([
          { name: 'Chat', data: values.map((value, row) => [row, value]) },
        ])[0].markPoint;

      it.each`
        description                                    | values                   | coords
        ${'marks values between gaps and at the ends'} | ${[1, null, 2, null, 3]} | ${[[0, 1], [2, 2], [4, 3]]}
        ${'marks a lone value'}                        | ${[5]}                   | ${[[0, 5]]}
        ${'marks no value in a run'}                   | ${[1, 2, null, 3, 4]}    | ${[]}
        ${'marks nothing when every value is a gap'}   | ${[null, null]}          | ${[]}
      `('$description', ({ values, coords }) => {
        expect(markPointOf(values).data).toEqual(coords.map((coord) => ({ coord })));
      });

      it('marks them with a dot like the hover marker, which takes no hover', () => {
        expect(markPointOf([1])).toMatchObject({
          silent: true,
          symbol: 'circle',
          symbolSize: 10,
          itemStyle: { color: createStyler('modern').color(0), borderWidth: 1 },
          label: { show: false },
        });
      });

      it('marks none in the classic style, which draws every marker', () => {
        expect(markPointOf([1, null, 2], 'classic').data).toEqual([]);
      });
    });
  });

  describe('chartOption', () => {
    let modern;

    beforeEach(() => {
      modern = createStyler('modern');
    });

    it('shades the hovered column and restores the axis label layout', () => {
      const { xAxis } = modern.chartOption('column');

      expect(xAxis.axisPointer).toMatchObject({ type: 'shadow', z: 1 });
      expect(xAxis.axisLabel).toEqual({ margin: 8, verticalAlign: 'top' });
    });

    it("passes the column chart's y-axis as an array, with ticks", () => {
      const { yAxis } = modern.chartOption('column');

      expect(yAxis).toEqual([expect.objectContaining({ axisTick: { show: true } })]);
    });

    it('draws a dashed pointer on a line chart', () => {
      const { xAxis, yAxis } = modern.chartOption('line');

      expect(xAxis.axisPointer).toEqual({ type: 'line', lineStyle: { type: 'dashed' } });
      expect(Array.isArray(yAxis)).toBe(false);
    });

    it.each(['column', 'line'])(
      'hides the axis ticks but keeps the baseline on a %s chart',
      (type) => {
        const { xAxis } = modern.chartOption(type);

        expect(xAxis.axisTick).toEqual({ show: false });
        expect(xAxis.axisLine).toEqual({ show: true });
      },
    );

    it.each`
      name           | lineStyle
      ${'modern'}    | ${{ type: 'solid', opacity: 0.5 }}
      ${'classic'}   | ${{ type: 'solid', opacity: 1 }}
      ${'patterned'} | ${{ type: [2, 6], opacity: 0.7 }}
    `('draws $name gridlines as $lineStyle', ({ name, lineStyle }) => {
      expect(createStyler(name).chartOption('line').yAxis.splitLine).toEqual({ lineStyle });
    });

    it('hides the patterned baseline', () => {
      expect(createStyler('patterned').chartOption('line').xAxis.axisLine).toEqual({
        show: false,
      });
    });

    describe.each(['column', 'line'])('motion on a %s chart', (type) => {
      it('uses the modern motion in the modern style', () => {
        expect(motionOf(modern.chartOption(type))).toEqual(modernMotion);
      });

      it.each(['classic', 'patterned'])('uses the ECharts timing in the %s style', (name) => {
        expect(motionOf(createStyler(name).chartOption(type))).toEqual(classicMotion);
      });

      it('turns animation off for people who ask for reduced motion', () => {
        mockReducedMotion(true);

        expect(motionOf(createStyler('modern').chartOption(type))).toEqual({ animation: false });
      });
    });
  });

  // GlChart merges options, so a key one style leaves out keeps the other style's value.
  describe('keys set in every style', () => {
    // Keys only one of the options sets. Inside a series or axis, ECharts merges plain objects key
    // by key and replaces anything else, arrays included, so the paths stop there.
    const unmatchedKeys = (a, b, path = '') =>
      union(Object.keys(a), Object.keys(b)).flatMap((key) => {
        if (!(key in a) || !(key in b)) return [`${path}${key}`];
        return isPlainObject(a[key]) && isPlainObject(b[key])
          ? unmatchedKeys(a[key], b[key], `${path}${key}.`)
          : [];
      });
    const lines = (count) =>
      threeBars.slice(0, count).map(({ name, data }) => ({
        name,
        data: data.map((value, row) => [row, value]),
      }));
    // ECharts merges each `yAxis` entry into the old one at its index, so each is compared alone.
    const columnOption = (styler) => {
      const option = styler.chartOption('column');
      return [option, ...option.yAxis];
    };

    it.each`
      description                  | build
      ${'stacked columnBars'}      | ${(styler) => styler.columnBars(threeBars, { stacked: true })}
      ${'tiled columnBars'}        | ${(styler) => styler.columnBars(threeBars)}
      ${'washed lineSeries'}       | ${(styler) => styler.lineSeries(lines(1))}
      ${'lineSeries without wash'} | ${(styler) => styler.lineSeries(lines(3))}
      ${'column chartOption'}      | ${columnOption}
      ${'line chartOption'}        | ${(styler) => [styler.chartOption('line')]}
    `('$description', ({ build }) => {
      const [first, ...rest] = CHART_STYLES.map((name) => build(createStyler(name)));

      rest.forEach((options) => {
        expect(first.flatMap((option, i) => unmatchedKeys(option, options[i]))).toEqual([]);
      });
    });
  });

  describe('columnChartProps', () => {
    let modern;

    beforeEach(() => {
      modern = createStyler('modern');
    });

    describe.each`
      stacked  | presentation | radiiOnTue
      ${true}  | ${'stacked'} | ${[0, rounded, 0]}
      ${false} | ${'tiled'}   | ${[rounded, rounded, rounded]}
    `('with stacked set to $stacked', ({ stacked, presentation, radiiOnTue }) => {
      let props;

      beforeEach(() => {
        props = modern.columnChartProps(threeBars, { stacked });
      });

      it('styles the bars for that presentation', () => {
        expect(props.presentation).toBe(presentation);
        expect(radiiAt(props.bars, 1)).toEqual(radiiOnTue);
      });
    });

    describe('with the default options', () => {
      let props;

      beforeEach(() => {
        props = modern.columnChartProps(threeBars);
      });

      it('colors each series from the styler palette', () => {
        expect(props.customPalette).toEqual([
          `light-dark(${GL_COLOR_BLUE_500}, ${GL_COLOR_BLUE_400})`,
          `light-dark(${GL_COLOR_ORANGE_500}, ${GL_COLOR_ORANGE_400})`,
          `light-dark(${GL_COLOR_GREEN_500}, ${GL_COLOR_GREEN_400})`,
        ]);
      });

      it('leaves the average and max out of the legend', () => {
        expect(props.includeLegendAvgMax).toBe(false);
      });
    });

    it('merges the chart option over the base column option', () => {
      const { option } = modern.columnChartProps(threeBars, {
        option: { xAxis: { name: 'Day', axisLabel: { margin: 20 } }, yAxis: [{ name: 'Count' }] },
      });

      expect(option.xAxis).toMatchObject({
        name: 'Day',
        axisLabel: { margin: 20, verticalAlign: 'top' },
        axisPointer: { type: 'shadow' },
      });
      expect(option.yAxis).toEqual([
        expect.objectContaining({ name: 'Count', axisTick: { show: true } }),
      ]);
    });
  });

  describe('chartKey', () => {
    it('depends only on the series names', () => {
      expect(createStyler('classic').chartKey(['Chat', 'Review'])).toBe(
        createStyler('modern').chartKey(['Chat', 'Review']),
      );
    });

    describe.each`
      description              | seriesNames
      ${'a series is dropped'} | ${['Chat']}
      ${'a name has a comma'}  | ${['Chat,Review']}
      ${'the order changes'}   | ${['Review', 'Chat']}
    `('when $description', ({ seriesNames }) => {
      it('changes', () => {
        expect(createStyler('modern').chartKey(seriesNames)).not.toBe(
          createStyler('modern').chartKey(['Chat', 'Review']),
        );
      });
    });
  });

  describe('with the real @gitlab/ui charts', () => {
    let wrapper;
    let modern;

    beforeEach(() => {
      modern = createStyler('modern');
    });

    const mountChart = (component, chartProps) => {
      const Host = {
        components: { Chart: component, FormattedTooltipContent },
        methods: {
          rows: (params) => tooltipRows(params, modern),
          formatValue: (_seriesName, value) => formatTooltipValue(value),
        },
        template: `
          <chart v-bind="$options.chartProps">
            <template #tooltip-title="{ params }">{{ params && params.value }}</template>
            <template #tooltip-content="{ params }">
              <formatted-tooltip-content :content="rows(params)" :format-value="formatValue" />
            </template>
          </chart>`,
        chartProps,
      };
      wrapper = mount(Host, {
        stubs: {
          GlChart: stubComponent(GlChart),
          GlPopover: stubComponent(GlPopover, {
            template: '<div><slot name="title" /><slot /></div>',
          }),
        },
      });
    };
    const findGlChart = () => wrapper.findComponent(GlChart);
    const drawnSeries = () => findGlChart().props('options').series;

    // GlChart emits its instance marked raw, so Vue 3 does not proxy it.
    const createChart = async () => {
      const dom = document.createElement('div');
      const chart = markRaw({
        getDom: () => dom,
        on: jest.fn(),
        off: jest.fn(),
        getZr: () => ({ on: jest.fn(), off: jest.fn() }),
        getOption: () => ({ series: drawnSeries() }),
        setOption: jest.fn(),
      });
      jest.spyOn(echarts, 'getInstanceByDom').mockReturnValue(chart);
      findGlChart().vm.$emit('created', chart);
      await nextTick();
      return chart;
    };

    // Relies on GlChartTooltip setting its axis pointer formatter in the first `setOption` call.
    const hoverRow = async (row, valueAt) => {
      const chart = await createChart();
      const { formatter } = chart.setOption.mock.calls[0][0].xAxis.axisPointer.label;
      formatter({
        value: row,
        seriesData: drawnSeries().map(({ name, stack, data }, seriesIndex) => ({
          seriesName: name,
          seriesIndex,
          stack,
          value: valueAt(data[row]),
        })),
      });
      await nextTick();
    };

    describe('GlStackedColumnChart', () => {
      beforeEach(() => {
        mountChart(GlStackedColumnChart, {
          ...modern.columnChartProps(threeBars, { stacked: true }),
          groupBy: ['Mon', 'Tue', 'Wed'],
          xAxisType: 'category',
          xAxisTitle: '',
          yAxisTitle: '',
        });
      });

      it('hands ECharts the options set on each bar', () => {
        expect(drawnSeries()[2]).toMatchObject({
          type: 'bar',
          stack: 'total',
          barMaxWidth: 32,
          emphasis: { disabled: true },
        });
        expect(drawnSeries()[2].data[0].itemStyle.borderRadius).toEqual(rounded);
      });

      it("hands ECharts the motion and each bar's stagger", () => {
        expect(motionOf(findGlChart().props('options'))).toEqual(modernMotion);
        expect(drawnSeries().map(({ animationDelay }) => animationDelay(2))).toEqual([80, 80, 80]);
      });

      it('lists a stack largest first, and a gap last, as no data', async () => {
        await hoverRow(2, ({ value }) => value);

        expect(wrapper.text()).toMatch(/Other 2 Review 1 Chat No data$/);
      });

      it('leaves the average and max out of the legend', async () => {
        await createChart();
        // GlStackedColumnChart draws its legend from the options GlChart reports as drawn.
        findGlChart().vm.$emit('updated');
        await nextTick();

        expect(wrapper.text()).toContain('Chat');
        expect(wrapper.text()).not.toContain('NaN');
      });
    });

    describe('GlLineChart', () => {
      beforeEach(() => {
        mountChart(GlLineChart, {
          data: modern.lineSeries(
            threeBars.map(({ name, data }) => ({
              name,
              data: data.map((value, row) => [row, value]),
            })),
          ),
          option: modern.chartOption('line'),
        });
      });

      it("hands ECharts the style's line over the chart's defaults", () => {
        expect(drawnSeries()[0]).toMatchObject({
          type: 'line',
          showSymbol: false,
          lineStyle: { color: modern.color(0), width: 2 },
          itemStyle: { color: modern.color(0), borderWidth: 1 },
        });
      });

      it('hands ECharts the motion', () => {
        expect(motionOf(findGlChart().props('options'))).toEqual(modernMotion);
      });

      it('lists a gap last, as no data', async () => {
        await hoverRow(2, (value) => value);

        expect(wrapper.text()).toMatch(/Review 1 Other 2 Chat No data$/);
      });

      it('hands ECharts the dots for values with a gap on both sides', () => {
        mountChart(GlLineChart, {
          data: modern.lineSeries([
            {
              name: 'Chat',
              data: [
                [0, 3],
                [1, null],
                [2, 6],
              ],
            },
          ]),
          option: modern.chartOption('line'),
        });

        expect(drawnSeries()[0].markPoint.data).toEqual([{ coord: [0, 3] }, { coord: [2, 6] }]);
      });
    });
  });
});
