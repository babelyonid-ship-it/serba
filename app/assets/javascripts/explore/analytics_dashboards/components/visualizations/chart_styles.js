/* eslint-disable @gitlab/require-i18n-strings -- CSS values and ECharts option strings, not copy */
import { colorFromDefaultPalette } from '@gitlab/ui/src/utils/charts/theme';
import {
  GL_COLOR_BLUE_400,
  GL_COLOR_BLUE_500,
  GL_COLOR_DATA_AQUA_400,
  GL_COLOR_DATA_AQUA_500,
  GL_COLOR_DATA_BLUE_50,
  GL_COLOR_DATA_BLUE_100,
  GL_COLOR_DATA_BLUE_200,
  GL_COLOR_DATA_BLUE_400,
  GL_COLOR_DATA_BLUE_600,
  GL_COLOR_DATA_BLUE_800,
  GL_COLOR_DATA_MAGENTA_400,
  GL_COLOR_DATA_MAGENTA_500,
  GL_COLOR_GREEN_400,
  GL_COLOR_GREEN_500,
  GL_COLOR_NEUTRAL_0,
  GL_COLOR_NEUTRAL_50,
  GL_COLOR_NEUTRAL_800,
  GL_COLOR_NEUTRAL_950,
  GL_COLOR_ORANGE_400,
  GL_COLOR_ORANGE_500,
  GL_COLOR_PURPLE_400,
  GL_COLOR_PURPLE_500,
  GL_COLOR_RED_400,
  GL_COLOR_RED_500,
} from '@gitlab/ui/src/tokens/build/js/tokens';
import { stackedPresentationOptions } from '@gitlab/ui/src/utils/constants';
import { merge } from 'lodash-es';
import {
  BAR_COLOR_BLUE,
  BAR_COLOR_GRAY,
  BAR_COLOR_ORANGE,
  BAR_COLOR_TOKENS,
} from './bar_list_chart_options';

// ECharts' SVG renderer writes color strings into the SVG as-is, so `light-dark()` follows
// the color mode with no redraw. Canvas cannot resolve them; these styles assume SVG.

export const CHART_STYLE_CLASSIC = 'classic';
export const CHART_STYLE_MODERN = 'modern';
export const CHART_STYLE_PATTERNED = 'patterned';
export const CHART_STYLES = [CHART_STYLE_CLASSIC, CHART_STYLE_MODERN, CHART_STYLE_PATTERNED];

export const CHART_STYLER_INJECTION_KEY = 'chartStyler';

const SURFACE = 'var(--gl-background-color-default)';
const TRACK = 'var(--gl-background-color-subtle)';
const TEXT = 'var(--gl-text-color-default)';

const pair = (light, dark) => `light-dark(${light}, ${dark})`;

/** `color` at `percent` opacity. */
export const translucent = (color, percent) =>
  `color-mix(in srgb, ${color} ${percent}%, transparent)`;

// ECharts draws `'-'` as a gap. A `null` value would throw in GlChartTooltip's default title,
// which reads `value[0]`.
export const EMPTY_VALUE = '-';

export const numberOrNull = (value) => (Number.isFinite(value) ? value : null);

const STACK_ID = 'total';
const COLUMN_MAX_WIDTH = 32;
const HOVER_BAND_COLOR = translucent('var(--gl-chart-axis-pointer-color)', 10);
const X_AXIS_NAME_GAP = 32;
// A wash under more lines than this muddies the chart.
const MAX_WASHED_SERIES = 2;

const tint = (color, percent) => `color-mix(in srgb, ${color} ${percent}%, ${SURFACE})`;

const isGap = (point) => !point || point[1] === EMPTY_VALUE;

// With the markers hidden, a value with a gap on both sides has no segment and no marker, so it
// gets a dot. Set in every style, as `GlChart` merges options and would keep stale dots.
const isolatedPointMarkers = (data, { showSymbol, symbol, symbolSize, itemStyle }) => ({
  silent: true,
  symbol,
  symbolSize,
  itemStyle,
  label: { show: false },
  data: showSymbol
    ? []
    : data
        .filter((point, i) => !isGap(point) && isGap(data[i - 1]) && isGap(data[i + 1]))
        .map((coord) => ({ coord })),
});

const linearGradient = (from, to, { horizontal = false } = {}) => ({
  type: 'linear',
  x: 0,
  y: 0,
  x2: horizontal ? 1 : 0,
  y2: horizontal ? 0 : 1,
  colorStops: [
    { offset: 0, color: from },
    { offset: 1, color: to },
  ],
});

