import { __, formatNumber } from '~/locale';
import { tooltipContentFromParams } from '~/glql/utils/chart_data';
import { EMPTY_VALUE, numberOrNull } from './chart_styles';

// Column params carry plain values, line params `[row, value]` tuples.
const valueOf = (value) => (Array.isArray(value) ? value[1] : value);

// In the modern style, `color` can be a gradient and `borderColor` the surface color, so both
// become the series color for the swatches.
export const withSeriesColors = (params, styler) => {
  if (!params?.seriesData) return params;

  return {
    ...params,
    seriesData: params.seriesData.map((entry) => {
      const color = styler.color(entry.seriesIndex);
      return { ...entry, value: valueOf(entry.value), color, borderColor: color };
    }),
  };
};

/** Rows by series name, largest first within a stack. Gaps come last, with a `null` value. */
export const tooltipRows = (params, styler) => {
  const seriesData = withSeriesColors(params, styler)?.seriesData ?? [];
  const isGap = ({ value }) => value === EMPTY_VALUE;
  const content = tooltipContentFromParams({
    ...params,
    seriesData: seriesData.filter((entry) => !isGap(entry)),
  });
  const gaps = seriesData
    .filter((entry) => isGap(entry))
    .map(({ seriesName, color }) => [seriesName, { color, value: null }]);

  return new Map([...content, ...gaps]);
};

/** The sum of the hovered values, or `null` when fewer than two series have a value. */
export const tooltipTotal = (params) => {
  const values = (params?.seriesData ?? [])
    .map(({ value }) => numberOrNull(valueOf(value)))
    .filter((value) => value !== null);
  if (values.length < 2) return null;

  return values.reduce((sum, value) => sum + value, 0);
};

export const formatTooltipValue = (value) => {
  if (value === null) return __('No data');
  return Number.isFinite(value) ? formatNumber(value) : value;
};
