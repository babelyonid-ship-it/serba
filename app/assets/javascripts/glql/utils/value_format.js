import { __, sprintf, formatNumber } from '~/locale';
import {
  timeIntervalInWords,
  humanizeTimeInterval,
} from '~/lib/utils/datetime/date_format_utility';
import { baseFieldKeyOf, labelWithParameter } from './chart_data';

// The most fraction digits a plain number keeps, per unit. The formatters and the stat count-up
// both read these, so a stat counts up to the same rounded number it would show formatted.
const FRACTION_DIGITS = { count: 3, credits: 2, ratio: 2 };
const COMPACT_FRACTION_DIGITS = 2;

export const formatCount = (value) =>
  formatNumber(value, { maximumFractionDigits: FRACTION_DIGITS.count });

// Compact notation where horizontal space is tight: 2,500,000 → 2.5M.
// Axes keep 1 fraction digit; stats use 2 for extra precision at large sizes.
export const formatCountCompact = (
  value,
  { lowercaseThousands = false, maximumFractionDigits = 1 } = {},
) => {
  const formatted = formatNumber(value, { notation: 'compact', maximumFractionDigits });

  return lowercaseThousands && typeof formatted === 'string'
    ? formatted.replace('K', 'k')
    : formatted;
};

// Credits are fractional amounts, so cap the digits at cents-style precision.
export const formatCredits = (value) =>
  formatNumber(value, { maximumFractionDigits: FRACTION_DIGITS.credits });

export const formatRatio = (value) =>
  formatNumber(value, { maximumFractionDigits: FRACTION_DIGITS.ratio });

export const formatRate = (value) => {
  const percentage = value * 100;
  const rounded = percentage % 1 === 0 ? percentage.toFixed(0) : percentage.toFixed(1);
  return `${rounded}%`;
};

export const formatDuration = (seconds) => timeIntervalInWords(seconds, { abbreviated: true });

// Compact notation for chart axes: keeps the largest applicable unit only
// (`1h 27m 32s` → `1.5h`). Cells and tooltips keep the full-digit `formatDuration`.
export const formatDurationCompact = (seconds) =>
  humanizeTimeInterval(seconds, { abbreviated: true });

const rawString = (value) => (value == null ? '' : String(value));

// Each unit owns its cell and axis formatters. Rates render the same in both
// contexts; counts and durations get a compact variant on the axis.
const UNITS = {
  count: { cell: formatCount, axis: formatCountCompact },
  credits: { cell: formatCredits, axis: formatCountCompact },
  ratio: { cell: formatRatio, axis: formatCountCompact },
  rate: { cell: formatRate, axis: formatRate },
  duration: { cell: formatDuration, axis: formatDurationCompact },
};

