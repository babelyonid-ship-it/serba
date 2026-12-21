import { join } from 'node:path';
import { cloneDeep } from 'lodash-es';
import { loadFixturesMap } from 'ee_jest/integration/core/fixture_utils';
import { getActiveVariant } from 'ee_jest/integration/core/fixture_variant_schema';
import './fixture_variants/get_project_package_protection_rules';
import './fixture_variants/get_project_container_protection_repository_rules';
import './fixture_variants/get_project_container_protection_tag_rules';
import './fixture_variants/get_project_expiration_policy_enabled';
import './fixture_variants/get_project_expiration_policy';
import './fixture_variants/update_container_tags_expiration_policy';

const FIXTURES_PATH = join(
  'tmp/tests/frontend/fixtures-ee/graphql/packages_and_registries/settings/integration/',
);
const fixtures = loadFixturesMap(FIXTURES_PATH);

let state = {};

export function resetRegistrySettingsState() {
  state = {
    packageRules: { created: [], updated: new Map(), deleted: new Set() },
    containerRepoRules: { created: [], updated: new Map(), deleted: new Set() },
    containerTagRules: { created: [], updated: new Map(), deleted: new Set() },
  };
}

resetRegistrySettingsState();

function applyRuleMutations(fixture, connectionKey, bucket) {
  const response = cloneDeep(fixture);
  const connection = response.data.project[connectionKey];

  connection.nodes = [
    ...connection.nodes
      .filter(({ id }) => !bucket.deleted.has(id))
      .map((node) =>
        bucket.updated.has(node.id) ? { ...node, ...bucket.updated.get(node.id) } : node,
      ),
    ...bucket.created,
  ];

  return response;
}

