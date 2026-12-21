import DashboardLayout from 'storybook_helpers/dashboards/dashboard_layout.vue';
import ColumnChart from './column_chart.vue';

export default {
  component: ColumnChart,
  title: 'ee/explore/analytics_dashboards/components/visualizations/column_chart',
};

const mergeRequestsSeries = {
  name: 'Merge requests',
  data: [
    ['Mon', 32],
    ['Tue', 45],
    ['Wed', 38],
    ['Thu', 51],
    ['Fri', 27],
  ],
};

const issuesSeries = {
  name: 'Issues',
  data: [
    ['Mon', 18],
    ['Tue', 22],
    ['Wed', 30],
    ['Thu', 25],
    ['Fri', 14],
  ],
};

const defaultArgs = {
  data: [mergeRequestsSeries],
  options: {
    xAxis: { type: 'category' },
    yAxis: { type: 'value' },
  },
};

const Template = (args, { argTypes }) => ({
  components: { ColumnChart },
  props: Object.keys(argTypes),
  template: `
    <div class="gl-h-48">
      <column-chart :data="data" :options="options" />
    </div>`,
});

const WithDashboard = (args, { argTypes }) => ({
  components: { ColumnChart, DashboardLayout },
  props: Object.keys(argTypes),
  template: `
    <dashboard-layout :panels="panelsConfig">
      <column-chart :data="data" :options="options" />
    </dashboard-layout>`,
});

export const Default = Template.bind({});
Default.args = defaultArgs;

export const MultipleSeries = Template.bind({});
MultipleSeries.args = {
  ...defaultArgs,
  data: [mergeRequestsSeries, issuesSeries],
};

export const WithAxisNames = Template.bind({});
WithAxisNames.args = {
  ...defaultArgs,
  options: {
    xAxis: { type: 'category', name: 'Day' },
    yAxis: { type: 'value', name: 'Count' },
  },
};

export const InDashboardPanel = WithDashboard.bind({});
InDashboardPanel.args = {
  ...defaultArgs,
  data: [mergeRequestsSeries, issuesSeries],
  panelsConfig: [
    {
      id: '1',
      title: 'Merge requests and issues',
      gridAttributes: { yPos: 0, xPos: 0, width: 12, height: 3 },
    },
  ],
};
