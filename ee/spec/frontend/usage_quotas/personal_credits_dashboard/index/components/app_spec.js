import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlSprintf } from '@gitlab/ui';
import PersonalCreditsDashboardApp from 'ee/usage_quotas/personal_credits_dashboard/index/components/app.vue';
import DailyCapCard from 'ee/usage_quotas/personal_credits_dashboard/index/components/daily_cap_card.vue';
import TotalUsageCard from 'ee/usage_quotas/personal_credits_dashboard/index/components/total_usage_card.vue';
import UsageStatisticsCards from 'ee/usage_quotas/personal_credits_dashboard/index/components/usage_statistics_cards.vue';
import billingPeriodUsageQuery from 'ee/usage_quotas/personal_credits_dashboard/index/graphql/get_billing_period_usage.query.graphql';
import userCreditsUsageQuery from 'ee/usage_quotas/personal_credits_dashboard/index/graphql/get_user_credits_usage.query.graphql';
import userDailyCapQuery from 'ee/usage_quotas/personal_credits_dashboard/index/graphql/get_user_daily_cap.query.graphql';
import userNonBillableUsageQuery from 'ee/usage_quotas/personal_credits_dashboard/index/graphql/get_user_non_billable_usage.query.graphql';
import CreditsConsumptionChart from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/index/components/credits_consumption_chart.vue';
import ProductsDropdownFilter from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/index/components/products_dropdown_filter.vue';
import {
  LAST_MONTH,
  THIS_MONTH,
  TODAY,
} from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/shared/components/constants';
import DateRangeFilter from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/shared/components/date_range_filter.vue';
import {
  buildBillingPeriodUsageResponse,
  buildCreditsUsageResponse,
  buildDailyCapResponse,
  buildNonBillableUsageResponse,
  mockBillingPeriodUsage,
  mockCreditsUsage,
  mockDailyCap,
  mockNonBillableUsage,
} from 'ee_jest/usage_quotas/personal_credits_dashboard/mock_data';
import createMockApollo from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { logError } from '~/lib/logger';
import { newDate } from '~/lib/utils/datetime/date_calculation_utility';
import { toISODateFormat } from '~/lib/utils/datetime/date_format_utility';
import { captureException } from '~/sentry/sentry_browser_wrapper';

jest.mock('~/lib/logger');
jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

