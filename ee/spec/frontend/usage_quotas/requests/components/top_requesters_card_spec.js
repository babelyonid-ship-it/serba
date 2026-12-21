import { GlCard, GlLink, GlTable } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import TopRequestersCard from 'ee/usage_quotas/requests/components/top_requesters_card.vue';
import {
  PERIOD_DAYS,
  REQUESTER_GROUPS,
  REQUESTER_TYPES,
  TOP_REQUESTERS_LIMIT,
  USER_TYPES,
} from 'ee/usage_quotas/requests/utils';

describe('TopRequestersCard', () => {
  let wrapper;

  const requesters = [
    {
      id: '2',
      name: 'ci-bot',
      webPath: '/ci-bot',
      requesterType: REQUESTER_TYPES.USER,
      userType: USER_TYPES.SERVICE_ACCOUNT,
      requestCount: 5200000,
      wouldBlockCount: 112000,
    },
    {
      id: '1',
      name: 'Maria Lopez',
      webPath: '/maria.lopez',
      requesterType: REQUESTER_TYPES.USER,
      userType: USER_TYPES.HUMAN,
      requestCount: 3100000,
      wouldBlockCount: 0,
    },
    {
      id: '3',
      name: 'registry-pull',
      webPath: '/groups/my-group/-/settings/repository#js-deploy-tokens',
      requesterType: REQUESTER_TYPES.DEPLOY_TOKEN,
      userType: null,
      requestCount: 2400000,
      wouldBlockCount: 86000,
    },
    {
      id: '4',
      name: 'group_bot',
      webPath: '/group_bot',
      requesterType: REQUESTER_TYPES.USER,
      userType: USER_TYPES.PROJECT_BOT,
      requestCount: 1100000,
      wouldBlockCount: 0,
    },
    {
      id: '5',
      name: 'security_policy_bot',
      webPath: '/security_policy_bot',
      requesterType: REQUESTER_TYPES.USER,
      userType: 'SECURITY_POLICY_BOT',
      requestCount: 640000,
      wouldBlockCount: 0,
    },
  ];

  const requesterGroups = [
    { group: REQUESTER_GROUPS.ANONYMOUS, requestCount: 2900000, wouldBlockCount: 0 },
    { group: REQUESTER_GROUPS.OTHER_MEMBERS, requestCount: 19460000, wouldBlockCount: 71000 },
    { group: REQUESTER_GROUPS.NON_MEMBERS, requestCount: 4900000, wouldBlockCount: 120000 },
  ];

  const createComponent = (props = {}) => {
    wrapper = mountExtended(TopRequestersCard, {
      propsData: { requesters, requesterGroups, ...props },
      stubs: { GlCard },
    });
  };

  const findTable = () => wrapper.findComponent(GlTable);
  const findRows = () => findTable().find('tbody').findAll('tr');
  const cellsOf = (row) => row.findAll('td').wrappers.map((cell) => cell.text());

  describe('with requesters', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows the title', () => {
      expect(wrapper.find('h3').text()).toBe('Top users and tokens');
    });

    it('shows what the table lists', () => {
      expect(wrapper.findByTestId('requests-top-requesters-subtitle').text()).toBe(
        `The ${TOP_REQUESTERS_LIMIT} users and tokens with the most requests, with the other requesters grouped below. Pipeline requests count under the user who started the pipeline.`,
      );
    });

    it('shows the named requesters in the order the API sends them, and the groups at the bottom', () => {
      expect(findRows()).toHaveLength(8);
      expect(findRows().wrappers.map((row) => cellsOf(row)[0])).toEqual([
        'ci-bot',
        'Maria Lopez',
        'registry-pull',
        'group_bot',
        'security_policy_bot',
        'Other members',
        'Non-members',
        'Anonymous',
      ]);
    });

    it('links users and tokens to their page, but not the grouped rows', () => {
      const links = findRows().wrappers.map((row) => row.findComponent(GlLink));

      expect(links[1].attributes('href')).toBe('/maria.lopez');
      expect(links[2].attributes('href')).toBe(
        '/groups/my-group/-/settings/repository#js-deploy-tokens',
      );
      expect(links.slice(5).map((link) => link.exists())).toEqual([false, false, false]);
    });

    it('shows the type of each requester', () => {
      expect(findRows().wrappers.map((row) => cellsOf(row)[1])).toEqual([
        'Service account',
        'User',
        'Deploy token',
        'Access token',
        'GitLab bot',
        '',
        '',
        '',
      ]);
    });

    it('formats the requests with a compact number', () => {
      expect(findRows().wrappers.map((row) => cellsOf(row)[2])).toEqual([
        '5.2M',
        '3.1M',
        '2.4M',
        '1.1M',
        '640K',
        '19.5M',
        '4.9M',
        '2.9M',
      ]);
    });

    it('shows the warning only for the requesters that would be blocked', () => {
      const findWarning = (row) => row.find('[data-testid="requests-top-requesters-would-block"]');

      expect(cellsOf(findRows().at(0))[3]).toBe('112K');
      expect(findWarning(findRows().at(0)).exists()).toBe(true);
      expect(cellsOf(findRows().at(1))[3]).toBe('0');
      expect(findWarning(findRows().at(1)).exists()).toBe(false);
    });
  });

  describe('while loading', () => {
    beforeEach(() => {
      createComponent({ loading: true, requesters: [], requesterGroups: [] });
    });

    it('shows 8 skeleton rows instead of the table', () => {
      const skeleton = wrapper.findByTestId('requests-top-requesters-skeleton');

      expect(skeleton.findAll('tbody tr')).toHaveLength(8);
      expect(wrapper.findByTestId('requests-top-requesters-table').exists()).toBe(false);
    });
  });

  describe('when the usage fails to load', () => {
    beforeEach(() => {
      createComponent({ error: true, requesters: [], requesterGroups: [] });
    });

    it('shows the error instead of the table', () => {
      expect(wrapper.findByTestId('requests-top-requesters-error').text()).toBe(
        'Top users and tokens could not be loaded. Refresh the page to try again.',
      );
      expect(findTable().exists()).toBe(false);
    });
  });

  describe('without requesters', () => {
    beforeEach(() => {
      createComponent({ requesters: [], requesterGroups: [] });
    });

    it('shows the empty state instead of the table', () => {
      expect(wrapper.findByTestId('requests-top-requesters-empty').text()).toBe(
        `No requests in the last ${PERIOD_DAYS} days.`,
      );
      expect(findTable().exists()).toBe(false);
    });
  });
});