// The Pajamas charts builder's order: step 500 in light mode and 400 in dark gives every color
// the same contrast on its surface. Aqua and magenta come from the data palette, which has the
// only other hues, so seven series stay distinct. Interim until the data viz palette settles:
// https://gitlab.com/gitlab-org/gitlab-services/design.gitlab.com/-/work_items/3791
const TOKEN_PALETTE = [
  pair(GL_COLOR_BLUE_500, GL_COLOR_BLUE_400),
  pair(GL_COLOR_ORANGE_500, GL_COLOR_ORANGE_400),
  pair(GL_COLOR_GREEN_500, GL_COLOR_GREEN_400),
  pair(GL_COLOR_PURPLE_500, GL_COLOR_PURPLE_400),
  pair(GL_COLOR_RED_500, GL_COLOR_RED_400),
  pair(GL_COLOR_DATA_AQUA_500, GL_COLOR_DATA_AQUA_400),
  pair(GL_COLOR_DATA_MAGENTA_500, GL_COLOR_DATA_MAGENTA_400),
];

// The heat map's blue ramp, lightest first. Dark mode reverses it and darkens the empty
// cell, as the contribution calendar does, so a busier cell is the more prominent one.
const BLUE_RAMP = [
  GL_COLOR_DATA_BLUE_50,
  GL_COLOR_DATA_BLUE_100,
  GL_COLOR_DATA_BLUE_200,
  GL_COLOR_DATA_BLUE_400,
  GL_COLOR_DATA_BLUE_600,
  GL_COLOR_DATA_BLUE_800,
];
const BLUE_RAMPS = {
  light: { empty: GL_COLOR_NEUTRAL_50, gap: GL_COLOR_NEUTRAL_0, values: BLUE_RAMP },
  dark: {
    empty: GL_COLOR_NEUTRAL_800,
    gap: GL_COLOR_NEUTRAL_950,
    values: [...BLUE_RAMP].reverse(),
  },
};
// Every step clears 4.5:1 with neutral-950 text in light mode and white text in dark mode. The
// first palette color fails above about 82%.
const TINT_STRENGTHS = [15, 28, 41, 54, 67, 80];
const TINT_LABEL = pair(GL_COLOR_NEUTRAL_950, GL_COLOR_NEUTRAL_0);
const BAR_START_STRENGTH = 60;

// Dither-like fills, one per series, so series stay apart without color.
const DECALS = [
  { symbol: 'rect', dashArrayX: [1, 0], dashArrayY: [2, 4], rotation: Math.PI / 4 },
  { symbol: 'circle', symbolSize: 0.7, dashArrayX: [[4, 4]], dashArrayY: [4, 0] },
  { symbol: 'rect', dashArrayX: [1, 0], dashArrayY: [2, 4], rotation: -Math.PI / 4 },
  { symbol: 'rect', dashArrayX: [[2, 2]], dashArrayY: [2, 2] },
  { symbol: 'rect', dashArrayX: [1, 0], dashArrayY: [1, 5], rotation: 0 },
  { symbol: 'triangle', symbolSize: 0.8, dashArrayX: [[5, 5]], dashArrayY: [5, 0] },
];
const DECAL_INK = 'rgba(255, 255, 255, 0.55)';
const LINE_DASHES = ['solid', 'dashed', 'dotted', [8, 3, 2, 3], [12, 4], [8, 3, 2, 3, 2, 3]];
const LINE_SYMBOLS = ['circle', 'rect', 'triangle', 'diamond', 'roundRect', 'pin'];

/**
 * The styles, as data. Each key answers one question about the look, so a new style is a new
 * object and a design change is one value. `classic` is the look the charts have today.
 */
