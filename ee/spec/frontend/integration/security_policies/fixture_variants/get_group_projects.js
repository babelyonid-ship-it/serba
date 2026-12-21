import { defineFixtureVariants } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/get_group_projects.query.graphql.json';
import policyScopes from 'test_fixtures/graphql/security_policies/integration/get_group_projects_policy_scopes.query.graphql.json';

// POLICY_SCOPES: the two projects of the scoped group, which a security policy project's
// scope dropdown offers.
export default defineFixtureVariants({
  query: 'getGroupProjects',
  variants: {
    BASE: base,
    POLICY_SCOPES: policyScopes,
  },
});
