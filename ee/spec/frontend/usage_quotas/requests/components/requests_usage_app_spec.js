import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { useFakeDate } from 'helpers/fake_date';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import RequestsUsageApp from 'ee/usage_quotas/requests/components/requests_usage_app.vue';
import PeriodBanner from 'ee/usage_quotas/requests/components/period_banner.vue';
import RequestsPerDayChart from 'ee/usage_quotas/requests/components/requests_per_day_chart.vue';
import StatusCard from 'ee/usage_quotas/requests/components/status_card.vue';
import TopEndpointsCard from 'ee/usage_quotas/requests/components/top_endpoints_card.vue';
import TopRequestersCard from 'ee/usage_quotas/requests/components/top_requesters_card.vue';
import { createMockResolvers } from 'ee/usage_quotas/requests/graphql/mock_resolvers';
import { getMockRequestsUsage } from 'ee/usage_quotas/requests/mock_data';
import { TOP_ENDPOINTS_LIMIT, TOP_REQUESTERS_LIMIT } from 'ee/usage_quotas/requests/utils';

Vue.use(VueApollo);

describe('RequestsUsageApp', () => {
  useFakeDate(2026, 11, 2, 12);

  let wrapper;

  const createComponent = ({ getUsage = getMockRequestsUsage } = {}) => {
    wrapper = shallowMountExtended(RequestsUsageApp, {
      apolloProvider: createMockApollo([], createMockResolvers(getUsage)),
      provide: { fullPath: 'my-group' },
    });
  };

  const findPeriodBanner = () => wrapper.findComponent(PeriodBanner);
  const findStatusCard = () => wrapper.findComponent(StatusCard);
  const findRequestsPerDayChart = () => wrapper.findComponent(RequestsPerDayChart);
  const findTopRequestersCard = () => wrapper.findComponent(TopRequestersCard);
  const findTopEndpointsCard = () => wrapper.findComponent(TopEndpointsCard);

  describe('while loading', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows every block as loading', () => {
      expect(findPeriodBanner().props('loading')).toBe(true);
      expect(findStatusCard().props('loading')).toBe(true);
      expect(findRequestsPerDayChart().props('loading')).toBe(true);
      expect(findTopRequestersCard().props('loading')).toBe(true);
      expect(findTopEndpointsCard().props('loading')).toBe(true);
    });
  });

  describe('when loaded', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('passes the last update time to the period banner', () => {
      expect(findPeriodBanner().props()).toEqual({
        loading: false,
        updatedAt: '2026-12-02T11:55:00.000Z',
      });
    });

    it('shows the status of the requests', () => {
      expect(findStatusCard().props()).toEqual({
        loading: false,
        error: false,
        planName: 'Ultimate',
        requestCount: 39700000,
        wouldBlockCount: 389000,
        busiestMinute: { used: 10600, startedAt: '2026-11-22T14:32:10Z', limit: 10000 },
        busiestHour: { used: 238000, startedAt: '2026-11-22T14:17:23Z', limit: null },
      });
    });

    it('shows the requests of each day in the chart', () => {
      const { days } = findRequestsPerDayChart().props();

      expect(days).toHaveLength(14);
      expect(days[3]).toMatchObject({
        date: '2026-11-22',
        requestCount: 3600000,
        wouldBlockCount: 241000,
      });
    });

    it('shows the top requesters and the groups of everyone else', () => {
      expect(findTopRequestersCard().props()).toEqual({
        loading: false,
        error: false,
        requesters: getMockRequestsUsage().topRequesters.nodes,
        requesterGroups: getMockRequestsUsage().topRequesters.groups,
      });
    });

    it('shows the top endpoints and the other endpoints', () => {
      expect(findTopEndpointsCard().props()).toEqual({
        loading: false,
        error: false,
        endpoints: getMockRequestsUsage().topEndpoints.nodes,
        endpointGroups: getMockRequestsUsage().topEndpoints.groups,
      });
    });
  });

  describe('asking for the top requesters', () => {
    it('asks for as many named requesters as the card shows', async () => {
      const topRequesters = jest.fn((usage) => usage.topRequesters);

      wrapper = shallowMountExtended(RequestsUsageApp, {
        apolloProvider: createMockApollo([], {
          ...createMockResolvers(),
          RequestsUsage: { topRequesters },
        }),
        provide: { fullPath: 'my-group' },
      });
      await waitForPromises();

      expect(topRequesters).toHaveBeenCalledWith(
        expect.anything(),
        { first: TOP_REQUESTERS_LIMIT },
        expect.anything(),
        expect.anything(),
      );
    });
  });

  describe('asking for the top endpoints', () => {
    it('asks for as many endpoints as the card shows', async () => {
      const topEndpoints = jest.fn((usage) => usage.topEndpoints);

      wrapper = shallowMountExtended(RequestsUsageApp, {
        apolloProvider: createMockApollo([], {
          ...createMockResolvers(),
          RequestsUsage: { topEndpoints },
        }),
        provide: { fullPath: 'my-group' },
      });
      await waitForPromises();

      expect(topEndpoints).toHaveBeenCalledWith(
        expect.anything(),
        { first: TOP_ENDPOINTS_LIMIT },
        expect.anything(),
        expect.anything(),
      );
    });
  });

  describe('with a day outside the period', () => {
    beforeEach(async () => {
      createComponent({
        getUsage: () => {
          const usage = getMockRequestsUsage();
          return {
            ...usage,
            requestsPerDay: [
              { ...usage.requestsPerDay[0], date: '2026-11-18', requestCount: 5000000 },
              ...usage.requestsPerDay,
            ],
          };
        },
      });
      await waitForPromises();
    });

    it('leaves it out of the totals and the chart', () => {
      expect(findStatusCard().props('requestCount')).toBe(39700000);
      expect(findRequestsPerDayChart().props('days')).toHaveLength(14);
    });
  });

  describe('when the usage fails to load', () => {
    beforeEach(async () => {
      createComponent({
        getUsage: () => {
          throw new Error('Network error');
        },
      });
      await waitForPromises();
    });

    it('shows the error in every card, and the period without an update time', () => {
      expect(findStatusCard().props('error')).toBe(true);
      expect(findPeriodBanner().props()).toEqual({ loading: false, updatedAt: '' });
      expect(findRequestsPerDayChart().props('error')).toBe(true);
      expect(findTopRequestersCard().props('error')).toBe(true);
      expect(findTopEndpointsCard().props('error')).toBe(true);
    });
  });
});