const OPERATION_HANDLERS = {
  getProjectPackageProtectionRules: () =>
    applyRuleMutations(
      getActiveVariant('getProjectPackageProtectionRules') ??
        fixtures.getProjectPackageProtectionRules,
      'packagesProtectionRules',
      state.packageRules,
    ),

  createPackagesProtectionRule: ({ variables: { input } }) => {
    const response = cloneDeep(fixtures.createPackagesProtectionRule);
    const rule = {
      ...response.data.createPackagesProtectionRule.packageProtectionRule,
      packageNamePattern: input.packageNamePattern,
      packageType: input.packageType,
      minimumAccessLevelForPush: input.minimumAccessLevelForPush ?? null,
      minimumAccessLevelForDelete: input.minimumAccessLevelForDelete ?? null,
    };
    response.data.createPackagesProtectionRule.packageProtectionRule = rule;
    state.packageRules.created.push(rule);
    return response;
  },

  updatePackagesProtectionRule: ({ variables: { input } }) => {
    const response = cloneDeep(fixtures.updatePackagesProtectionRule);
    const patch = {
      ...(input.packageNamePattern !== undefined && {
        packageNamePattern: input.packageNamePattern,
      }),
      ...(input.packageType !== undefined && { packageType: input.packageType }),
      ...(input.minimumAccessLevelForPush !== undefined && {
        minimumAccessLevelForPush: input.minimumAccessLevelForPush,
      }),
      ...(input.minimumAccessLevelForDelete !== undefined && {
        minimumAccessLevelForDelete: input.minimumAccessLevelForDelete,
      }),
    };
    state.packageRules.updated.set(input.id, patch);
    response.data.updatePackagesProtectionRule.packageProtectionRule = {
      ...response.data.updatePackagesProtectionRule.packageProtectionRule,
      id: input.id,
      ...patch,
    };
    return response;
  },

  deletePackagesProtectionRule: ({ variables: { input } }) => {
    state.packageRules.deleted.add(input.id);
    return fixtures.deletePackagesProtectionRule;
  },

  getProjectPackagesCleanupPolicy: () => fixtures.getProjectPackagesCleanupPolicy,

  getProjectContainerProtectionRepositoryRules: () =>
    applyRuleMutations(
      getActiveVariant('getProjectContainerProtectionRepositoryRules') ??
        fixtures.getProjectContainerProtectionRepositoryRules,
      'containerProtectionRepositoryRules',
      state.containerRepoRules,
    ),

  createContainerProtectionRepositoryRule: ({ variables: { input } }) => {
    const response = cloneDeep(fixtures.createContainerProtectionRepositoryRule);
    const rule = {
      ...response.data.createContainerProtectionRepositoryRule.containerProtectionRepositoryRule,
      repositoryPathPattern: input.repositoryPathPattern,
      minimumAccessLevelForPush: input.minimumAccessLevelForPush ?? null,
      minimumAccessLevelForDelete: input.minimumAccessLevelForDelete ?? null,
    };
    response.data.createContainerProtectionRepositoryRule.containerProtectionRepositoryRule = rule;
    state.containerRepoRules.created.push(rule);
    return response;
  },

  updateContainerProtectionRepositoryRule: ({ variables: { input } }) => {
    const response = cloneDeep(fixtures.updateContainerProtectionRepositoryRule);
    const patch = {
      ...(input.repositoryPathPattern !== undefined && {
        repositoryPathPattern: input.repositoryPathPattern,
      }),
      ...(input.minimumAccessLevelForPush !== undefined && {
        minimumAccessLevelForPush: input.minimumAccessLevelForPush,
      }),
      ...(input.minimumAccessLevelForDelete !== undefined && {
        minimumAccessLevelForDelete: input.minimumAccessLevelForDelete,
      }),
    };
    state.containerRepoRules.updated.set(input.id, patch);
    response.data.updateContainerProtectionRepositoryRule.containerProtectionRepositoryRule = {
      ...response.data.updateContainerProtectionRepositoryRule.containerProtectionRepositoryRule,
      id: input.id,
      ...patch,
    };
    return response;
  },

  deleteContainerProtectionRepositoryRule: ({ variables: { input } }) => {
    state.containerRepoRules.deleted.add(input.id);
    return fixtures.deleteContainerProtectionRepositoryRule;
  },

  getProjectContainerProtectionTagRules: () =>
    applyRuleMutations(
      getActiveVariant('getProjectContainerProtectionTagRules') ??
        fixtures.getProjectContainerProtectionTagRules,
      'containerProtectionTagRules',
      state.containerTagRules,
    ),

  createContainerProtectionTagRule: ({ variables: { input } }) => {
    const response = cloneDeep(fixtures.createContainerProtectionTagRule);
    const rule = {
      ...response.data.createContainerProtectionTagRule.containerProtectionTagRule,
      tagNamePattern: input.tagNamePattern,
      minimumAccessLevelForPush: input.minimumAccessLevelForPush ?? null,
      minimumAccessLevelForDelete: input.minimumAccessLevelForDelete ?? null,
      immutable: false,
      userPermissions: { destroyContainerRegistryProtectionTagRule: true },
    };
    response.data.createContainerProtectionTagRule.containerProtectionTagRule = rule;
    state.containerTagRules.created.push(rule);
    return response;
  },

  updateContainerProtectionTagRule: ({ variables: { input } }) => {
    const response = cloneDeep(fixtures.updateContainerProtectionTagRule);
    const patch = {
      ...(input.tagNamePattern !== undefined && { tagNamePattern: input.tagNamePattern }),
      ...(input.minimumAccessLevelForPush !== undefined && {
        minimumAccessLevelForPush: input.minimumAccessLevelForPush,
      }),
      ...(input.minimumAccessLevelForDelete !== undefined && {
        minimumAccessLevelForDelete: input.minimumAccessLevelForDelete,
      }),
    };
    state.containerTagRules.updated.set(input.id, patch);
    response.data.updateContainerProtectionTagRule.containerProtectionTagRule = {
      ...response.data.updateContainerProtectionTagRule.containerProtectionTagRule,
      id: input.id,
      ...patch,
    };
    return response;
  },

  deleteContainerProtectionTagRule: ({ variables: { input } }) => {
    state.containerTagRules.deleted.add(input.id);
    return fixtures.deleteContainerProtectionTagRule;
  },

  getProjectExpirationPolicyEnabled: () =>
    getActiveVariant('getProjectExpirationPolicyEnabled') ??
    fixtures.getProjectExpirationPolicyEnabled,

  getProjectExpirationPolicy: () =>
    getActiveVariant('getProjectExpirationPolicy') ?? fixtures.getProjectExpirationPolicy,

  updateContainerTagsExpirationPolicy: () =>
    getActiveVariant('updateContainerTagsExpirationPolicy') ??
    fixtures.updateContainerTagsExpirationPolicy,
};

export function handlePackageRegistrySettingsOperation({ operationName, variables }) {
  const handler = OPERATION_HANDLERS[operationName];
  if (!handler) {
    return null;
  }

  return handler({ variables });
}

export const packageRegistrySettingsRestEndpoints = [];
