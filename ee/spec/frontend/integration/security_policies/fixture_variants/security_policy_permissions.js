import { defineFixtureVariants, setFixtureErrors } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/by_request/security_policy_permissions_project.query.graphql.json';
import readOnly from 'test_fixtures/graphql/security_policies/integration/by_request/security_policy_permissions_project_read_only.query.graphql.json';

// Selects the owner or the read-only recording set, or a GraphQL error; `handlers.js` then picks
// the recording for the requested `fullPath`, so the group editor never gets the project's.
export default defineFixtureVariants({
  query: 'securityPolicyPermissions',
  variants: {
    BASE: base,
    READ_ONLY: readOnly,
    ERROR: setFixtureErrors(base, ['Something went wrong']),
  },
});
