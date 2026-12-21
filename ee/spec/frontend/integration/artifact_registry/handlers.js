import { join } from 'node:path';
import { HttpResponse } from 'msw';
import { loadFixturesMap, matchFixture } from 'ee_jest/integration/core/fixture_utils';
import { getActiveVariant } from 'ee_jest/integration/core/fixture_variant_schema';
import './fixture_variants/current_user_access';
import './fixture_variants/repositories';
import './fixture_variants/role_assignments';
import './fixture_variants/revoke_role';
import './fixture_variants/trial';

const FIXTURES_PATH = join(
  'tmp/tests/frontend/fixtures-ee/graphql/packages_and_registries/artifact_registry/integration/',
);
const fixtures = loadFixturesMap(FIXTURES_PATH);

const repositoryOf = (fixture) => fixture.data.organization.artifactCentralRepository;

export const mavenRepository = repositoryOf(fixtures.artifactMaven);
export const imageRepository = repositoryOf(fixtures.artifactImage);
export const missingArtifactRepository = repositoryOf(fixtures.artifactNotFound);
export const accessRepository = repositoryOf(fixtures.getArtifactRegistryRepositoryDetail);

const assigneesOf = (fixture) =>
  fixture.data.artifactCentralRoleAssignments.nodes.map(({ assignee }) => assignee);

export const [currentMember, viewerMember] = assigneesOf(
  fixtures.getArtifactRegistryRepositoryRoleAssignments,
);
export const [pagedMember] = assigneesOf(fixtures.roleAssignmentsSecondPage);
export const [candidateUser] = repositoryOf(
  fixtures.getArtifactRegistryRepositoryAssignableUsers,
).assignableUsers.nodes.map(({ user }) => user);

const byRepositoryName = (entries) =>
  entries.map((fixture) => ({
    matches: ({ name }) => name === repositoryOf(fixture).name,
    fixture,
  }));

const ARTIFACT_TABLE = byRepositoryName([
  fixtures.artifactMaven,
  fixtures.artifactImage,
  fixtures.artifactNotFound,
]);
const VERSIONS_TABLE = byRepositoryName([fixtures.artifactVersionsMaven]);
const MANIFESTS_TABLE = byRepositoryName([fixtures.artifactManifestsImage]);

let rpmSigningKeyCreated = false;
let rpmSigningKeyDefaultSet = false;
let rpmSigningKeyDeleted = false;
let debianSigningKeyCreated = false;
let debianSigningKeyDefaultSet = false;
let debianSigningKeyDeleted = false;
let canCreateRepositories = true;
let roleAssignmentsAfterChange = null;
let trialStarted = false;

export const resetArtifactRegistryState = () => {
  rpmSigningKeyCreated = false;
  rpmSigningKeyDefaultSet = false;
  rpmSigningKeyDeleted = false;
  debianSigningKeyCreated = false;
  debianSigningKeyDefaultSet = false;
  debianSigningKeyDeleted = false;
  canCreateRepositories = true;
  roleAssignmentsAfterChange = null;
  trialStarted = false;
};

export const denyCreatingRepositories = () => {
  canCreateRepositories = false;
};

const rpmSigningKeys = () => {
  if (rpmSigningKeyCreated) return fixtures.rpmSigningKeysAfterCreate;
  if (rpmSigningKeyDefaultSet) return fixtures.rpmSigningKeysAfterSetDefault;
  if (rpmSigningKeyDeleted) return fixtures.rpmSigningKeysAfterDelete;

  return fixtures.getArtifactRegistryRpmSigningKeys;
};

const debianSigningKeys = () => {
  if (debianSigningKeyCreated) return fixtures.debianSigningKeysAfterCreate;
  if (debianSigningKeyDefaultSet) return fixtures.debianSigningKeysAfterSetDefault;
  if (debianSigningKeyDeleted) return fixtures.debianSigningKeysAfterDelete;

  return fixtures.getArtifactRegistryDebianSigningKeys;
};

