import { GlCard, GlTable } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import TopEndpointsCard from 'ee/usage_quotas/requests/components/top_endpoints_card.vue';
import {
  ENDPOINT_GROUPS,
  PERIOD_DAYS,
  TOP_ENDPOINTS_LIMIT,
  TRAFFIC_CLASSES,
} from 'ee/usage_quotas/requests/utils';

describe('TopEndpointsCard', () => {
  let wrapper;

  const endpoints = [
    {
      id: 'API:GET /api/:version/projects/:id/repository/files/:file_path',
      path: 'GET /api/:version/projects/:id/repository/files/:file_path',
      trafficClass: TRAFFIC_CLASSES.API,
      requestCount: 7300000,
      wouldBlockCount: 120000,
    },
    {
      id: 'GIT:GET /:namespace/:project.git/info/refs',
      path: 'GET /:namespace/:project.git/info/refs',
      trafficClass: TRAFFIC_CLASSES.GIT,
      requestCount: 3600000,
      wouldBlockCount: 0,
    },
    {
      id: 'WEB:/:namespace/:project/-/merge_requests',
      path: '/:namespace/:project/-/merge_requests',
      trafficClass: TRAFFIC_CLASSES.WEB,
      requestCount: 1300000,
      wouldBlockCount: 0,
    },
  ];

  const endpointGroups = [
    { group: ENDPOINT_GROUPS.OTHER_ENDPOINTS, requestCount: 20000000, wouldBlockCount: 138000 },
  ];

  const createComponent = (props = {}) => {
    wrapper = mountExtended(TopEndpointsCard, {
      propsData: { endpoints, endpointGroups, ...props },
      stubs: { GlCard },
    });
  };

  const findTable = () => wrapper.findComponent(GlTable);
  const findRows = () => findTable().find('tbody').findAll('tr');
  const cellsOf = (row) => row.findAll('td').wrappers.map((cell) => cell.text());

  describe('with endpoints', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows the title', () => {
      expect(wrapper.find('h3').text()).toBe('Top endpoints');
    });

    it('shows what the table lists', () => {
      expect(wrapper.findByTestId('requests-top-endpoints-subtitle').text()).toBe(
        `The ${TOP_ENDPOINTS_LIMIT} endpoints with the most requests, with the other endpoints grouped below.`,
      );
    });

    it('shows the endpoints in the order the API sends them, and "Other endpoints" at the bottom', () => {
      expect(findRows().wrappers.map((row) => cellsOf(row)[0])).toEqual([
        'GET /api/:version/projects/:id/repository/files/:file_path',
        'GET /:namespace/:project.git/info/refs',
        '/:namespace/:project/-/merge_requests',
        'Other endpoints',
      ]);
    });

    it('shows the source of each endpoint', () => {
      expect(findRows().wrappers.map((row) => cellsOf(row)[1])).toEqual(['API', 'Git', 'Web', '']);
    });

    it('formats the requests with a compact number', () => {
      expect(findRows().wrappers.map((row) => cellsOf(row)[2])).toEqual([
        '7.3M',
        '3.6M',
        '1.3M',
        '20M',
      ]);
    });

    it('shows the warning only for the endpoints that would be blocked', () => {
      const findWarning = (row) => row.find('[data-testid="requests-top-endpoints-would-block"]');

      expect(cellsOf(findRows().at(0))[3]).toBe('120K');
      expect(findWarning(findRows().at(0)).exists()).toBe(true);
      expect(cellsOf(findRows().at(1))[3]).toBe('0');
      expect(findWarning(findRows().at(1)).exists()).toBe(false);
    });
  });

  describe('while loading', () => {
    beforeEach(() => {
      createComponent({ loading: true, endpoints: [], endpointGroups: [] });
    });

    it('shows 6 skeleton rows instead of the table', () => {
      const skeleton = wrapper.findByTestId('requests-top-endpoints-skeleton');

      expect(skeleton.findAll('tbody tr')).toHaveLength(6);
      expect(wrapper.findByTestId('requests-top-endpoints-table').exists()).toBe(false);
    });
  });

  describe('when the usage fails to load', () => {
    beforeEach(() => {
      createComponent({ error: true, endpoints: [], endpointGroups: [] });
    });

    it('shows the error instead of the table', () => {
      expect(wrapper.findByTestId('requests-top-endpoints-error').text()).toBe(
        'Top endpoints could not be loaded. Refresh the page to try again.',
      );
      expect(findTable().exists()).toBe(false);
    });
  });

  describe('without endpoints', () => {
    beforeEach(() => {
      createComponent({ endpoints: [], endpointGroups: [] });
    });

    it('shows the empty state instead of the table', () => {
      expect(wrapper.findByTestId('requests-top-endpoints-empty').text()).toBe(
        `No requests in the last ${PERIOD_DAYS} days.`,
      );
      expect(findTable().exists()).toBe(false);
    });
  });
});
