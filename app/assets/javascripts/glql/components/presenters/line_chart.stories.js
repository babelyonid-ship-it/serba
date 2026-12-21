import {
  MOCK_AGGREGATED_DATA_ONE_DIM,
  MOCK_AGGREGATED_FIELDS_ONE_DIM_ONE_METRIC,
  MOCK_AGGREGATED_FIELDS_ONE_DIM_TWO_METRICS,
  MOCK_AGGREGATED_FIELDS_TWO_DIMS_ONE_METRIC,
} from 'jest/glql/mock_data';
import {
  dashboardThemeArgTypes,
  withDashboardTheme,
} from '~/explore/analytics_dashboards/stories_decorators';
import LineChart from './line_chart.vue';

export default {
  component: LineChart,
  title: 'glql/components/presenters/line_chart',
  decorators: [withDashboardTheme()],
  argTypes: {
    ...dashboardThemeArgTypes,
    data: { control: false, description: 'Aggregated query result, as `{ nodes: [] }`.' },
    fields: { control: false, description: 'Dimension and metric fields the query selected.' },
    loading: { control: 'boolean' },
    pageSize: {
      control: 'number',
      description:
        "How many first-dimension values each page shows, from the block's `limit`. Null shows all.",
    },

    // events
    error: { action: 'error' },
  },
};

const Template = (args, { argTypes }) => ({
  components: { LineChart },
  props: Object.keys(argTypes),
  template: `<line-chart
    :data="data"
    :fields="fields"
    :loading="loading"
    :page-size="pageSize"
    v-on="{ error }"
  />`,
});

export const Default = Template.bind({});
Default.args = {
  data: MOCK_AGGREGATED_DATA_ONE_DIM,
  fields: MOCK_AGGREGATED_FIELDS_ONE_DIM_ONE_METRIC,
  loading: false,
  pageSize: null,
};

// One dimension plots a series per metric.
export const TwoMetrics = Template.bind({});
TwoMetrics.args = {
  ...Default.args,
  fields: MOCK_AGGREGATED_FIELDS_ONE_DIM_TWO_METRICS,
};

// Three languages, two to a page: Previous and Next page through them.
export const Paged = Template.bind({});
Paged.args = {
  ...Default.args,
  pageSize: 2,
};

// A single line gets a wash below it; the zero value shows how the wash meets the axis.
export const Modern = Template.bind({});
Modern.args = {
  ...Default.args,
  theme: 'modern',
  data: {
    nodes: [
      { language: 'ruby', totalCount: 21 },
      { language: 'python', totalCount: 14 },
      { language: 'go', totalCount: 0 },
      { language: 'rust', totalCount: 9 },
    ],
  },
};

export const ModernTwoMetrics = Template.bind({});
ModernTwoMetrics.args = {
  ...TwoMetrics.args,
  theme: 'modern',
};

const LANGUAGE = { key: 'language', label: 'Language', name: 'language', type: 'dimension' };
const SHOWN = { key: 'shownCount', label: 'Shown', name: 'shownCount', type: 'metric' };
const ACCEPTED = { key: 'acceptedCount', label: 'Accepted', name: 'acceptedCount', type: 'metric' };
const REJECTED = { key: 'rejectedCount', label: 'Rejected', name: 'rejectedCount', type: 'metric' };
const SKIPPED = { key: 'skippedCount', label: 'Skipped', name: 'skippedCount', type: 'metric' };

// Four lines are too many to wash, so none gets a fill; one value is zero.
export const ModernFourMetrics = Template.bind({});
ModernFourMetrics.args = {
  ...Default.args,
  theme: 'modern',
  fields: [LANGUAGE, SHOWN, ACCEPTED, REJECTED, SKIPPED],
  data: {
    nodes: [
      { language: 'ruby', shownCount: 8, acceptedCount: 5, rejectedCount: 3, skippedCount: 2 },
      { language: 'python', shownCount: 6, acceptedCount: 2, rejectedCount: 4, skippedCount: 1 },
      { language: 'go', shownCount: 4, acceptedCount: 3, rejectedCount: 0, skippedCount: 2 },
      { language: 'rust', shownCount: 7, acceptedCount: 4, rejectedCount: 2, skippedCount: 3 },
    ],
  },
};

export const Loading = Template.bind({});
Loading.args = {
  ...Default.args,
  loading: true,
};

export const NoData = Template.bind({});
NoData.args = {
  ...Default.args,
  data: { nodes: [] },
};

// A line chart takes at most one dimension, so a second one is a block authoring error.
// The embedded view shows it as an alert; here it lands in the Actions panel.
export const ValidationError = Template.bind({});
ValidationError.args = {
  ...Default.args,
  fields: MOCK_AGGREGATED_FIELDS_TWO_DIMS_ONE_METRIC,
};
