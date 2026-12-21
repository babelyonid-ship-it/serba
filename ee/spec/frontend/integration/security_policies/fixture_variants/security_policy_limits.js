import {
  defineFixtureVariants,
  setFixtureData,
  setFixtureErrors,
} from '@gitlab/frontend-tests/integration';
import base from 'test_fixtures/graphql/security_policies/integration/security_policy_limits.query.graphql.json';

const SCAN_EXECUTION_PATH = 'namespace.securityPolicyLimits.scanExecution';

const withMaxActions = (maxActions) =>
  setFixtureData(base, { path: `${SCAN_EXECUTION_PATH}.maxActions` }, maxActions);

export default defineFixtureVariants({
  query: 'securityPolicyLimits',
  variants: {
    BASE: base,
    ONE_ACTION: withMaxActions(1),
    TWO_ACTIONS: withMaxActions(2),
    SCAN_EXECUTION_LIMIT_REACHED: setFixtureData(
      base,
      { path: `${SCAN_EXECUTION_PATH}.maxActiveReached` },
      true,
    ),
    GRAPHQL_ERROR: setFixtureErrors(base, ['Synthetic limits error']),
  },
});
