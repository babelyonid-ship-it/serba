import { defineFixtureVariants } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/policy_store/integration/get_namespace_policy_evaluations_count.query.graphql.json';
import denied from 'test_fixtures/graphql/policy_store/integration/variants/get_namespace_policy_evaluations_count_denied.query.graphql.json';

// DENIED is recorded as a Reporter of the group, so the page denies every read together.
export default defineFixtureVariants({
  query: 'getNamespacePolicyEvaluationsCount',
  variants: {
    BASE: base,
    DENIED: denied,
  },
});
