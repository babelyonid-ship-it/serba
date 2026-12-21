import { defineFixtureVariants, setFixtureItemsCount } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/policy_store/integration/get_namespace_policy_store_policies.query.graphql.json';
import denied from 'test_fixtures/graphql/policy_store/integration/variants/get_namespace_policy_store_policies_denied.query.graphql.json';

// Recorded on the group; EMPTY and DENIED serve the project list too, which reads the same
// document. DENIED is recorded as a Reporter of the group: `policies: null`, not an error.
export default defineFixtureVariants({
  query: 'getNamespacePolicyStorePolicies',
  variants: {
    BASE: base,
    EMPTY: setFixtureItemsCount({ fixture: base, lookupKey: 'policies', itemCount: 0 }),
    DENIED: denied,
  },
});
