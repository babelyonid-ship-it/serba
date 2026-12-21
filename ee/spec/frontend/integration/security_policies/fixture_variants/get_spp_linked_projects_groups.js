import { defineFixtureVariants } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/get_spp_linked_projects_groups.query.graphql.json';
import linked from 'test_fixtures/graphql/security_policies/integration/get_spp_linked_projects_groups_linked.query.graphql.json';
import policyScopes from 'test_fixtures/graphql/security_policies/integration/get_spp_linked_projects_groups_policy_scopes.query.graphql.json';
import policyScopesLinked from 'test_fixtures/graphql/security_policies/integration/get_spp_linked_projects_groups_policy_scopes_linked.query.graphql.json';

// BASE and LINKED pair with the projectSecurityPolicies BASE variant, the POLICY_SCOPES
// ones with its POLICY_SCOPES variant, so Apollo caches a single Project for the path.
// The LINKED ones are security policy projects linked to a project and a group, which is
// when a project's list shows each policy's scope.
export default defineFixtureVariants({
  query: 'getSppLinkedProjectsGroups',
  variants: {
    BASE: base,
    LINKED: linked,
    POLICY_SCOPES: policyScopes,
    POLICY_SCOPES_LINKED: policyScopesLinked,
  },
});
