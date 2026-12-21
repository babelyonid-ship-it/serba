import filtersEmptyStateSvgPath from '@gitlab/svgs/dist/illustrations/empty-state/empty-search-md.svg?url';
import { pinia } from '~/pinia/instance';
import { useIssuesAnalytics } from '../stores';
import IssuesAnalyticsChart from './issues_analytics_chart.vue';
import { mockIssueAnalyticsChartData } from './stories_constants';

export default {
  component: IssuesAnalyticsChart,
  title: 'ee/issues_analytics/components/issues_analytics_chart',
};

const createStoryWithState = ({ state = {} }) => {
  return (args, { argTypes }) => {
    const store = useIssuesAnalytics(pinia);
    store.$reset();
    store.$patch({
      loading: false,
      chartData: mockIssueAnalyticsChartData,
      ...state,
    });
    store.fetchChartData = () => Promise.resolve();

    return {
      components: { IssuesAnalyticsChart },
      props: Object.keys(argTypes),
      pinia,
      provide: {
        canCreateProjects: false,
        endpoint: '/fake/endpoint',
        filtersEmptyStateSvgPath,
        fullPath: 'gitlab-org',
        groupId: 1,
        isGroup: true,
        newProjectPath: '/projects/new',
        showNewIssueDropdown: false,
        signInPath: '/users/sign_in',
      },
      template: '<issues-analytics-chart v-bind="$props" />',
    };
  };
};

const defaultState = {};
export const Default = createStoryWithState(defaultState).bind({});

const loadingState = { state: { loading: true } };
export const Loading = createStoryWithState(loadingState).bind({});

const noDataState = { state: { chartData: {} } };
export const NoData = createStoryWithState(noDataState).bind({});

const noDataWithFiltersState = {
  state: { chartData: {}, filters: { author_username: 'root' } },
};
export const NoDataWithFilters = createStoryWithState(noDataWithFiltersState).bind({});
