import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import getGroupProjects from '../graphql/queries/get_group_projects.query.graphql';
import getProjectsTestCoverage from '../graphql/queries/get_projects_test_coverage.query.graphql';
import TestCoverageTable from './test_coverage_table.vue';
import {
  groupProjectsResponse,
  projectsTestCoverageResponse,
  projectsTestCoverageNoDataResponse,
} from './stories_constants';

Vue.use(VueApollo);

export default {
  component: TestCoverageTable,
  title: 'ee/analytics/repository_analytics/components/test_coverage_table',
};

const createStory = ({ mockApollo, response = projectsTestCoverageResponse } = {}) => {
  const defaultApolloProvider = createMockApollo([
    [getProjectsTestCoverage, () => Promise.resolve(response)],
    [getGroupProjects, () => Promise.resolve(groupProjectsResponse)],
  ]);

  return (args, { argTypes }) => ({
    components: { TestCoverageTable },
    apolloProvider: mockApollo || defaultApolloProvider,
    provide: {
      groupFullPath: 'path/to/group',
      groupName: 'Group Awesome',
    },
    props: Object.keys(argTypes),
    template: '<test-coverage-table />',
  });
};

export const Default = {
  render: createStory(),
};

export const Loading = {
  render: createStory({
    mockApollo: createMockApollo([
      [getProjectsTestCoverage, () => new Promise(() => {})],
      [getGroupProjects, () => Promise.resolve(groupProjectsResponse)],
    ]),
  }),
};

export const NoData = {
  render: createStory({ response: projectsTestCoverageNoDataResponse }),
};

// The component falls back to the empty state on error, so this looks like NoData.
export const ErrorState = {
  render: createStory({
    mockApollo: createMockApollo([
      [getProjectsTestCoverage, () => Promise.reject(new Error('Network error'))],
      [getGroupProjects, () => Promise.resolve(groupProjectsResponse)],
    ]),
  }),
};