export const CHART_STYLE_PRESETS = {
  [CHART_STYLE_CLASSIC]: {
    palette: 'default',
    barList: { height: 7, radius: 0, fill: 'flat' },
    diverging: { height: 7, radius: 0, fill: 'flat' },
    heatMap: { ramp: 'blue', gaps: 'gridlines', gap: 2, radius: 0 },
    column: { fill: 'outline', radius: 0, stackGap: 0 },
    line: { width: 2, smooth: false, markers: 'always', area: 'flat', dashSecond: false },
    axes: { ticks: true, baseline: true, gridline: 'solid', titleWeight: 'bold' },
    motion: 'default',
    hoverHighlight: true,
    chrome: 'plain',
    singleStat: { countUp: false },
    texture: false,
  },
  [CHART_STYLE_MODERN]: {
    palette: 'tokens',
    barList: { height: 16, radius: 8, fill: 'gradient' },
    diverging: { height: 16, radius: 8, fill: 'gradient' },
    heatMap: { ramp: 'tint', gaps: 'tiles', gap: 4, radius: 8 },
    column: { fill: 'gradient', radius: 8, stackGap: 1.5 },
    // Straight lines, so each bend marks a data point while the markers are hidden.
    line: { width: 2, smooth: false, markers: 'hover', area: 'wash', dashSecond: true },
    axes: { ticks: false, baseline: true, gridline: 'faint', titleWeight: 'normal' },
    motion: 'sweep',
    // ECharts lightens a mark on hover, and can't read the CSS color strings this style uses,
    // so hovered marks flicker or lose their fill.
    hoverHighlight: false,
    chrome: 'soft',
    singleStat: { countUp: true },
    texture: false,
  },
  [CHART_STYLE_PATTERNED]: {
    palette: 'default',
    barList: { height: 12, radius: 2, fill: 'flat' },
    diverging: { height: 12, radius: 2, fill: 'flat' },
    heatMap: { ramp: 'blue', gaps: 'tiles', gap: 4, radius: 4 },
    column: { fill: 'solid', radius: 2, stackGap: 1.5 },
    line: { width: 2, smooth: false, markers: 'shapes', area: 'flat', dashSecond: false },
    axes: { ticks: false, baseline: false, gridline: 'dotted', titleWeight: 'normal' },
    motion: 'default',
    hoverHighlight: true,
    chrome: 'plain',
    singleStat: { countUp: false },
    texture: true,
  },
};

// `default` and `sweep` set the same keys: `GlChart` merges options, so a key one leaves out
// would keep the other's value when a dashboard switches style. `default` is ECharts' own.
const MOTION = {
  default: {
    animationDuration: 1000,
    animationEasing: 'cubicInOut',
    animationDurationUpdate: 500,
    animationEasingUpdate: 'cubicInOut',
  },
  sweep: {
    animationDuration: 700,
    animationEasing: 'cubicOut',
    animationDurationUpdate: 200,
    animationEasingUpdate: 'cubicOut',
  },
  none: { animation: false },
};

const STAGGER_MS = 40;

// Each sets the same keys, so switching style replaces the previous gridline.
const GRIDLINES = {
  solid: { type: 'solid', opacity: 1 },
  faint: { type: 'solid', opacity: 0.5 },
  dotted: { type: [2, 6], opacity: 0.7 },
};

const prefersReducedMotion = () =>
  Boolean(window.matchMedia?.('(prefers-reduced-motion: reduce)').matches);

export const isChartStyle = (name) => CHART_STYLES.includes(name);

/**
 * Turns a style name into the pieces of ECharts options that carry the look.
 *
 * @param {string} name one of CHART_STYLES; anything else falls back to classic
 */
