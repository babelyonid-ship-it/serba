import { defineFixtureVariants, setFixtureData } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/security_policy_project_unassign.mutation.graphql.json';
import { SYNTHETIC_SAVE_ERROR } from '../test_constants';

// The unassign service reports a rejected unlink in the payload's own `errors`.
export default defineFixtureVariants({
  query: 'securityPolicyProjectUnassign',
  variants: {
    BASE: base,
    ERROR: setFixtureData(base, 'errors', [SYNTHETIC_SAVE_ERROR]),
  },
});
