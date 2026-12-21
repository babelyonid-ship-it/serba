import {
  MOCK_AGGREGATED_DATA_ONE_DIM,
  MOCK_AGGREGATED_DATA_TWO_DIMS,
  MOCK_AGGREGATED_FIELDS_ONE_DIM_ONE_METRIC,
  MOCK_AGGREGATED_FIELDS_ONE_DIM_TWO_METRICS,
  MOCK_AGGREGATED_FIELDS_TWO_DIMS_ONE_METRIC,
} from 'jest/glql/mock_data';
import {
  dashboardThemeArgTypes,
  withDashboardTheme,
} from '~/explore/analytics_dashboards/stories_decorators';
import ColumnChart from './column_chart.vue';

export default {
  component: ColumnChart,
  title: 'glql/components/presenters/column_chart',
  decorators: [withDashboardTheme()],
  argTypes: {
    ...dashboardThemeArgTypes,
    data: { control: false, description: 'Aggregated query result, as `{ nodes: [] }`.' },
    fields: { control: false, description: 'Dimension and metric fields the query selected.' },
    loading: { control: 'boolean' },
    displayConfig: { control: 'object', description: 'Block `displayConfig`.' },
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
  components: { ColumnChart },
  props: Object.keys(argTypes),
  template: `<column-chart
    :data="data"
    :fields="fields"
    :loading="loading"
    :page-size="pageSize"
    :display-config="displayConfig"
    v-on="{ error }"
  />`,
});

export const Default = Template.bind({});
Default.args = {
  data: MOCK_AGGREGATED_DATA_ONE_DIM,
  fields: MOCK_AGGREGATED_FIELDS_ONE_DIM_ONE_METRIC,
  loading: false,
  displayConfig: {},
  pageSize: null,
};

// One dimension plots a series per metric.
export const TwoMetrics = Template.bind({});
TwoMetrics.args = {
  ...Default.args,
  fields: MOCK_AGGREGATED_FIELDS_ONE_DIM_TWO_METRICS,
};

// Stacking has no visible effect on a single metric, so it pairs with two.
export const Stacked = Template.bind({});
Stacked.args = {
  ...TwoMetrics.args,
  displayConfig: { stacked: true },
};

// A second dimension becomes the series, which is why only one metric fits.
export const TwoDimensions = Template.bind({});
TwoDimensions.args = {
  ...Default.args,
  data: MOCK_AGGREGATED_DATA_TWO_DIMS,
  fields: MOCK_AGGREGATED_FIELDS_TWO_DIMS_ONE_METRIC,
};

const LANGUAGES = ['ruby', 'python', 'go', 'javascript', 'rust', 'java', 'kotlin'];

// Seven languages over a cap of three: the legend shows three plus `Other (4)`.
export const TwoDimensionsWithMaxSeries = Template.bind({});
TwoDimensionsWithMaxSeries.args = {
  ...TwoDimensions.args,
  data: {
    nodes: ['user-0', 'user-1', 'user-2'].flatMap((user, userIndex) =>
      LANGUAGES.map((language, index) => ({
        user,
        language,
        totalCount: (LANGUAGES.length - index) * (3 - userIndex),
      })),
    ),
  },
  displayConfig: { maxSeries: 3 },
};

// Three languages, two to a page: Previous and Next page through them.
export const Paged = Template.bind({});
Paged.args = {
  ...Default.args,
  pageSize: 2,
};

// Pages by user, the first dimension, so every bar keeps all of its languages.
export const TwoDimensionsPaged = Template.bind({});
TwoDimensionsPaged.args = {
  ...TwoDimensions.args,
  pageSize: 1,
};

// The dashboard panel opts into fitting with `fitChartToPanel`. The 300px tile is about a
// `height: 39` panel.
const FitTemplate = (args, { argTypes }) => ({
  components: { ColumnChart },
  provide: { fitChartToPanel: true },
  props: Object.keys(argTypes),
  template: `<div class="gl-flex gl-flex-col gl-overflow-x-hidden gl-overflow-y-auto gl-border gl-p-3" :style="{ height: tileHeight }">
    <column-chart
      :data="data"
      :fields="fields"
      :loading="loading"
      :page-size="pageSize"
      :display-config="displayConfig"
      v-on="{ error }"
    />
  </div>`,
});

