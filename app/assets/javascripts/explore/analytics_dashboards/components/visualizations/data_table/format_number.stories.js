import DataTable from './data_table.vue';
import FormatNumber from './format_number.vue';

export default {
  component: FormatNumber,
  title: 'explore/analytics_dashboards/components/visualizations/data_table/format_number',
};

const Template = (args, { argTypes }) => ({
  components: { FormatNumber },
  props: Object.keys(argTypes),
  template: `<format-number :value="value" :fraction-digits="fractionDigits" />`,
});

const TableTemplate = (args, { argTypes }) => ({
  components: { DataTable },
  props: Object.keys(argTypes),
  template: `<data-table :data="data" :options="options" />`,
});

export const Default = Template.bind({});
Default.args = { value: 1234567 };

export const WithFractionDigits = Template.bind({});
WithFractionDigits.args = { value: 1234.5678, fractionDigits: 2 };

export const NoValue = Template.bind({});
NoValue.args = { value: undefined };

export const InTable = TableTemplate.bind({});
InTable.args = {
  data: {
    nodes: [
      { name: 'Deployments', formatted: { value: 1234567 } },
      { name: 'Success rate', formatted: { value: 98.7654, fractionDigits: 1 } },
      { name: 'Lead time', formatted: { value: null } },
    ],
  },
  options: {
    fields: [
      { key: 'name', label: 'Metric' },
      { key: 'formatted', label: 'Formatted number', component: 'FormatNumber' },
    ],
  },
};
