import { withVuexStore } from 'storybook_addons/vuex_store';
import TypeOfWorkCharts from './type_of_work_charts.vue';
import { createLabelsApolloProvider, groupPath, tasksByTypeChartData } from './stories_constants';

export default {
  component: TypeOfWorkCharts,
  title: 'ee/analytics/cycle_analytics/components/tasks_by_type/type_of_work_charts',
  decorators: [withVuexStore],
};

const createStoryWithState = () => {
  return (args, { argTypes, createVuexStore }) => ({
    components: { TypeOfWorkCharts },
    apolloProvider: createLabelsApolloProvider(),
    props: Object.keys(argTypes),
    template: '<type-of-work-charts v-bind="$props" />',
    store: createVuexStore({
      state: {
        groupPath,
        namespace: { name: 'Some namespace' },
        createdAfter: new Date('2023-01-01'),
        createdBefore: new Date('2023-12-31'),
      },
      getters: {
        selectedProjectIds: () => [],
      },
    }),
  });
};

export const Default = createStoryWithState().bind({});
Default.args = { chartData: tasksByTypeChartData };

export const NoData = createStoryWithState().bind({});
NoData.args = { chartData: { data: [] } };

export const ErrorMessage = createStoryWithState().bind({});
ErrorMessage.args = { chartData: { data: [] }, errorMessage: 'Failed to load chart' };