export const FitsDashboardTile = FitTemplate.bind({});
FitsDashboardTile.args = {
  ...Default.args,
  data: MOCK_AGGREGATED_DATA_TWO_DIMS,
  fields: MOCK_AGGREGATED_FIELDS_TWO_DIMS_ONE_METRIC,
  tileHeight: '300px',
};
FitsDashboardTile.argTypes = {
  tileHeight: { control: 'text', description: 'Height of the tile around the chart.' },
};

// Below the minimum plot height the tile scrolls instead of squeezing the plot.
export const TileShorterThanMinimum = FitTemplate.bind({});
TileShorterThanMinimum.args = {
  ...FitsDashboardTile.args,
  tileHeight: '180px',
};
TileShorterThanMinimum.argTypes = FitsDashboardTile.argTypes;

const LANGUAGE = { key: 'language', label: 'Language', name: 'language', type: 'dimension' };
const SHOWN = { key: 'shownCount', label: 'Shown', name: 'shownCount', type: 'metric' };
const ACCEPTED = { key: 'acceptedCount', label: 'Accepted', name: 'acceptedCount', type: 'metric' };
const REJECTED = { key: 'rejectedCount', label: 'Rejected', name: 'rejectedCount', type: 'metric' };

// A zero value, to check its column is empty rather than a sliver.
export const Modern = Template.bind({});
Modern.args = {
  ...Default.args,
  theme: 'modern',
  data: {
    nodes: [
      { language: 'ruby', totalCount: 21 },
      { language: 'python', totalCount: 14 },
      { language: 'go', totalCount: 0 },
    ],
  },
};

// Two counts, so the tooltip adds a total. Go's accepted count is zero, so its cap moves to the
// shown segment; rust's shown count is zero.
export const ModernStacked = Template.bind({});
ModernStacked.args = {
  ...Default.args,
  theme: 'modern',
  fields: [LANGUAGE, SHOWN, ACCEPTED],
  displayConfig: { stacked: true },
  data: {
    nodes: [
      { language: 'ruby', shownCount: 8, acceptedCount: 5 },
      { language: 'python', shownCount: 6, acceptedCount: 2 },
      { language: 'go', shownCount: 4, acceptedCount: 0 },
      { language: 'rust', shownCount: 0, acceptedCount: 3 },
    ],
  },
};

export const ModernGrouped = Template.bind({});
ModernGrouped.args = {
  ...Default.args,
  theme: 'modern',
  fields: [LANGUAGE, SHOWN, ACCEPTED, REJECTED],
  data: {
    nodes: [
      { language: 'ruby', shownCount: 8, acceptedCount: 5, rejectedCount: 3 },
      { language: 'python', shownCount: 6, acceptedCount: 2, rejectedCount: 4 },
      { language: 'go', shownCount: 4, acceptedCount: 3, rejectedCount: 1 },
    ],
  },
};

// Two unstacked metrics get two y-axes, and a chart with two y-axes stays classic.
export const ModernTwoMetrics = Template.bind({});
ModernTwoMetrics.args = {
  ...TwoMetrics.args,
  theme: 'modern',
};

// Ruby, the first series, has no row under user-2, so its segment there is a gap listed as
// "No data" after python.
export const ModernTwoDimensions = Template.bind({});
ModernTwoDimensions.args = {
  ...TwoDimensions.args,
  theme: 'modern',
  data: {
    nodes: MOCK_AGGREGATED_DATA_TWO_DIMS.nodes.filter(
      ({ user, language }) => user !== 'user-2' || language !== 'ruby',
    ),
  },
};

export const ModernTwoDimensionsWithMaxSeries = Template.bind({});
ModernTwoDimensionsWithMaxSeries.args = {
  ...TwoDimensionsWithMaxSeries.args,
  theme: 'modern',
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