describe('PersonalCreditsDashboardApp', () => {
  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;

  const namespacePath = 'my-group';
  const otherNamespacePath = 'my-other-group';
  const groups = [{ name: 'My group', path: namespacePath }];
  const multipleGroups = [...groups, { name: 'My other group', path: otherNamespacePath }];
  const pending = () => new Promise(() => {});

  let billingPeriodHandler;
  let creditsUsageHandler;
  let nonBillableUsageHandler;
  let dailyCapHandler;

  // The non-billable query is called twice: once with only the namespace path for the
  // billing-period card, and once with the filters for the range-scoped cards and chart.
  // Empty by default so the billable-only expectations below stay exact.
  const createComponent = ({
    billingPeriod,
    creditsUsage,
    nonBillableUsage,
    dailyCap,
    provide,
  } = {}) => {
    billingPeriodHandler = jest.fn(
      billingPeriod ?? (() => Promise.resolve(buildBillingPeriodUsageResponse())),
    );
    creditsUsageHandler = jest.fn(
      creditsUsage ?? (() => Promise.resolve(buildCreditsUsageResponse())),
    );
    nonBillableUsageHandler = jest.fn(
      nonBillableUsage ?? (() => Promise.resolve(buildNonBillableUsageResponse([]))),
    );
    dailyCapHandler = jest.fn(dailyCap ?? (() => Promise.resolve(buildDailyCapResponse())));

    const apolloProvider = createMockApollo([
      [billingPeriodUsageQuery, billingPeriodHandler],
      [userCreditsUsageQuery, creditsUsageHandler],
      [userNonBillableUsageQuery, nonBillableUsageHandler],
      [userDailyCapQuery, dailyCapHandler],
    ]);

    wrapper = shallowMountExtended(PersonalCreditsDashboardApp, {
      apolloProvider,
      provide: { groups, ...provide },
      stubs: { GlSprintf },
    });
  };

  const findLoadingIndicator = () => wrapper.findByTestId('skeleton-loader');
  const findErrorAlert = () => wrapper.findByTestId('error-alert');
  const findDisabledAlert = () => wrapper.findByTestId('usage-billing-disabled-alert');
  const findBlockedAlert = () => wrapper.findByTestId('blocked-usage-alert');
  const findOutdatedClientAlert = () => wrapper.findByTestId('outdated-client-alert');
  const findDashboard = () => wrapper.findByTestId('personal-credits-dashboard');
  const findTotalUsageCard = () => wrapper.findComponent(TotalUsageCard);
  const findDailyCapCard = () => wrapper.findComponent(DailyCapCard);
  const findCreditsConsumptionChart = () => wrapper.findComponent(CreditsConsumptionChart);
  const findDateRangeFilter = () => wrapper.findComponent(DateRangeFilter);
  const findProductsDropdownFilter = () => wrapper.findComponent(ProductsDropdownFilter);
  const findFilteredLoadingIndicator = () => wrapper.findByTestId('filtered-usage-skeleton-loader');
  const findFilteredErrorAlert = () => wrapper.findByTestId('filtered-usage-error-alert');
  const findUsageStatisticsCards = () => wrapper.findComponent(UsageStatisticsCards);
  const findGroupSelector = () => wrapper.findComponentByTestId('group-selector');
  const findGroupDescription = () => wrapper.findByTestId('group-description');

  describe('while the dashboard query is loading', () => {
    beforeEach(() => {
      createComponent({ billingPeriod: pending, creditsUsage: pending });
    });

    it('shows the loading indicator', () => {
      expect(findLoadingIndicator().exists()).toBe(true);
    });

    it('queries the current billing period with only the namespace path', () => {
      expect(billingPeriodHandler).toHaveBeenCalledTimes(1);
      expect(billingPeriodHandler).toHaveBeenCalledWith({ namespacePath });
    });

    it('queries the selected range with the namespace path and the default filters', () => {
      expect(creditsUsageHandler).toHaveBeenCalledTimes(1);
      expect(creditsUsageHandler).toHaveBeenCalledWith({
        namespacePath,
        startDate: THIS_MONTH.startDate,
        endDate: THIS_MONTH.endDate,
        flowTypes: [],
      });
    });

    it('does not render the dashboard, the total usage card, or the filters', () => {
      expect(findDashboard().exists()).toBe(false);
      expect(findTotalUsageCard().exists()).toBe(false);
      expect(findDateRangeFilter().exists()).toBe(false);
      expect(findProductsDropdownFilter().exists()).toBe(false);
    });
  });

  describe('while only the filter-scoped query is loading', () => {
    beforeEach(async () => {
      createComponent({ creditsUsage: pending });
      await waitForPromises();
    });

    it('renders the total usage card and the filters', () => {
      expect(findTotalUsageCard().props()).toMatchObject({
        creditsUsed: mockBillingPeriodUsage.creditsUsed,
        startDate: mockBillingPeriodUsage.startDate,
        endDate: mockBillingPeriodUsage.endDate,
      });
      expect(findDateRangeFilter().exists()).toBe(true);
      expect(findProductsDropdownFilter().exists()).toBe(true);
    });

    it('shows the filtered usage skeleton instead of the dashboard one', () => {
      expect(findFilteredLoadingIndicator().exists()).toBe(true);
      expect(findLoadingIndicator().exists()).toBe(false);
    });

    it('marks the products dropdown as loading', () => {
      expect(findProductsDropdownFilter().props('loading')).toBe(true);
    });
  });

  describe('when data loads successfully', () => {
    beforeEach(async () => {
      createComponent({
        creditsUsage: () => Promise.resolve(buildCreditsUsageResponse({ creditsUsed: 25 })),
      });
      await waitForPromises();
    });

    it('renders the dashboard container', () => {
      expect(findDashboard().exists()).toBe(true);
    });

    it('renders the total usage card with the billing-period values', () => {
      expect(findTotalUsageCard().props()).toMatchObject({
        creditsUsed: mockBillingPeriodUsage.creditsUsed,
        startDate: mockBillingPeriodUsage.startDate,
        endDate: mockBillingPeriodUsage.endDate,
      });
    });

    it('renders the usage statistics cards with the range-scoped values and peak day', () => {
      expect(findUsageStatisticsCards().props()).toMatchObject({
        totalCredits: 25,
        peakDayUsage: 3,
        peakDayDate: '2026-09-10',
      });
    });

    it('renders the credits consumption chart with the selected range and daily usage', () => {
      expect(findCreditsConsumptionChart().props()).toMatchObject({
        startDate: THIS_MONTH.startDate,
        endDate: THIS_MONTH.endDate,
        dailyUsage: mockCreditsUsage.dailyUsage,
        billableCredits: 25,
      });
    });

    it('does not show the loading, error, or disabled states', () => {
      expect(findLoadingIndicator().exists()).toBe(false);
      expect(findFilteredLoadingIndicator().exists()).toBe(false);
      expect(findErrorAlert().exists()).toBe(false);
      expect(findFilteredErrorAlert().exists()).toBe(false);
      expect(findDisabledAlert().exists()).toBe(false);
    });

    it('does not show the outdated client alert', () => {
      expect(findOutdatedClientAlert().exists()).toBe(false);
    });

    it('renders the date range and product filters', () => {
      expect(findDateRangeFilter().exists()).toBe(true);
      expect(findProductsDropdownFilter().exists()).toBe(true);
    });

    it('defaults the date range to the current month', () => {
      expect(findDateRangeFilter().props('value')).toEqual(THIS_MONTH);
    });

    // Jest pins the process to GMT (jest.config.base.js), so this locks the
    // derivation rather than reproducing the drift a local start-of-day causes
    // at negative UTC offsets.
    it('caps the custom range at the current UTC date', () => {
      expect(findDateRangeFilter().props('customDateRangeMaxDate')).toEqual(
        newDate(toISODateFormat(TODAY, true)),
      );
    });

    it('builds the products dropdown from the fetched products', () => {
      expect(findProductsDropdownFilter().props('products')).toEqual([
        {
          text: 'GitLab Duo Agent Platform',
          options: [
            { value: 'chat', text: 'Chat' },
            { value: 'code_suggestions', text: 'Code Suggestions' },
          ],
        },
      ]);
    });
  });

  describe('daily average', () => {
    const findDailyAverage = () => findUsageStatisticsCards().props('dailyAverage');

    const selectRange = async (range) => {
      findDateRangeFilter().vm.$emit('input', range);
      await waitForPromises();
    };

    const daysElapsedThisMonth = TODAY.getUTCDate();

    it('divides the range total by the elapsed days of a range ending in the future', async () => {
      createComponent({
        creditsUsage: () => Promise.resolve(buildCreditsUsageResponse({ creditsUsed: 30 })),
      });
      await waitForPromises();

      expect(findDailyAverage()).toBe(30 / daysElapsedThisMonth);
    });

    it('divides the range total by every day of a fully elapsed range', async () => {
      createComponent({
        creditsUsage: () => Promise.resolve(buildCreditsUsageResponse({ creditsUsed: 62 })),
      });
      await waitForPromises();
      await selectRange(LAST_MONTH);

      // LAST_MONTH spans a whole calendar month, so its end date is the length.
      const daysInLastMonth = newDate(LAST_MONTH.endDate).getDate();

      expect(findDailyAverage()).toBe(62 / daysInLastMonth);
    });

    describe('when no credits were used', () => {
      beforeEach(() => {
        createComponent({
          creditsUsage: () => Promise.resolve(buildCreditsUsageResponse({ creditsUsed: 0 })),
        });
      });

      it('is zero', async () => {
        await waitForPromises();

        expect(findDailyAverage()).toBe(0);
      });
    });

    describe('when creditsUsed is null', () => {
      beforeEach(() => {
        createComponent({
          creditsUsage: () => Promise.resolve(buildCreditsUsageResponse({ creditsUsed: null })),
        });
      });

      it('is zero', async () => {
        await waitForPromises();

        expect(findDailyAverage()).toBe(0);
      });
    });

    it('is zero for a range that has not started yet', async () => {
      createComponent({
        creditsUsage: () => Promise.resolve(buildCreditsUsageResponse({ creditsUsed: 10 })),
      });
      await waitForPromises();

      const nextYear = TODAY.getUTCFullYear() + 1;
      await selectRange({
        value: 'custom',
        startDate: `${nextYear}-01-01`,
        endDate: `${nextYear}-01-31`,
      });

      expect(findDailyAverage()).toBe(0);
    });
  });

  describe('non-billable usage', () => {
    // Only the displayed product's usage counts: 5 credits, with 1 on the 2nd and 4 on the 10th.
    const displayedNonBillableCredits = 5;

    describe('when the user has non-billable usage', () => {
      beforeEach(async () => {
        createComponent({
          creditsUsage: () => Promise.resolve(buildCreditsUsageResponse({ creditsUsed: 25 })),
          nonBillableUsage: () => Promise.resolve(buildNonBillableUsageResponse()),
        });
        await waitForPromises();
      });

      it('queries the billing period and the selected range', () => {
        expect(nonBillableUsageHandler).toHaveBeenCalledTimes(2);
        expect(nonBillableUsageHandler).toHaveBeenCalledWith({ namespacePath });
        expect(nonBillableUsageHandler).toHaveBeenCalledWith({
          namespacePath,
          startDate: THIS_MONTH.startDate,
          endDate: THIS_MONTH.endDate,
          flowTypes: [],
        });
      });

      it('adds the displayed non-billable usage to the billing-period card', () => {
        expect(findTotalUsageCard().props('creditsUsed')).toBe(
          mockBillingPeriodUsage.creditsUsed + displayedNonBillableCredits,
        );
      });

      it('adds the displayed non-billable usage to the range-scoped cards', () => {
        expect(findUsageStatisticsCards().props()).toMatchObject({
          totalCredits: 25 + displayedNonBillableCredits,
          dailyAverage: (25 + displayedNonBillableCredits) / TODAY.getUTCDate(),
          // 3 billable + 4 non-billable on the 10th beats every other day.
          peakDayUsage: 7,
          peakDayDate: '2026-09-10',
        });
      });

      it('passes the billable total and the displayed non-billable usage to the chart', () => {
        expect(findCreditsConsumptionChart().props()).toMatchObject({
          billableCredits: 25,
          nonBillableUsage: [mockNonBillableUsage[0]],
        });
      });
    });

    describe('billing-period card independence from the filter-scoped query', () => {
      it('counts non-billable usage while the filter-scoped query is still loading', async () => {
        createComponent({
          creditsUsage: pending,
          nonBillableUsage: () => Promise.resolve(buildNonBillableUsageResponse()),
        });
        await waitForPromises();

        expect(findTotalUsageCard().props('creditsUsed')).toBe(
          mockBillingPeriodUsage.creditsUsed + displayedNonBillableCredits,
        );
      });

      describe('when the filter-scoped query fails', () => {
        beforeEach(() => {
          createComponent({
            creditsUsage: () => Promise.reject(new Error('failure')),
            nonBillableUsage: () => Promise.resolve(buildNonBillableUsageResponse()),
          });
        });

        it('counts non-billable usage', async () => {
          await waitForPromises();

          expect(findFilteredErrorAlert().exists()).toBe(true);
          expect(findTotalUsageCard().props('creditsUsed')).toBe(
            mockBillingPeriodUsage.creditsUsed + displayedNonBillableCredits,
          );
        });
      });
    });

    describe('when a filter changes', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();
        nonBillableUsageHandler.mockClear();
      });

      it('refetches only the range-scoped non-billable usage', async () => {
        findProductsDropdownFilter().vm.$emit('select', ['chat']);
        await waitForPromises();

        expect(nonBillableUsageHandler).toHaveBeenCalledTimes(1);
        expect(nonBillableUsageHandler).toHaveBeenCalledWith(
          expect.objectContaining({ flowTypes: ['chat'] }),
        );
      });
    });

    describe('when the non-billable query errors', () => {
      beforeEach(async () => {
        createComponent({
          creditsUsage: () => Promise.resolve(buildCreditsUsageResponse({ creditsUsed: 25 })),
          nonBillableUsage: () => Promise.reject(new Error('failure')),
        });
        await waitForPromises();
      });

      it('keeps the dashboard with billable usage only', () => {
        expect(findErrorAlert().exists()).toBe(false);
        expect(findFilteredErrorAlert().exists()).toBe(false);
        expect(findTotalUsageCard().props('creditsUsed')).toBe(mockBillingPeriodUsage.creditsUsed);
        expect(findUsageStatisticsCards().props('totalCredits')).toBe(25);
        expect(findCreditsConsumptionChart().props('nonBillableUsage')).toEqual([]);
      });

      it('logs the error and reports it to Sentry', () => {
        expect(logError).toHaveBeenCalled();
        expect(captureException).toHaveBeenCalled();
      });
    });

    describe('when the backend does not expose the field yet', () => {
      beforeEach(async () => {
        createComponent({
          nonBillableUsage: () => Promise.resolve(buildNonBillableUsageResponse(null)),
        });
        await waitForPromises();
      });

      it('treats the null field as no non-billable usage', () => {
        expect(findTotalUsageCard().props('creditsUsed')).toBe(mockBillingPeriodUsage.creditsUsed);
        expect(findCreditsConsumptionChart().props('nonBillableUsage')).toEqual([]);
      });
    });
  });

  describe('when a filter changes', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
      creditsUsageHandler.mockClear();
      billingPeriodHandler.mockClear();
    });

    describe('when the date range changes', () => {
      beforeEach(async () => {
        findDateRangeFilter().vm.$emit('input', LAST_MONTH);
        await waitForPromises();
      });

      it('refetches the filtered query', () => {
        expect(creditsUsageHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            startDate: LAST_MONTH.startDate,
            endDate: LAST_MONTH.endDate,
          }),
        );
      });
    });

    describe('when the product filter changes', () => {
      beforeEach(async () => {
        findProductsDropdownFilter().vm.$emit('select', ['chat']);
        await waitForPromises();
      });

      it('refetches the filtered query', () => {
        expect(creditsUsageHandler).toHaveBeenCalledWith(
          expect.objectContaining({ flowTypes: ['chat'] }),
        );
      });
    });

    it('does not refetch the billing-period query', async () => {
      findDateRangeFilter().vm.$emit('input', LAST_MONTH);
      await waitForPromises();

      expect(billingPeriodHandler).not.toHaveBeenCalled();
    });

    it('keeps the filters mounted and the total usage card intact while refetching', async () => {
      creditsUsageHandler.mockImplementation(pending);

      findDateRangeFilter().vm.$emit('input', LAST_MONTH);
      await waitForPromises();
      await nextTick();

      expect(findDateRangeFilter().exists()).toBe(true);
      expect(findProductsDropdownFilter().exists()).toBe(true);
      expect(findProductsDropdownFilter().props('loading')).toBe(true);
      expect(findTotalUsageCard().props()).toMatchObject({
        creditsUsed: mockBillingPeriodUsage.creditsUsed,
        startDate: mockBillingPeriodUsage.startDate,
        endDate: mockBillingPeriodUsage.endDate,
      });
      expect(findLoadingIndicator().exists()).toBe(false);
      expect(findFilteredLoadingIndicator().exists()).toBe(true);
    });
  });

  describe('group selection', () => {
    describe('with a single eligible group', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();
      });

      it('does not render the selector', () => {
        expect(findGroupSelector().exists()).toBe(false);
      });

      it('names the group in the description', () => {
        expect(findGroupDescription().text()).toBe(
          'Track your GitLab Credits usage for My group group.',
        );
      });
    });

    describe('with multiple eligible groups', () => {
      // Distinct per group, so the cards and the chart can be asserted to
      // follow the selection rather than just the refetch.
      const creditsUsedFor = (path) => (path === otherNamespacePath ? 7 : 25);

      beforeEach(async () => {
        createComponent({
          billingPeriod: ({ namespacePath: path }) =>
            Promise.resolve(buildBillingPeriodUsageResponse({ creditsUsed: creditsUsedFor(path) })),
          creditsUsage: ({ namespacePath: path }) =>
            Promise.resolve(buildCreditsUsageResponse({ creditsUsed: creditsUsedFor(path) })),
          dailyCap: ({ namespacePath: path }) =>
            Promise.resolve(
              buildDailyCapResponse({ ...mockDailyCap, creditsUsed: creditsUsedFor(path) }),
            ),
          provide: { groups: multipleGroups },
        });
        await waitForPromises();
        billingPeriodHandler.mockClear();
        creditsUsageHandler.mockClear();
        dailyCapHandler.mockClear();
      });

      it('renders the selector with all eligible groups and the default selection', () => {
        expect(findGroupSelector().props()).toMatchObject({
          items: [
            { value: namespacePath, text: 'My group' },
            { value: otherNamespacePath, text: 'My other group' },
          ],
          selected: namespacePath,
          toggleText: 'My group',
        });
      });

      describe('when another group is selected', () => {
        beforeEach(async () => {
          findGroupSelector().vm.$emit('select', otherNamespacePath);
          await waitForPromises();
        });

        it('refetches the billable and daily cap queries for the newly selected group', () => {
          expect(billingPeriodHandler).toHaveBeenCalledTimes(1);
          expect(billingPeriodHandler).toHaveBeenCalledWith({
            namespacePath: otherNamespacePath,
          });

          expect(creditsUsageHandler).toHaveBeenCalledTimes(1);
          expect(creditsUsageHandler).toHaveBeenCalledWith(
            expect.objectContaining({ namespacePath: otherNamespacePath }),
          );

          expect(dailyCapHandler).toHaveBeenCalledTimes(1);
          expect(dailyCapHandler).toHaveBeenCalledWith({ namespacePath: otherNamespacePath });
        });

        it('names the newly selected group in the description', () => {
          expect(findGroupDescription().text()).toBe(
            'Track your GitLab Credits usage for My other group group.',
          );
        });

        it('updates the cards and the chart with the new group usage', () => {
          expect(findTotalUsageCard().props('creditsUsed')).toBe(7);
          expect(findDailyCapCard().props('creditsUsed')).toBe(7);
          expect(findUsageStatisticsCards().props('totalCredits')).toBe(7);
          expect(findCreditsConsumptionChart().props('billableCredits')).toBe(7);
        });
      });

      describe('while the newly selected group daily cap is loading', () => {
        beforeEach(async () => {
          dailyCapHandler.mockImplementation(pending);
          findGroupSelector().vm.$emit('select', otherNamespacePath);
          await waitForPromises();
        });

        it('does not show the previous group daily cap', () => {
          expect(findTotalUsageCard().props('creditsUsed')).toBe(7);
          expect(findDailyCapCard().exists()).toBe(false);
        });
      });

      describe('when the newly selected group daily cap query errors', () => {
        beforeEach(async () => {
          dailyCapHandler.mockRejectedValue(new Error('failure'));
          findGroupSelector().vm.$emit('select', otherNamespacePath);
          await waitForPromises();
        });

        it('does not show the previous group daily cap', () => {
          expect(findTotalUsageCard().props('creditsUsed')).toBe(7);
          expect(findDailyCapCard().exists()).toBe(false);
        });
      });
    });

    describe('when only the previously selected group is blocked', () => {
      beforeEach(async () => {
        createComponent({
          billingPeriod: ({ namespacePath: path }) =>
            Promise.resolve(
              buildBillingPeriodUsageResponse({
                blockedStatus: {
                  __typename: 'GitlabSubscriptionUsageBlockedStatus',
                  blocked: path === namespacePath,
                  capType: path === namespacePath ? 'DAILY_FLAT_USER_CAP' : null,
                },
              }),
            ),
          provide: { groups: multipleGroups },
        });
        await waitForPromises();
      });

      it('shows the new group blocked status while its filtered usage is still loading', async () => {
        expect(findBlockedAlert().exists()).toBe(true);

        creditsUsageHandler.mockImplementation(pending);
        findGroupSelector().vm.$emit('select', otherNamespacePath);
        await waitForPromises();

        expect(findBlockedAlert().exists()).toBe(false);
      });
    });

    describe('when the selected group has no usage', () => {
      beforeEach(async () => {
        createComponent({
          billingPeriod: () => Promise.resolve(buildBillingPeriodUsageResponse({ creditsUsed: 0 })),
          creditsUsage: () =>
            Promise.resolve(buildCreditsUsageResponse({ creditsUsed: 0, dailyUsage: [] })),
        });
        await waitForPromises();
      });

      it('renders the dashboard with zeroed values instead of an error', () => {
        expect(findDashboard().exists()).toBe(true);
        expect(findErrorAlert().exists()).toBe(false);
        expect(findFilteredErrorAlert().exists()).toBe(false);
        expect(findTotalUsageCard().props('creditsUsed')).toBe(0);
        expect(findUsageStatisticsCards().props()).toMatchObject({
          totalCredits: 0,
          dailyAverage: 0,
          peakDayUsage: 0,
        });
      });
    });

    describe('when the user is not blocked', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();
      });

      it('does not render the blocked alert', () => {
        expect(findBlockedAlert().exists()).toBe(false);
      });
    });

    describe.each([
      ['FLAT_USER_CAP', 'You have reached your GitLab Credits limit for this group.'],
      ['USER_OVERRIDE_CAP', 'You have reached your GitLab Credits limit for this group.'],
      [
        'DAILY_FLAT_USER_CAP',
        'You have reached your daily GitLab Credits limit for this group. Your daily usage resets at 00:00 UTC.',
      ],
      [
        'DAILY_USER_OVERRIDE_CAP',
        'You have reached your daily GitLab Credits limit for this group. Your daily usage resets at 00:00 UTC.',
      ],
    ])('when the user is blocked with cap type %s', (capType, message) => {
      beforeEach(async () => {
        createComponent({
          billingPeriod: () =>
            Promise.resolve(
              buildBillingPeriodUsageResponse({
                blockedStatus: {
                  __typename: 'GitlabSubscriptionUsageBlockedStatus',
                  blocked: true,
                  capType,
                },
              }),
            ),
        });
        await waitForPromises();
      });

      it('renders the blocked alert with the matching message', () => {
        expect(findDashboard().exists()).toBe(true);
        expect(findBlockedAlert().text()).toBe(message);
      });
    });

    describe('when the user is blocked by a daily cap of 0', () => {
      beforeEach(async () => {
        createComponent({
          billingPeriod: () =>
            Promise.resolve(
              buildBillingPeriodUsageResponse({
                blockedStatus: {
                  __typename: 'GitlabSubscriptionUsageBlockedStatus',
                  blocked: true,
                  capType: 'DAILY_FLAT_USER_CAP',
                },
              }),
            ),
          dailyCap: () =>
            Promise.resolve(buildDailyCapResponse({ ...mockDailyCap, limit: 0, creditsUsed: 0 })),
        });
        await waitForPromises();
      });

      it('does not say the cap resets, because a cap of 0 blocks every day', () => {
        expect(findBlockedAlert().text()).toBe(
          'You have reached your GitLab Credits limit for this group.',
        );
      });
    });

    describe.each([
      ['still loading', pending],
      ['failed', () => Promise.reject(new Error('failure'))],
    ])('when the user is blocked by a daily cap whose query is %s', (_, dailyCap) => {
      beforeEach(async () => {
        createComponent({
          billingPeriod: () =>
            Promise.resolve(
              buildBillingPeriodUsageResponse({
                blockedStatus: {
                  __typename: 'GitlabSubscriptionUsageBlockedStatus',
                  blocked: true,
                  capType: 'DAILY_FLAT_USER_CAP',
                },
              }),
            ),
          dailyCap,
        });
        await waitForPromises();
      });

      it('shows the general message, because the cap might be 0', () => {
        expect(findBlockedAlert().text()).toBe(
          'You have reached your GitLab Credits limit for this group.',
        );
      });
    });
  });

  describe('daily cap', () => {
    describe('when a daily cap applies', () => {
      beforeEach(async () => {
        createComponent();
        await waitForPromises();
      });

      it('queries the daily cap with only the namespace path', () => {
        expect(dailyCapHandler).toHaveBeenCalledTimes(1);
        expect(dailyCapHandler).toHaveBeenCalledWith({ namespacePath });
      });

      it('renders the daily cap card with the cap and the credits used today', () => {
        expect(findDailyCapCard().props()).toEqual({
          creditsUsed: mockDailyCap.creditsUsed,
          limit: mockDailyCap.limit,
        });
      });

      describe('when a filter changes', () => {
        beforeEach(async () => {
          dailyCapHandler.mockClear();
          findDateRangeFilter().vm.$emit('input', LAST_MONTH);
          findProductsDropdownFilter().vm.$emit('select', ['chat']);
          await waitForPromises();
        });

        it('does not refetch the daily cap', () => {
          expect(dailyCapHandler).not.toHaveBeenCalled();
        });
      });
    });

    describe('while the daily cap query is loading', () => {
      beforeEach(async () => {
        createComponent({ dailyCap: pending });
        await waitForPromises();
      });

      it('renders the total usage card without the daily cap card', () => {
        expect(findTotalUsageCard().exists()).toBe(true);
        expect(findDailyCapCard().exists()).toBe(false);
      });
    });

    describe('when no daily cap applies', () => {
      beforeEach(async () => {
        createComponent({ dailyCap: () => Promise.resolve(buildDailyCapResponse(null)) });
        await waitForPromises();
      });

      it('renders the total usage card without the daily cap card', () => {
        expect(findTotalUsageCard().exists()).toBe(true);
        expect(findDailyCapCard().exists()).toBe(false);
      });
    });

    describe('when the daily cap query errors', () => {
      beforeEach(async () => {
        createComponent({ dailyCap: () => Promise.reject(new Error('failure')) });
        await waitForPromises();
      });

      it('renders the dashboard without the daily cap card or an error', () => {
        expect(findDashboard().exists()).toBe(true);
        expect(findTotalUsageCard().exists()).toBe(true);
        expect(findUsageStatisticsCards().exists()).toBe(true);
        expect(findDailyCapCard().exists()).toBe(false);
        expect(findErrorAlert().exists()).toBe(false);
        expect(findFilteredErrorAlert().exists()).toBe(false);
      });

      it('logs the error and reports it to Sentry', () => {
        expect(logError).toHaveBeenCalled();
        expect(captureException).toHaveBeenCalled();
      });
    });
  });

  describe('when the filter-scoped query errors', () => {
    beforeEach(async () => {
      createComponent({ creditsUsage: () => Promise.reject(new Error('failure')) });
      await waitForPromises();
    });

    it('shows the filtered usage error alert', () => {
      expect(findFilteredErrorAlert().exists()).toBe(true);
      expect(findErrorAlert().exists()).toBe(false);
    });

    it('keeps the total usage card and the filters visible', () => {
      expect(findDashboard().exists()).toBe(true);
      expect(findTotalUsageCard().exists()).toBe(true);
      expect(findDateRangeFilter().exists()).toBe(true);
      expect(findProductsDropdownFilter().exists()).toBe(true);
    });

    it('logs the error and reports it to Sentry', () => {
      expect(logError).toHaveBeenCalled();
      expect(captureException).toHaveBeenCalled();
    });

    it('clears the error once a filter change resolves', async () => {
      createComponent({
        creditsUsage: jest
          .fn()
          .mockRejectedValueOnce(new Error('failure'))
          .mockImplementation(() => Promise.resolve(buildCreditsUsageResponse())),
      });
      await waitForPromises();
      expect(findFilteredErrorAlert().exists()).toBe(true);

      findDateRangeFilter().vm.$emit('input', LAST_MONTH);
      await waitForPromises();

      expect(findFilteredErrorAlert().exists()).toBe(false);
    });
  });

  describe('when the dashboard query errors', () => {
    beforeEach(async () => {
      createComponent({ billingPeriod: () => Promise.reject(new Error('failure')) });
      await waitForPromises();
    });

    it('shows the error alert', () => {
      expect(findErrorAlert().exists()).toBe(true);
    });

    it('does not render the dashboard, the total usage card, or the filters', () => {
      expect(findDashboard().exists()).toBe(false);
      expect(findTotalUsageCard().exists()).toBe(false);
      expect(findDateRangeFilter().exists()).toBe(false);
      expect(findProductsDropdownFilter().exists()).toBe(false);
    });

    it('logs the error and reports it to Sentry', () => {
      expect(logError).toHaveBeenCalled();
      expect(captureException).toHaveBeenCalled();
    });

    it('clears the error once the query is refetched successfully', async () => {
      createComponent({
        billingPeriod: jest
          .fn()
          .mockRejectedValueOnce(new Error('failure'))
          .mockImplementation(() => Promise.resolve(buildBillingPeriodUsageResponse())),
      });
      await waitForPromises();
      expect(findErrorAlert().exists()).toBe(true);

      wrapper.vm.$apollo.queries.billingPeriodUsage.refetch();
      await waitForPromises();

      expect(findErrorAlert().exists()).toBe(false);
      expect(findDashboard().exists()).toBe(true);
    });
  });

  // `enabled` and `isOutdatedClient` describe the dashboard itself, so they are
  // read from the unfiltered query only. A filter selection must not be able to
  // toggle either alert.
  describe('when usage billing is disabled', () => {
    describe('according to the dashboard query', () => {
      beforeEach(async () => {
        createComponent({
          billingPeriod: () => Promise.resolve(buildBillingPeriodUsageResponse({ enabled: false })),
        });
        await waitForPromises();
      });

      it('shows the disabled alert', () => {
        expect(findDisabledAlert().exists()).toBe(true);
      });

      it('does not render the dashboard, the total usage card, or the filters', () => {
        expect(findDashboard().exists()).toBe(false);
        expect(findTotalUsageCard().exists()).toBe(false);
        expect(findDateRangeFilter().exists()).toBe(false);
        expect(findProductsDropdownFilter().exists()).toBe(false);
      });
    });
  });

  describe('when the client is outdated', () => {
    describe('when the dashboard query says so', () => {
      beforeEach(() => {
        createComponent({
          billingPeriod: () =>
            Promise.resolve(buildBillingPeriodUsageResponse({ isOutdatedClient: true })),
        });
      });

      it('renders the outdated client alert', async () => {
        await waitForPromises();

        expect(findDashboard().exists()).toBe(true);
        expect(findOutdatedClientAlert().exists()).toBe(true);
      });
    });
  });

  // The filter-scoped query does not select the dashboard-level fields, so a
  // filter change must not disturb either alert.
  describe('dashboard alerts across a filter change', () => {
    it('keeps the outdated client alert visible', async () => {
      createComponent({
        billingPeriod: () =>
          Promise.resolve(buildBillingPeriodUsageResponse({ isOutdatedClient: true })),
      });
      await waitForPromises();
      expect(findOutdatedClientAlert().exists()).toBe(true);

      findDateRangeFilter().vm.$emit('input', LAST_MONTH);
      await waitForPromises();

      expect(findOutdatedClientAlert().exists()).toBe(true);
    });

    it('does not raise the disabled alert', async () => {
      createComponent();
      await waitForPromises();

      findDateRangeFilter().vm.$emit('input', LAST_MONTH);
      await waitForPromises();

      expect(findDisabledAlert().exists()).toBe(false);
      expect(findDashboard().exists()).toBe(true);
    });
  });
});
