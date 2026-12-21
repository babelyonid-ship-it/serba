import MergeRequestsChart from './merge_requests_chart.vue';

export default {
  component: MergeRequestsChart,
  title: 'ee/analytics/contribution_analytics/components/merge_requests_chart',
};

const Template = (args, { argTypes }) => ({
  components: { MergeRequestsChart },
  props: Object.keys(argTypes),
  template: '<merge-requests-chart v-bind="$props" />',
});

const args = {
  mergeRequests: [
    { user: 'Mario', created: 150, closed: 10, merged: 12 },
    { user: 'Luigi', created: 140, closed: 100, merged: 34 },
    { user: 'Peach', created: 130, closed: 50, merged: 64 },
    { user: 'Yoshi', created: 110, closed: 25, merged: 143 },
    { user: 'Bowser', created: 70, closed: 125, merged: 56 },
    { user: 'Donkey Kong', created: 30, closed: 0, merged: 12 },
    { user: 'Toad', created: 10, closed: 75, merged: 10 },
  ],
};

export const Default = Template.bind({});
Default.args = args;

export const NoData = Template.bind({});
NoData.args = { mergeRequests: [] };

export const WithDataZoom = Template.bind({});
WithDataZoom.args = {
  mergeRequests: Array.from({ length: 60 }, (_, i) => ({
    user: `User ${i + 1}`,
    created: ((i * 37) % 150) + 1,
    closed: ((i * 53) % 120) + 1,
    merged: ((i * 29) % 140) + 1,
  })),
};
