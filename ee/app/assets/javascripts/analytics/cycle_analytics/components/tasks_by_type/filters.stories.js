import { withVuexStore } from 'storybook_addons/vuex_store';
import { TASKS_BY_TYPE_MAX_LABELS } from '../../constants';
import { createLabelsApolloProvider, groupPath, subjectFilter } from './stories_constants';
import TasksByTypeFilters from './filters.vue';

export default {
  component: TasksByTypeFilters,
  title: 'ee/analytics/cycle_analytics/components/tasks_by_type/filters',
  decorators: [withVuexStore],
};

const Template = (args, { argTypes, createVuexStore }) => ({
  components: { TasksByTypeFilters },
  apolloProvider: createLabelsApolloProvider(),
  props: Object.keys(argTypes),
  template: '<tasks-by-type-filters v-bind="$props" />',
  store: createVuexStore({
    state: { groupPath },
  }),
});

export const Default = Template.bind({});
Default.args = {
  maxLabels: TASKS_BY_TYPE_MAX_LABELS,
  selectedLabelNames: [],
  subjectFilter,
};

export const WithSelectedLabels = Template.bind({});
WithSelectedLabels.args = {
  ...Default.args,
  selectedLabelNames: ['bug', 'feature'],
};
