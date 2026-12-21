import { defineFixtureVariants } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/get_spp_linked_groups.query.graphql.json';
import policyScopes from 'test_fixtures/graphql/security_policies/integration/get_spp_linked_groups_policy_scopes.query.graphql.json';

// POLICY_SCOPES: the scoped group and its two subgroups, which the linked groups
// dropdown offers.
export default defineFixtureVariants({
  query: 'getSppLinkedGroups',
  variants: {
    BASE: base,
    POLICY_SCOPES: policyScopes,
  },
});
