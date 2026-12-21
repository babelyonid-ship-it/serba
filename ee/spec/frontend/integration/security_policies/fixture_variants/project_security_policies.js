import {
  defineFixtureVariants,
  setFixtureErrors,
  setFixtureItemsCount,
} from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/project_security_policies.query.graphql.json';
import policyScopes from 'test_fixtures/graphql/security_policies/integration/project_security_policies_policy_scopes.query.graphql.json';
import allPolicyTypes from 'test_fixtures/graphql/security_policies/integration/project_security_policies_all_policy_types.query.graphql.json';
import { FETCH_ERROR } from '../test_constants';

export default defineFixtureVariants({
  query: 'projectSecurityPolicies',
  variants: {
    BASE: base,
    EMPTY: setFixtureItemsCount({ fixture: base, lookupKey: 'securityPolicies', itemCount: 0 }),
    ERROR: setFixtureErrors(base, [FETCH_ERROR]),
    POLICY_SCOPES: policyScopes,
    ALL_POLICY_TYPES: allPolicyTypes,
  },
});
