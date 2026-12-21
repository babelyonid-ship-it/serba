import {
  NAMESPACE_PERMISSION_CREATE_REPOSITORY,
  REPOSITORY_KIND_REMOTE,
  REPOSITORY_PERMISSION_DELETE_ARTIFACT,
  REPOSITORY_PERMISSION_DELETE_REPOSITORY_UPSTREAM,
  REPOSITORY_PERMISSION_UPDATE_REPOSITORY,
} from 'ee/packages_and_registries/artifact_registry/constants';

export const permissionAllows = (block, action) => block?.[action] === true;

export const canChangeSigningKeys = (namespacePermissions, { isRegistryReadOnly = false } = {}) =>
  !isRegistryReadOnly &&
  permissionAllows(namespacePermissions, NAMESPACE_PERMISSION_CREATE_REPOSITORY);

// Clearing the cache and removing an upstream are deletes, so they stay offered while a
// read-only registry still serves deletes; editing is a write and does not.
export const upstreamActions = (
  { kind, userPermissions },
  repositoryPermissions,
  { isRegistryReadOnly = false, isRegistryDeleteBlocked = false } = {},
) => ({
  clearCache:
    !isRegistryDeleteBlocked &&
    kind === REPOSITORY_KIND_REMOTE &&
    permissionAllows(userPermissions, REPOSITORY_PERMISSION_DELETE_ARTIFACT),
  edit:
    !isRegistryReadOnly &&
    permissionAllows(userPermissions, REPOSITORY_PERMISSION_UPDATE_REPOSITORY),
  remove:
    !isRegistryDeleteBlocked &&
    permissionAllows(repositoryPermissions, REPOSITORY_PERMISSION_DELETE_REPOSITORY_UPSTREAM),
});

export const upstreamHasActions = (upstreamRepository, repositoryPermissions, registryState) =>
  Object.values(upstreamActions(upstreamRepository, repositoryPermissions, registryState)).some(
    Boolean,
  );