const OPERATION_HANDLERS = {
  getArtifactRegistry: () => fixtures.getArtifactRegistry,
  getArtifactRegistryTrial: () => {
    if (trialStarted) return fixtures.trialAfterStart;

    return getActiveVariant('getArtifactRegistryTrial') ?? fixtures.getArtifactRegistryTrial;
  },
  startArtifactRegistryTrial: () => {
    trialStarted = true;
    return fixtures.startArtifactRegistryTrial;
  },
  getArtifactRegistryRepositories: () =>
    getActiveVariant('getArtifactRegistryRepositories') ?? fixtures.getArtifactRegistryRepositories,
  getArtifactRegistryNamespaceStatistics: () => fixtures.getArtifactRegistryNamespaceStatistics,
  getArtifactRegistryPermissions: () =>
    canCreateRepositories
      ? fixtures.getArtifactRegistryPermissions
      : fixtures.getArtifactRegistryPermissionsReadOnly,
  getArtifactRegistrySuspension: () => fixtures.getArtifactRegistrySuspension,
  getArtifactRegistryRpmSigningKeys: rpmSigningKeys,
  createArtifactRegistryRpmSigningKey: () => {
    rpmSigningKeyCreated = true;
    return fixtures.createArtifactRegistryRpmSigningKey;
  },
  setDefaultArtifactRegistryRpmSigningKey: () => {
    rpmSigningKeyDefaultSet = true;
    return fixtures.setDefaultArtifactRegistryRpmSigningKey;
  },
  deleteArtifactRegistryRpmSigningKey: () => {
    rpmSigningKeyDeleted = true;
    return fixtures.deleteArtifactRegistryRpmSigningKey;
  },
  getArtifactRegistryDebianSigningKeys: debianSigningKeys,
  createArtifactRegistryDebianSigningKey: () => {
    debianSigningKeyCreated = true;
    return fixtures.createArtifactRegistryDebianSigningKey;
  },
  setDefaultArtifactRegistryDebianSigningKey: () => {
    debianSigningKeyDefaultSet = true;
    return fixtures.setDefaultArtifactRegistryDebianSigningKey;
  },
  deleteArtifactRegistryDebianSigningKey: () => {
    debianSigningKeyDeleted = true;
    return fixtures.deleteArtifactRegistryDebianSigningKey;
  },
  getArtifactRegistryRepositoryArtifact: (variables) =>
    matchFixture(variables, ARTIFACT_TABLE, 'getArtifactRegistryRepositoryArtifact').fixture,
  getArtifactRegistryArtifactVersions: (variables) =>
    matchFixture(variables, VERSIONS_TABLE, 'getArtifactRegistryArtifactVersions').fixture,
  getArtifactRegistryArtifactManifests: (variables) =>
    matchFixture(variables, MANIFESTS_TABLE, 'getArtifactRegistryArtifactManifests').fixture,
  getArtifactRegistryRepositoryDetail: () => fixtures.getArtifactRegistryRepositoryDetail,
  getArtifactRegistryRepositoryStatistics: () => fixtures.getArtifactRegistryRepositoryStatistics,
  getArtifactRegistryRepositoryPackages: () => fixtures.getArtifactRegistryRepositoryPackages,
  getArtifactRegistryRepositoryCurrentUserAccess: () =>
    getActiveVariant('getArtifactRegistryRepositoryCurrentUserAccess') ??
    fixtures.getArtifactRegistryRepositoryCurrentUserAccess,
  getArtifactRegistryRepositoryRoleAssignments: ({ after }) => {
    if (after) return fixtures.roleAssignmentsSecondPage;

    return (
      getActiveVariant('getArtifactRegistryRepositoryRoleAssignments') ??
      roleAssignmentsAfterChange ??
      fixtures.getArtifactRegistryRepositoryRoleAssignments
    );
  },
  getArtifactRegistryRepositoryAssignableUsers: () =>
    fixtures.getArtifactRegistryRepositoryAssignableUsers,
  revokeArtifactRegistryRepositoryRole: ({ input }) => {
    const variant = getActiveVariant('revokeArtifactRegistryRepositoryRole');
    if (variant) return variant;

    if (input.assigneeId === viewerMember.id) {
      roleAssignmentsAfterChange = fixtures.roleAssignmentsAfterRevoke;
    }
    return fixtures.revokeArtifactRegistryRepositoryRole;
  },
  grantArtifactRegistryRepositoryRole: () => fixtures.grantArtifactRegistryRepositoryRole,
  bulkGrantArtifactRegistryRepositoryRoles: () => {
    roleAssignmentsAfterChange = fixtures.roleAssignmentsAfterGrant;
    return fixtures.bulkGrantArtifactRegistryRepositoryRoles;
  },
};

export function handleArtifactRegistryOperation({ operationName, variables }) {
  const handler = OPERATION_HANDLERS[operationName];

  return handler ? HttpResponse.json(handler(variables)) : null;
}
