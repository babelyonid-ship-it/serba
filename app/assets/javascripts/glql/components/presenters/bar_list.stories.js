import {
  MOCK_AGGREGATED_DATA_ONE_DIM,
  MOCK_AGGREGATED_DATA_TWO_DIMS,
  MOCK_AGGREGATED_FIELDS_ONE_DIM_ONE_METRIC,
  MOCK_AGGREGATED_FIELDS_TWO_DIMS_ONE_METRIC,
} from 'jest/glql/mock_data';
import BarList from './bar_list.vue';

// The shape the DAP Impact MR cycle time panels use: two quantiles plus a merged count.
const QUANTILE_FIELDS = [
  { key: 'Median', field: 'timeToMergeQuantile', label: 'Median', type: 'metric' },
  { key: 'p75', field: 'timeToMergeQuantile', label: 'p75', type: 'metric' },
  { key: 'throughputCount', field: 'throughputCount', label: 'Merged', type: 'metric' },
];

// 9h 24m and 23h, in seconds.
const QUANTILES = { nodes: [{ Median: 33840, p75: 82800, throughputCount: 2362 }] };

// The shape the DAP Impact "New vs returning" panel uses.
const NEW_VS_RETURNING_FIELDS = [
  {
    key: 'created',
    label: 'Created',
    name: 'created',
    type: 'dimension',
    parameters: { granularity: '30d' },
  },
  { key: 'New', field: 'joinedUsersCount', label: 'New', type: 'metric' },
  { key: 'Returning', field: 'returningUsersCount', label: 'Returning', type: 'metric' },
];

// Newest bucket first: `metricRows` reads only the first node, and the earlier bucket is the
// baseline `returningUsersCount` is compared against.
const NEW_VS_RETURNING = {
  nodes: [
    { created: '2026-08-15', New: 38, Returning: 112 },
    { created: '2026-07-16', New: 150, Returning: 0 },
  ],
};

const EIGHT_ROWS = {
  nodes: [30, 25, 15, 10, 8, 6, 4, 2].map((totalCount, i) => ({
    language: `lang-${i}`,
    totalCount,
  })),
};

const USERS_BY_LANGUAGE = {
  nodes: [
    { user: 'alice', language: 'ruby', totalCount: 40 },
    { user: 'alice', language: 'go', totalCount: 10 },
    { user: 'bob', language: 'ruby', totalCount: 30 },
    { user: 'bob', language: 'python', totalCount: 20 },
  ],
};

export default {
  component: BarList,
  title: 'glql/components/presenters/bar_list',
  argTypes: {
    data: { control: false, description: 'Aggregated query result, as `{ nodes: [] }`.' },
    comparisonData: {
      control: false,
      description:
        'Result of the same query over the previous period. Each paired row gets a trend.',
    },
    fields: { control: false, description: 'Dimension and metric fields the query selected.' },
    loading: { control: 'boolean' },
    displayConfig: {
      control: 'object',
      description:
        'Block `displayConfig`, e.g. `maxRows`, `metricRows`, `description`, `hiddenMetrics`. `valueLabels`, `color` and `scale` apply to one dimension or metric rows; `maxSeries` applies to two dimensions.',
    },
    source: {
      control: 'text',
      description: 'Data source, which can override whether a rise in a metric is good or bad.',
    },

    // events
    error: { action: 'error' },
  },
};

const Template = (args, { argTypes }) => ({
  components: { BarList },
  props: Object.keys(argTypes),
  template: `<bar-list
    :data="data"
    :comparison-data="comparisonData"
    :fields="fields"
    :loading="loading"
    :display-config="displayConfig"
    :source="source"
    v-on="{ error }"
  />`,
});

export const Default = Template.bind({});
Default.args = {
  data: MOCK_AGGREGATED_DATA_ONE_DIM,
  comparisonData: null,
  fields: MOCK_AGGREGATED_FIELDS_ONE_DIM_ONE_METRIC,
  loading: false,
  displayConfig: {},
  source: '',
};

// A single row past the cap stays on the first page, so three rows need a cap of one to page.
export const Paged = Template.bind({});
Paged.args = {
  ...Default.args,
  displayConfig: { maxRows: 1 },
};