const unitByFieldKey = {
  acceptanceRate: 'rate',
  successRate: 'rate',
  failureRate: 'rate',
  canceledRate: 'rate',
  skippedRate: 'rate',
  completionRate: 'rate',
  acceptedCount: 'count',
  rejectedCount: 'count',
  shownCount: 'count',
  totalCount: 'count',
  usersCount: 'count',
  finishedCount: 'count',
  projectsCount: 'count',
  sessionsCount: 'count',
  writeSessionsCount: 'count',
  readOnlySessionsCount: 'count',
  suggestionSizeSum: 'count',
  throughputCount: 'count',
  featuresCount: 'count',
  returningUsersCount: 'count',
  previousPeriodUsersCount: 'count',
  joinedUsersCount: 'count',
  churnedUsersCount: 'count',
  flowTypesCount: 'count',
  createdMrCountMin: 'count',
  createdMrCountMax: 'count',
  createdMrCountMean: 'count',
  createdMrCountSum: 'count',
  createdMrCountQuantile: 'count',
  mergedMrCountMin: 'count',
  mergedMrCountMax: 'count',
  mergedMrCountMean: 'count',
  mergedMrCountSum: 'count',
  mergedMrCountQuantile: 'count',
  closedMrCountMin: 'count',
  closedMrCountMax: 'count',
  closedMrCountMean: 'count',
  closedMrCountSum: 'count',
  closedMrCountQuantile: 'count',
  openMrCountMin: 'count',
  openMrCountMax: 'count',
  openMrCountMean: 'count',
  openMrCountSum: 'count',
  openMrCountQuantile: 'count',
  creditsUsedMin: 'credits',
  creditsUsedMax: 'credits',
  creditsUsedMean: 'credits',
  creditsUsedSum: 'credits',
  creditsUsedQuantile: 'credits',
  creditsPerMergedMrRatio: 'credits',
  authorsCount: 'count',
  mergedPerAuthorRatio: 'ratio',
  duration: 'duration',
  queuedDuration: 'duration',
  durationQuantile: 'duration',
  durationMean: 'duration',
  durationMin: 'duration',
  durationMax: 'duration',
  durationSum: 'duration',
  timeToMergeQuantile: 'duration',
  timeToMergeMean: 'duration',
  timeToMergeMin: 'duration',
  timeToMergeMax: 'duration',
  timeToMergeSum: 'duration',
  deploymentCount: 'count',
  deploymentFrequency: 'count',
  changeFailureRate: 'rate',
  leadTimeForChangesQuantile: 'duration',
  timeToRestoreServiceQuantile: 'duration',
};

export const unitFor = (fieldKey) => unitByFieldKey[fieldKey] ?? null;

// Counts of unique values: a value in two series would be counted twice in a total.
const distinctCountFieldKeys = new Set([
  'usersCount',
  'projectsCount',
  'sessionsCount',
  'writeSessionsCount',
  'readOnlySessionsCount',
  'featuresCount',
  'flowTypesCount',
  'returningUsersCount',
  'previousPeriodUsersCount',
  'joinedUsersCount',
  'churnedUsersCount',
  'authorsCount',
]);

// Counts and sums end in `Count` or `Sum` (`lib/gitlab/analytics/aggregation`). A flat mean,
// minimum or maximum starts with its kind instead, so a mean of a count must not pass as a count.
export const isAdditiveMetric = (metric) => {
  const fieldKey = baseFieldKeyOf(metric) ?? '';
  return (
    !distinctCountFieldKeys.has(fieldKey) &&
    /^(?!(?:mean|min|max)[A-Z]).*(?:Count|Sum)$/.test(fieldKey)
  );
};

export const formatterFor = (fieldKey) => UNITS[unitFor(fieldKey)]?.cell ?? rawString;

export const axisFormatterFor = (fieldKey) => UNITS[unitFor(fieldKey)]?.axis ?? rawString;

export const valueFormatterFor = (metric) => formatterFor(baseFieldKeyOf(metric));

// Compact notation per unit: numbers gain a compact suffix (1,450,191 -> 1.45M),
// rates stay in their already-short percentage format, and durations drop to
// their largest unit (1h 1m 1s -> 1h).
const formatCountCompactTwoDigits = (value) =>
  formatCountCompact(value, { maximumFractionDigits: COMPACT_FRACTION_DIGITS });

const COMPACT_BY_UNIT = {
  count: formatCountCompactTwoDigits,
  credits: formatCountCompactTwoDigits,
  ratio: formatCountCompactTwoDigits,
  rate: formatRate,
  duration: formatDurationCompact,
};

export const compactValueFormatterFor = (metric) => {
  const fieldKey = baseFieldKeyOf(metric);
  return COMPACT_BY_UNIT[unitFor(fieldKey)] ?? formatterFor(fieldKey);
};

// Plain numbers keep the bar list's own precision and lowercase thousands suffix.
export const barListValueFormatterFor = (metric, { compact = true } = {}) => {
  if (!['rate', 'duration'].includes(unitFor(baseFieldKeyOf(metric)))) return null;

  return compact ? compactValueFormatterFor(metric) : valueFormatterFor(metric);
};