export const createStyler = (name) => {
  const styleName = isChartStyle(name) ? name : CHART_STYLE_CLASSIC;
  const preset = CHART_STYLE_PRESETS[styleName];
  const reducedMotion = prefersReducedMotion();

  const color = (index) =>
    preset.palette === 'tokens'
      ? TOKEN_PALETTE[index % TOKEN_PALETTE.length]
      : colorFromDefaultPalette(index);
  const decal = (index) =>
    preset.texture ? { ...DECALS[index % DECALS.length], color: DECAL_INK } : null;
  const axisName = { fontWeight: preset.axes.titleWeight };

  const styler = {
    name: styleName,

    /** Series color, which follows the series, not its position among the visible ones. */
    color,
    decal,

    /** A series' `emphasis`. Always set, as `GlChart` merges options and would keep a stale one. */
    emphasis: { disabled: !preset.hoverHighlight },

    /** Panels, section headers and tables take softer borders and a hover state. */
    softChrome: preset.chrome === 'soft',

    singleStat: {
      /** Whether a stat counts up to its value when it renders. */
      countUp: !reducedMotion && preset.singleStat.countUp,
    },

    /** Spread into the root options. */
    animation: () => (reducedMotion ? MOTION.none : MOTION[preset.motion]),

    /**
     * A series' `animationDelay`, for marks drawn in sequence. `0` when they draw together, as
     * `GlChart` merges options and would keep a stale delay.
     */
    stagger: () => (!reducedMotion && preset.motion === 'sweep' ? (i) => i * STAGGER_MS : 0),

    barList: {
      height: preset.barList.height,
      radius: preset.barList.radius,
      track: TRACK,
      /** The fill for a single-color bar list, by the bar color name it was configured with. */
      fillFor: (colorName) => {
        if (preset.barList.fill !== 'gradient') {
          return BAR_COLOR_TOKENS[colorName] ?? BAR_COLOR_TOKENS[BAR_COLOR_ORANGE];
        }
        // One hue per bar, pale at the start and full at the value, as in the design prototype.
        const hues = {
          [BAR_COLOR_BLUE]: color(0),
          [BAR_COLOR_ORANGE]: color(1),
          [BAR_COLOR_GRAY]: 'var(--gl-color-neutral-500)',
        };
        const hue = hues[colorName] ?? hues[BAR_COLOR_ORANGE];
        return linearGradient(tint(hue, BAR_START_STRENGTH), hue, { horizontal: true });
      },
      segment: (index) => ({ color: color(index), decal: decal(index) }),
    },

    diverging: {
      height: preset.diverging.height,
      radius: preset.diverging.radius,
      /** The fill for one half; `leftward` swaps the stops so the strong end is the data end. */
      fillFor: (index, { leftward = false } = {}) => {
        const base = color(index);
        if (preset.diverging.fill !== 'gradient') return base;
        const pale = tint(base, BAR_START_STRENGTH);
        const stops = leftward ? [base, pale] : [pale, base];
        return linearGradient(...stops, { horizontal: true });
      },
    },

    heatMap: {
      /** Cells sit on gridlines drawn in the gap color, or are tiles with surface gaps. */
      tiles: preset.heatMap.gaps === 'tiles',
      gap: preset.heatMap.gap,
      radius: preset.heatMap.radius,
      fadeIn: !reducedMotion && preset.motion === 'sweep',
      /**
       * The ramp for the current color mode. A ramp without `labels` leaves the
       * label color to a contrast check against each cell's hex color.
       */
      ramp: (dark) => {
        if (preset.heatMap.ramp === 'tint') {
          const values = TINT_STRENGTHS.map((strength) => tint(color(0), strength));
          const empty = pair('#f4f4f6', '#28272d');
          return {
            empty,
            gap: SURFACE,
            values,
            // Every color this ramp paints needs an entry: they are CSS strings, which the
            // contrast check behind `labelColorOn` cannot read.
            labels: new Map([[empty, TEXT], ...values.map((value) => [value, TINT_LABEL])]),
          };
        }
        return dark ? BLUE_RAMPS.dark : BLUE_RAMPS.light;
      },
    },
  };

  const column = (index, { stacked = false, cap = true } = {}) => {
    const base = color(index);
    const r = preset.column.radius;
    const fills = {
      outline: translucent(base, 20),
      gradient: linearGradient(base, translucent(base, 62)),
      solid: base,
    };
    return {
      color: fills[preset.column.fill],
      borderColor: preset.column.fill === 'outline' ? base : SURFACE,
      borderWidth: preset.column.fill === 'outline' ? 1 : (stacked && preset.column.stackGap) || 0,
      borderRadius: cap && r ? [r, r, 0, 0] : 0,
      decal: decal(index),
    };
  };

  // A dashed second series stays apart from the first without leaning on color alone.
  const lineType = (index) => (preset.line.dashSecond && index === 1 ? 'dashed' : 'solid');

  const line = (index, { area = false } = {}) => {
    const base = color(index);
    const shapes = preset.line.markers === 'shapes';
    const areaColor =
      preset.line.area === 'wash'
        ? linearGradient(translucent(base, 22), translucent(base, 0))
        : translucent(base, 20);
    return {
      smooth: preset.line.smooth,
      showSymbol: preset.line.markers !== 'hover' && !(area && preset.line.markers === 'always'),
      symbol: shapes ? LINE_SYMBOLS[index % LINE_SYMBOLS.length] : 'circle',
      symbolSize: preset.line.markers === 'hover' ? 10 : 6,
      lineStyle: {
        color: base,
        width: preset.line.width,
        type: shapes ? LINE_DASHES[index % LINE_DASHES.length] : lineType(index),
      },
      // A ring in the surface color lifts the hover marker off the line. Wider rings cut the
      // lines where points cluster.
      itemStyle: {
        color: base,
        borderColor: SURFACE,
        borderWidth: preset.line.markers === 'hover' ? 1 : 0,
      },
      areaStyle: area ? { color: areaColor } : undefined,
    };
  };

  const axes = {
    category: () => ({
      axisTick: { show: preset.axes.ticks },
      axisLine: { show: preset.axes.baseline },
      nameTextStyle: axisName,
    }),
    value: () => ({
      nameTextStyle: axisName,
      splitLine: {
        lineStyle: GRIDLINES[preset.axes.gridline],
      },
    }),
  };

  /**
   * Styles GlStackedColumnChart `bars`, where `data[i]` is the value at the i-th category.
   * `stacked` must match the chart's `presentation`, `'stacked'` or `'tiled'`.
   * Only the top segment above zero in a stacked column is rounded. Negative values are out of
   * scope: an unstacked one would be rounded at the zero line.
   */
  const columnBars = (bars, { stacked = false } = {}) => {
    const values = bars.map(({ data }) => data.map((value) => numberOrNull(value)));
    const rowCount = Math.max(0, ...values.map((data) => data.length));
    const capIndexByRow = Array.from({ length: rowCount }, (_, row) =>
      values.map((data) => data[row] > 0).lastIndexOf(true),
    );
    const stagger = styler.stagger();

    return bars.map((bar, index) => ({
      ...bar,
      stack: stacked ? STACK_ID : undefined,
      barMaxWidth: COLUMN_MAX_WIDTH,
      emphasis: styler.emphasis,
      animationDelay: stagger,
      // GlStackedColumnChart passes `customPalette` to `hexToRgba`, which misreads `light-dark()`.
      // Each value's `itemStyle` replaces the misread fill, but not the misread hover color.
      data: values[index].map((value, row) => ({
        value: value ?? EMPTY_VALUE,
        itemStyle: column(index, {
          stacked,
          cap: !stacked || capIndexByRow[row] === index,
        }),
      })),
    }));
  };

  /** Styles GlLineChart `data`, where each series' `data` holds `[x, y]` pairs. */
  const lineSeries = (series) => {
    // Only modern washes: classic would draw an area chart, without markers.
    const area = styleName === CHART_STYLE_MODERN && series.length <= MAX_WASHED_SERIES;

    return series.map((entry, index) => {
      const data = entry.data.map(([x, y]) => [x, numberOrNull(y) ?? EMPTY_VALUE]);
      const style = line(index, { area });
      return {
        ...entry,
        data,
        ...style,
        emphasis: styler.emphasis,
        markPoint: isolatedPointMarkers(data, style),
      };
    });
  };

  /** The base `option` for a `column` or `line` chart. Merge the chart's own options over it. */
  const chartOption = (type) => {
    const xAxis = { ...axes.category(), nameGap: X_AXIS_NAME_GAP };
    const yAxis = axes.value();

    if (type === 'column') {
      return {
        ...styler.animation(),
        xAxis: {
          ...xAxis,
          // GlStackedColumnChart sets a 20px label margin and bottom alignment. Restore the
          // theme's 8px margin and ECharts' default top alignment.
          axisLabel: { margin: 8, verticalAlign: 'top' },
          // ECharts draws the pointer at z 50, over the bars, which grays the hovered column.
          axisPointer: { type: 'shadow', shadowStyle: { color: HOVER_BAND_COLOR }, z: 1 },
        },
        // An array, so it merges into the chart's first y-axis. That axis hides the ticks the
        // theme shows.
        yAxis: [{ ...yAxis, axisTick: { show: true } }],
      };
    }

    return {
      ...styler.animation(),
      xAxis: { ...xAxis, axisPointer: { type: 'line', lineStyle: { type: 'dashed' } } },
      yAxis,
    };
  };

  /**
   * GlStackedColumnChart props: the `columnBars`, the props that must match them, and the chart's
   * own `option` merged over the base column option.
   */
  const columnChartProps = (bars, { stacked = false, option = {} } = {}) => {
    const styledBars = columnBars(bars, { stacked });

    return {
      bars: styledBars,
      presentation: stackedPresentationOptions[stacked ? 'stacked' : 'tiled'],
      customPalette: styledBars.map((_, index) => styler.color(index)),
      // The legend would average the `{ value, itemStyle }` objects, which gives NaN.
      includeLegendAvgMax: false,
      option: merge({}, chartOption('column'), option),
    };
  };

  /**
   * A `:key` for the chart. `GlChart` merges new options into the old ones, so without a remount
   * a dropped series stays drawn. A style change needs none: every style sets the same keys.
   */
  const chartKey = (seriesNames) => JSON.stringify(seriesNames);

  return { ...styler, columnBars, lineSeries, chartOption, columnChartProps, chartKey };
};

/** The styler a dashboard provides. Outside a dashboard, such as in a GLQL block, it is classic. */
export const CHART_STYLER_INJECT = {
  from: CHART_STYLER_INJECTION_KEY,
  default: () => createStyler(CHART_STYLE_CLASSIC),
};
