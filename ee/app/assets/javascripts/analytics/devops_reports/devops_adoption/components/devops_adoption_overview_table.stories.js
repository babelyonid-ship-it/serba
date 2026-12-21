import {
  mockDevopsAdoptionNamespace,
  mockDevopsAdoptionPendingNamespace,
  mockNamespace,
} from './stories_constants';
import DevopsAdoptionOverviewTable from './devops_adoption_overview_table.vue';

const mockTableData = {
  __typename: 'DevopsAdoptionEnabledNamespaceConnection',
  nodes: [mockDevopsAdoptionNamespace],
};

const mockTableNoData = {
  __typename: 'DevopsAdoptionEnabledNamespaceConnection',
  nodes: [],
};

export default {
  component: DevopsAdoptionOverviewTable,
  title: 'ee/analytics/devops_reports/devops_adoption/components/devops_adoption_overview_table',
};

const createTemplate =
  ({ groupGid = 'fake-group' } = {}) =>
  (args, { argTypes }) => ({
    components: { DevopsAdoptionOverviewTable },
    props: Object.keys(argTypes),
    provide: {
      groupGid,
    },
    template: `<devops-adoption-overview-table v-bind="$props" />`,
  });

const Template = createTemplate();

const defaultArgs = {
  data: mockTableData,
};

export const Default = Template.bind({});
Default.args = defaultArgs;

export const NoData = Template.bind({});
NoData.args = {
  data: mockTableNoData,
};

export const WithPendingRow = Template.bind({});
WithPendingRow.args = {
  data: {
    ...mockTableData,
    nodes: [mockDevopsAdoptionNamespace, mockDevopsAdoptionPendingNamespace],
  },
};

export const WithCurrentGroupRow = createTemplate({ groupGid: mockNamespace.id }).bind({});
WithCurrentGroupRow.args = {
  data: mockTableData,
};
