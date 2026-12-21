import { join } from 'node:path';
import {
  getActiveVariant,
  loadFixturesMap,
  mapStaticOperationHandlers,
} from '@gitlab/frontend-tests/integration';
import groupPolicy from 'test_fixtures/graphql/policy_store/integration/by_request/group_policy.query.graphql.json';
import groupInheritedPolicy from 'test_fixtures/graphql/policy_store/integration/by_request/group_inherited_policy.query.graphql.json';
import groupPolicyUpdate from 'test_fixtures/graphql/policy_store/integration/by_request/group_policy_update.mutation.graphql.json';
import organizationPolicy from 'test_fixtures/graphql/policy_store/integration/by_request/organization_policy.query.graphql.json';
import organizationPolicyUpdate from 'test_fixtures/graphql/policy_store/integration/by_request/organization_policy_update.mutation.graphql.json';
import projectPolicies from 'test_fixtures/graphql/policy_store/integration/by_request/project_policies.query.graphql.json';
import './fixture_variants/get_namespace_policy_evaluations_count';
import './fixture_variants/get_policy_evaluations_count';
import './fixture_variants/get_namespace_policy_store_policies';
import './fixture_variants/get_policy_store_namespace_permissions';
import './fixture_variants/get_policy_store_policies';
import { PROJECT_PATH } from './test_constants';

const FIXTURES_PATH = join('tmp/tests/frontend/fixtures-ee/graphql/policy_store/integration/');
const STATIC_HANDLERS = mapStaticOperationHandlers(loadFixturesMap(FIXTURES_PATH));

const recordedPolicyId = (recording, container) =>
  recording.data[container].policyStore.policies.nodes[0].id;

// Single-policy reads share the list document; a request with `ids` gets the recording of that
// policy, and an id with no recording gets no handler, so the harness reports it missing.
const byRequestedId =
  (operationName, container, recordings) =>
  ({ variables }) => {
    if (!variables?.ids) return STATIC_HANDLERS[operationName]();

    return (
      recordings.find((recording) =>
        variables.ids.includes(recordedPolicyId(recording, container)),
      ) ?? null
    );
  };

const namespacePoliciesByRequest = byRequestedId('getNamespacePolicyStorePolicies', 'namespace', [
  groupPolicy,
  groupInheritedPolicy,
]);

const OPERATION_HANDLERS = {
  ...STATIC_HANDLERS,
  // One document reads the group and the project list; a variant a spec sets serves both.
  getNamespacePolicyStorePolicies: ({ variables }) => {
    const variant = getActiveVariant('getNamespacePolicyStorePolicies');
    if (variant) return variant;
    if (!variables?.ids && variables?.fullPath === PROJECT_PATH) return projectPolicies;

    return namespacePoliciesByRequest({ variables });
  },
  getPolicyStorePolicies: byRequestedId('getPolicyStorePolicies', 'organization', [
    organizationPolicy,
  ]),
  // The payload normalizes into the cache, so each container gets the recording of its own policy.
  governPolicyUpdate: ({ variables }) => {
    if (variables?.groupPath) return groupPolicyUpdate;
    if (variables?.organizationId) return organizationPolicyUpdate;

    return null;
  },
};

export function handlePolicyStoreOperation({ operationName, variables }) {
  return OPERATION_HANDLERS[operationName]?.({ variables }) ?? null;
}
