import { join } from 'node:path';
import { HttpResponse } from 'msw';
import {
  getActiveVariant,
  loadFixturesMap,
  mapStaticOperationHandlers,
} from '@gitlab/frontend-tests/integration';
import projectPermissions from 'test_fixtures/graphql/security_policies/integration/by_request/security_policy_permissions_project.query.graphql.json';
import groupPermissions from 'test_fixtures/graphql/security_policies/integration/by_request/security_policy_permissions_group.query.graphql.json';
import projectReadOnlyPermissions from 'test_fixtures/graphql/security_policies/integration/by_request/security_policy_permissions_project_read_only.query.graphql.json';
import groupReadOnlyPermissions from 'test_fixtures/graphql/security_policies/integration/by_request/security_policy_permissions_group_read_only.query.graphql.json';
import policySchema from '../../../../app/validators/json_schemas/security_orchestration_policy.json';
import './fixture_variants/project_security_policies';
import './fixture_variants/group_security_policies';
import './fixture_variants/update_policy';
import './fixture_variants/get_file';
import './fixture_variants/security_policy_limits';
import './fixture_variants/get_group_projects';
import './fixture_variants/get_group_projects_count';
import './fixture_variants/get_spp_linked_groups';
import './fixture_variants/get_spp_linked_projects_groups';
import './fixture_variants/group_security_policy_details';
import './fixture_variants/project_security_policy_details';
import './fixture_variants/create_policy_project_async';
import './fixture_variants/link_security_policy_project';
import './fixture_variants/security_policy_project_unassign';
import securityPolicyPermissions from './fixture_variants/security_policy_permissions';
import { GROUP_PATH, PROJECT_PATH } from './test_constants';

const FIXTURES_PATH = join('tmp/tests/frontend/fixtures-ee/graphql/security_policies/integration/');
const fixtures = loadFixturesMap(FIXTURES_PATH);
const staticHandlers = mapStaticOperationHandlers(fixtures);

const PERMISSIONS_BY_PATH = {
  [PROJECT_PATH]: { owner: projectPermissions, readOnly: projectReadOnlyPermissions },
  [GROUP_PATH]: { owner: groupPermissions, readOnly: groupReadOnlyPermissions },
};

// Keyed on `fullPath` so the cached `Namespace` is always the requested one; a path with no
// recording gets no handler, so the harness reports it missing.
const permissionsFor = ({ variables }) => {
  const recordings = PERMISSIONS_BY_PATH[variables?.fullPath];
  if (!recordings) return null;

  const activeVariant = getActiveVariant(securityPolicyPermissions.query);
  if (activeVariant === securityPolicyPermissions.ERROR) return activeVariant;

  return activeVariant === securityPolicyPermissions.READ_ONLY
    ? recordings.readOnly
    : recordings.owner;
};

const OPERATION_HANDLERS = {
  ...staticHandlers,
  // Only the group page sends the namespace documents until the project page joins them:
  // https://gitlab.com/groups/gitlab-org/-/work_items/25088
  securityPolicies: staticHandlers.groupSecurityPolicies,
  securityPolicyDetails: staticHandlers.groupSecurityPolicyDetails,
  // The DAST profile queries name their operations in PascalCase, which the camelCased
  // keys `loadFixturesMap` derives from the fixture filenames cannot reach.
  DastSiteProfiles: () => fixtures.dastSiteProfiles,
  DastScannerProfiles: () => fixtures.dastScannerProfiles,
  securityPolicyPermissions: permissionsFor,
};

export function handleSecurityPolicyOperation({ operationName, variables }) {
  const response = OPERATION_HANDLERS[operationName]?.({ variables });

  if (!response) {
    return null;
  }

  return HttpResponse.json(response);
}

// YAML mode asks for the policy schema to drive validation and autocomplete.
// `getSinglePolicySchema` swallows a failed fetch, so without this the editor silently
// loses both rather than failing a spec. Served from the file the controller renders, so
// a spec asserting on the schema cannot drift from what the backend actually sends.
export const securityPolicyRestEndpoints = [
  {
    method: 'get',
    path: /\/-\/security\/policies\/schema$/,
    name: 'securityPolicySchema',
    response: policySchema,
  },
];
