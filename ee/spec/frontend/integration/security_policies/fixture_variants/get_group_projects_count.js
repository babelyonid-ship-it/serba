import { defineFixtureVariants } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/get_group_projects_count.query.graphql.json';
import policyScopes from 'test_fixtures/graphql/security_policies/integration/get_group_projects_count_policy_scopes.query.graphql.json';

// POLICY_SCOPES pairs with the groupSecurityPolicies variant of the same name: both are
// recorded for one group, so Apollo caches a single Group for the mounted path.
export default defineFixtureVariants({
  query: 'getGroupProjectsCount',
  variants: {
    BASE: base,
    POLICY_SCOPES: policyScopes,
  },
});
