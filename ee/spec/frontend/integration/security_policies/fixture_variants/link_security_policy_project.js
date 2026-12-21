import { defineFixtureVariants, setFixtureData } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/link_security_policy_project.mutation.graphql.json';
import { SYNTHETIC_SAVE_ERROR } from '../test_constants';

// The assign service reports a rejected link in the payload's own `errors`.
export default defineFixtureVariants({
  query: 'linkSecurityPolicyProject',
  variants: {
    BASE: base,
    ERROR: setFixtureData(base, 'errors', [SYNTHETIC_SAVE_ERROR]),
  },
});
