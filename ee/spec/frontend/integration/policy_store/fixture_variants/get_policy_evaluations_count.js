import { defineFixtureVariants } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/policy_store/integration/get_policy_evaluations_count.query.graphql.json';
import denied from 'test_fixtures/graphql/policy_store/integration/variants/get_policy_evaluations_count_denied.query.graphql.json';

// DENIED is recorded as an organization member who is not an owner.
export default defineFixtureVariants({
  query: 'getPolicyEvaluationsCount',
  variants: {
    BASE: base,
    DENIED: denied,
  },
});