// The count-up animation rounds with `toFixed`, which can differ from Intl: 1.0005 formats as
// 1.001, but `toFixed(3)` gives 1.000. Rounding with Intl first gives a number both show the same.
export const countUpTargetFor = (metric, { compact = false } = {}) => {
  const unitDigits = FRACTION_DIGITS[unitFor(baseFieldKeyOf(metric))];

  return (value) => {
    if (unitDigits === undefined || typeof value !== 'number' || !Number.isFinite(value)) {
      return null;
    }

    const maximumFractionDigits = compact ? COMPACT_FRACTION_DIGITS : unitDigits;
    const rounded = formatNumber(value, { maximumFractionDigits, useGrouping: false }, 'en');

    return {
      // Adding 0 turns a -0 into 0, which is what the animation would end on.
      value: Number(rounded) + 0,
      decimalPlaces: rounded.split('.')[1]?.length ?? 0,
    };
  };
};

const UNIT_LABELS = {
  count: () => __('Count'),
  credits: () => __('Credits'),
  ratio: () => __('Ratio'),
  rate: () => __('Percentage'),
  duration: () => __('Duration'),
};

/**
 * Returns a human-readable label for the given unit key.
 * Used as the Y-axis title when multiple metrics share the same unit.
 */
export const labelForUnit = (unit) => UNIT_LABELS[unit]?.() ?? '';

/**
 * Builds a map of { [metricLabel]: cellFormatter } for tooltip formatting.
 * Shared across all chart types that display multiple metrics.
 * Keys use the parameterised label so they match the series names produced
 * by the chart_data builders; formatValueForLabel resolves by series name.
 */
export const buildFormatterByLabel = (metrics) =>
  Object.fromEntries(metrics.map((m) => [labelWithParameter(m), formatterFor(baseFieldKeyOf(m))]));

/**
 * Looks up the cell formatter for a series label and applies it to a value.
 * Falls back to identity formatting for unknown labels so mixed-unit charts
 * never mis-format a value (e.g. rendering a count as a percentage).
 */
export const formatValueForLabel = (formatterByLabel, label, value) =>
  (formatterByLabel[label] ?? formatterFor(null))(value);

/**
 * Returns the compact axis formatter when all metrics share the same unit,
 * or null when they have mixed units (letting ECharts use its default).
 */
export const buildSharedAxisFormatter = (metrics) => {
  if (metrics.length === 0) return null;
  const units = metrics.map((m) => unitFor(baseFieldKeyOf(m)));
  if (units[0] == null || !units.every((u) => u === units[0])) return null;
  return axisFormatterFor(baseFieldKeyOf(metrics[0]));
};

/**
 * Derives a Y-axis title from the metrics list:
 * - Single metric: the metric's own parameterised label (e.g. "Total count",
 *   "Duration quantile (0.5)")
 * - Multiple metrics, same unit: the unit label (e.g. "Count")
 * - Multiple metrics, mixed units: empty string
 */
export const yAxisTitleFor = (metrics) => {
  if (metrics.length === 0) return '';
  if (metrics.length === 1) return labelWithParameter(metrics[0]);
  const units = metrics.map((m) => unitFor(baseFieldKeyOf(m)));
  if (units[0] != null && units.every((u) => u === units[0])) {
    return labelForUnit(units[0]);
  }
  return '';
};

/**
 * Combines a two-dimension chart's category axis title so it reflects both
 * the primary dimension (the axis categories) and the secondary dimension
 * (conveyed only through the legend/stack otherwise), e.g. "Language by IDE".
 */
export const dimensionAxisTitleFor = (primaryDimension, secondaryDimension) =>
  sprintf(__('%{primary} by %{secondary}'), {
    primary: labelWithParameter(primaryDimension),
    secondary: labelWithParameter(secondaryDimension),
  });
