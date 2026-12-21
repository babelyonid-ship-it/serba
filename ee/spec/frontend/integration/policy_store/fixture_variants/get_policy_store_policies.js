import { defineFixtureVariants } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/policy_store/integration/get_policy_store_policies.query.graphql.json';
import denied from 'test_fixtures/graphql/policy_store/integration/variants/get_policy_store_policies_denied.query.graphql.json';

// DENIED is recorded as an organization member who is not an owner: `policies: null`.
export default defineFixtureVariants({
  query: 'getPolicyStorePolicies',
  variants: {
    BASE: base,
    DENIED: denied,
  },
});
