import { defineFixtureVariants, setFixtureErrors } from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/create_policy_project_async.mutation.graphql.json';
import { SYNTHETIC_SAVE_ERROR } from '../test_constants';

// The resolver never fills the payload's `errors`: it only enqueues the worker, so the one
// failure it can answer with is a top-level error.
export default defineFixtureVariants({
  query: 'createPolicyProjectAsync',
  variants: {
    BASE: base,
    FORBIDDEN: setFixtureErrors(base, [SYNTHETIC_SAVE_ERROR]),
  },
});