// A seventh row would ride along on the first page, so it takes eight to page at the default
// of six.
export const PagedAtDefaultSize = Template.bind({});
PagedAtDefaultSize.args = {
  ...Default.args,
  data: EIGHT_ROWS,
};

// The Code Suggestions source reads a rise in `rejectedCount` as bad, so ruby (21 from 20) is red
// and python (14 from 20) green. go, up from 0, has no percentage and reads New.
export const WithTrends = Template.bind({});
WithTrends.args = {
  ...Default.args,
  fields: [
    MOCK_AGGREGATED_FIELDS_ONE_DIM_ONE_METRIC[0],
    { key: 'rejectedCount', label: 'Rejected count', name: 'rejectedCount', type: 'metric' },
  ],
  data: {
    nodes: [
      { language: 'ruby', rejectedCount: 21 },
      { language: 'python', rejectedCount: 14 },
      { language: 'go', rejectedCount: 10 },
    ],
  },
  comparisonData: {
    nodes: [
      { language: 'ruby', rejectedCount: 20 },
      { language: 'python', rejectedCount: 20 },
      { language: 'go', rejectedCount: 0 },
    ],
  },
  source: 'CodeSuggestions',
};

// A window metric can't drop its date dimension, so `metricRows` lays the metrics out as rows.
export const MetricRows = Template.bind({});
MetricRows.args = {
  ...Default.args,
  data: NEW_VS_RETURNING,
  fields: NEW_VS_RETURNING_FIELDS,
  displayConfig: { metricRows: true },
};

export const ValueOnlyLabels = Template.bind({});
ValueOnlyLabels.args = {
  ...Default.args,
  displayConfig: { valueLabels: 'value' },
};

export const BlueBars = Template.bind({});
BlueBars.args = {
  ...Default.args,
  displayConfig: { color: 'blue' },
};

export const ScaledToLargestRow = Template.bind({});
ScaledToLargestRow.args = {
  ...Default.args,
  displayConfig: { scale: 'max' },
};

// A log scale only looks different from a linear one when values span orders of magnitude.
export const LogScale = Template.bind({});
LogScale.args = {
  ...Default.args,
  data: {
    nodes: [
      { language: 'ruby', totalCount: 12000 },
      { language: 'python', totalCount: 900 },
      { language: 'go', totalCount: 45 },
      { language: 'rust', totalCount: 3 },
    ],
  },
  displayConfig: { scale: 'log' },
};

// The second dimension becomes stacked segments within each first-dimension row.
export const TwoDimensions = Template.bind({});
TwoDimensions.args = {
  ...Default.args,
  data: MOCK_AGGREGATED_DATA_TWO_DIMS,
  fields: MOCK_AGGREGATED_FIELDS_TWO_DIMS_ONE_METRIC,
};

// A tail of one series stays inline, so three languages need a cap of one to fold into Other
// and show the Show all toggle.
export const TwoDimensionsWithOtherSeries = Template.bind({});
TwoDimensionsWithOtherSeries.args = {
  ...TwoDimensions.args,
  data: USERS_BY_LANGUAGE,
  displayConfig: { maxSeries: 1 },
};

// Shares divide by the grand total, so an all-zero result renders rows at zero length
// rather than dividing by zero.
export const ZeroTotal = Template.bind({});
ZeroTotal.args = {
  ...Default.args,
  data: {
    nodes: [
      { language: 'ruby', totalCount: 0 },
      { language: 'go', totalCount: 0 },
    ],
  },
};

// Without a dimension each metric becomes a bar, so a metric that only the description
// quotes has to be named in `hiddenMetrics` to stay out of them.
export const WithDescription = Template.bind({});
WithDescription.args = {
  ...Default.args,
  data: QUANTILES,
  fields: QUANTILE_FIELDS,
  displayConfig: {
    description: '%{throughputCount} merged merge requests',
    hiddenMetrics: ['throughputCount'],
  },
};

export const NoData = Template.bind({});
NoData.args = {
  ...Default.args,
  data: { nodes: [] },
};

export const Loading = Template.bind({});
Loading.args = {
  ...Default.args,
  loading: true,
};

// An unknown display option value is a block error, not a silent fallback. The embedded view
// shows it as an alert; here it lands in the Actions panel.
export const ValidationError = Template.bind({});
ValidationError.args = {
  ...Default.args,
  displayConfig: { color: 'purple' },
};
