import { createCache } from '~/lib/graphql';
import { creditCapsCacheConfig } from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/apollo_cache_config';
import getCreditCapsQuery from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/graphql/get_credit_caps.query.graphql';
import getSpendProfilesQuery from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/graphql/get_spend_profiles.query.graphql';
import getUserOverridesQuery from 'ee/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/graphql/get_user_overrides.query.graphql';
import {
  mockCreditCapsData,
  mockSpendProfilesData,
  mockUserOverridesData,
} from 'ee_jest/usage_quotas/wallet_agnostic_credits_dashboard/credit_caps/mock_data';

describe('creditCapsCacheConfig', () => {
  const variables = { namespacePath: 'my-group', organizationId: null };
  const userOverridesVariables = { ...variables, first: 20, after: null, last: null, before: null };

  it('merges budgetCaps fields from getCreditCaps and getSpendProfiles', () => {
    const cache = createCache(creditCapsCacheConfig);

    cache.writeQuery({ query: getCreditCapsQuery, variables, data: mockCreditCapsData.data });
    cache.writeQuery({ query: getSpendProfilesQuery, variables, data: mockSpendProfilesData.data });

    expect(cache.readQuery({ query: getCreditCapsQuery, variables })).toEqual(
      mockCreditCapsData.data,
    );
    expect(cache.readQuery({ query: getSpendProfilesQuery, variables })).toEqual(
      mockSpendProfilesData.data,
    );
  });

  it('merges budgetCaps fields from getSpendProfiles and getUserOverrides', () => {
    const cache = createCache(creditCapsCacheConfig);

    cache.writeQuery({ query: getSpendProfilesQuery, variables, data: mockSpendProfilesData.data });
    cache.writeQuery({
      query: getUserOverridesQuery,
      variables: userOverridesVariables,
      data: mockUserOverridesData.data,
    });

    expect(cache.readQuery({ query: getSpendProfilesQuery, variables })).toEqual(
      mockSpendProfilesData.data,
    );
    expect(
      cache.readQuery({ query: getUserOverridesQuery, variables: userOverridesVariables }),
    ).toEqual(mockUserOverridesData.data);
  });

  it('keeps spendProfiles after a writeQuery from upsertFlatCap', () => {
    const cache = createCache(creditCapsCacheConfig);

    cache.writeQuery({ query: getSpendProfilesQuery, variables, data: mockSpendProfilesData.data });
    cache.writeQuery({
      query: getCreditCapsQuery,
      variables,
      data: {
        subscriptionUsage: {
          __typename: 'GitlabSubscriptionUsage',
          budgetCaps: {
            __typename: 'GitlabSubscriptionBudgetCaps',
            flatUserCap: 999,
            flatUserCapEnabled: true,
            dailyCap: null,
            dailyCapEnabled: false,
          },
        },
      },
    });

    expect(cache.readQuery({ query: getSpendProfilesQuery, variables })).toEqual(
      mockSpendProfilesData.data,
    );
  });

  describe('when subscriptionUsage resolves to null', () => {
    it('keeps existing data', () => {
      const cache = createCache(creditCapsCacheConfig);

      cache.writeQuery({ query: getCreditCapsQuery, variables, data: mockCreditCapsData.data });
      cache.writeQuery({
        query: getSpendProfilesQuery,
        variables,
        data: { subscriptionUsage: null },
      });

      expect(cache.readQuery({ query: getCreditCapsQuery, variables })).toEqual(
        mockCreditCapsData.data,
      );
    });
  });
});
