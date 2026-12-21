import { GlLineChart, GlStackedColumnChart } from '@gitlab/ui/src/charts';
import { dashboardThemeArgTypes, withDashboardTheme } from '../../stories_decorators';
import { StyledChart } from './stories_styled_chart';

// The panel draws the chart on GitLab's surface color, as a dashboard does.
const withPanel = (story) => ({
  components: { story },
  template: `
    <div class="gl-border gl-rounded-lg gl-border-default gl-bg-default gl-p-5">
      <story />
    </div>`,
});

export default {
  component: GlStackedColumnChart,
  subcomponents: { GlLineChart },
  title: 'explore/analytics_dashboards/components/visualizations/styled_charts',
  decorators: [withPanel, withDashboardTheme('modern')],
  argTypes: dashboardThemeArgTypes,
};

const DAY_COUNT = 28;
const DAYS = Array.from({ length: DAY_COUNT }, (_, i) =>
  new Date(Date.UTC(2026, 9, 13 + i)).toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
    timeZone: 'UTC',
  }),
);

// A swing that repeats about every 12.6 days, plus fixed day-to-day noise, so the stories look
// the same on every load.
const dailyCounts = (base, swing, phase) =>
  DAYS.map((_, i) =>
    Math.max(
      0,
      Math.round(base + swing * Math.sin(i / 2 + phase) + ((i * 7 + phase * 13) % 5) - 2),
    ),
  );

// Days the query returned no row for. The tooltip lists such a series last, as no data.
const withGaps = (data, days) => data.map((value, i) => (days.includes(i) ? null : value));
// Only `chat` has a value on this day, so its column has one segment and its tooltip no total.
const QUIET_DAY = 15;

const SESSIONS_BY_FLOW = [
  { name: 'developer/v1', data: withGaps(dailyCounts(9, 5, 0), [QUIET_DAY]) },
  { name: 'code_review/v1', data: withGaps(dailyCounts(8, 4, 1), [QUIET_DAY]) },
  { name: 'chat', data: withGaps(dailyCounts(7, 4, 2), [4]) },
  { name: 'fix_pipeline/v1', data: withGaps(dailyCounts(6, 3, 3), [QUIET_DAY]) },
  { name: 'issue_to_mr', data: withGaps(dailyCounts(5, 3, 4), [QUIET_DAY]) },
  // Zero on some days, so the cap passes down to the segment below.
  {
    name: 'Other (6)',
    data: withGaps(
      dailyCounts(12, 10, 5).map((value, i) => (i % 6 === 2 ? 0 : value)),
      [QUIET_DAY],
    ),
  },
];

const REVIEW_OUTCOMES_DAYS = DAYS.slice(0, 7);
const REVIEW_OUTCOMES = [
  { name: 'Approved', data: [32, 41, 38, 45, 52, 47, 55] },
  { name: 'Changes requested', data: [18, 22, 19, null, 21, 26, 23] },
  { name: 'Abandoned', data: [6, 8, 5, 9, 7, 6, 8] },
];

// Nov 6 (row 24) has a gap on both sides, so it has no segment and shows as a dot.
const REVIEWS_REQUESTED = [
  { name: 'Reviews requested', data: withGaps(dailyCounts(10, 4, 0), [17, 23, 25]) },
];

const DEVELOPER_SESSIONS_BY_STATUS = [
  { name: 'Completed', data: withGaps(dailyCounts(6, 4, 0), [20]) },
  { name: 'Paused', data: dailyCounts(1, 1, 1) },
  { name: 'Awaiting input', data: dailyCounts(1, 1, 2) },
  { name: 'In progress', data: dailyCounts(1, 1, 3) },
  { name: 'Canceled', data: dailyCounts(1, 1, 4) },
  { name: 'Failed', data: dailyCounts(1, 2, 5) },
];

// Declares StyledChart's props so only those are forwarded, plus theme so it doesn't fall
// through to the DOM as an attribute.
const Template = () => ({
  components: { StyledChart },
  props: {
    theme: { type: String, default: undefined },
    ...StyledChart.props,
  },
  computed: {
    chartProps() {
      const { theme, ...chartProps } = this.$props;
      return chartProps;
    },
  },
  template: '<styled-chart v-bind="chartProps" />',
});

const stackedColumnArgs = {
  type: 'column',
  stacked: true,
  categories: DAYS,
  series: SESSIONS_BY_FLOW,
  xAxisTitle: 'Created (daily) by Flow type',
  yAxisTitle: 'Sessions',
};

export const StackedColumns = Template.bind({});
StackedColumns.args = stackedColumnArgs;

export const GroupedColumns = Template.bind({});
GroupedColumns.args = {
  type: 'column',
  stacked: false,
  categories: REVIEW_OUTCOMES_DAYS,
  series: REVIEW_OUTCOMES,
  xAxisTitle: 'Created (daily)',
  yAxisTitle: 'Reviews',
};

export const LineOneSeries = Template.bind({});
LineOneSeries.args = {
  type: 'line',
  categories: DAYS,
  series: REVIEWS_REQUESTED,
  xAxisTitle: 'Timestamp (daily)',
  yAxisTitle: 'Count',
};

export const LineSixSeries = Template.bind({});
LineSixSeries.args = {
  type: 'line',
  categories: DAYS,
  series: DEVELOPER_SESSIONS_BY_STATUS,
  xAxisTitle: 'Created (daily)',
  yAxisTitle: 'Count',
};

// The cap is placed from the data, so columns topped by `Other (6)` lose their rounded top.
export const LegendHidesSeries = Template.bind({});
LegendHidesSeries.args = { ...stackedColumnArgs, hideOnLoad: ['Other (6)'] };

export const TooltipWithTotal = Template.bind({});
TooltipWithTotal.args = { ...stackedColumnArgs, hoverOnLoad: 9 };
