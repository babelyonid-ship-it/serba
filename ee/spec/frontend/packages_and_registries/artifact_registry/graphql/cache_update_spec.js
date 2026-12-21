import { InMemoryCache } from '@apollo/client/core';
import gql from 'graphql-tag';
import { typePolicies as globalTypePolicies } from '~/lib/graphql';
import { typePolicies } from 'ee/packages_and_registries/artifact_registry/graphql/cache_config';
import {
  evictArtifactEntry,
  evictClearedRepositoryDetails,
  evictDebianSigningKeys,
  evictDeletedRepository,
  evictRepositoriesList,
  evictRpmSigningKeys,
  evictUpdatedRepositoryDetails,
  removeRevokedRoleAssignment,
  rereadRepositoryDetails,
  updateGrantedRoleAssignment,
  writeProbedRepositoryHealth,
} from 'ee/packages_and_registries/artifact_registry/graphql/utils/cache_update';
import getRepositoryDetailQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_detail.query.graphql';
import getRepositoryRoleAssignmentsQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_role_assignments.query.graphql';
import {
  ORGANIZATION_GID,
  REGISTRY_ID,
  REPOSITORY_ID,
  mockRepository,
  mockRoleAssignmentsTwoMembers,
} from '../mock_data';

// One repository normalizes under two unrelated typenames, so these assertions read the cache
// keys directly rather than through a query: which entry a write reaches is the whole point.
describe('Artifact registry cache updates', () => {
  const { name } = mockRepository;
  const OLD_DESCRIPTION = 'The description before the edit';

  let cache;

  const keyFor = (__typename) => cache.identify({ __typename, name });

  const listKey = () => keyFor('ArtifactCentralRepository');
  const detailKey = () => keyFor('ArtifactCentralRepositoryDetails');

  const organizationKey = () =>
    cache.identify({ __typename: 'Organization', id: ORGANIZATION_GID });

  // Both entries are referenced from ROOT_QUERY, as a real read leaves them. Seeding them
  // unreachable would let `cache.gc()` sweep both and the eviction would look broader than it
  // is.
  const seedBothEntries = () => {
    cache.restore({
      ROOT_QUERY: {
        __typename: 'Query',
        listed: { __ref: listKey() },
        detailed: { __ref: detailKey() },
      },
      [listKey()]: {
        __typename: 'ArtifactCentralRepository',
        name,
        description: OLD_DESCRIPTION,
      },
      [detailKey()]: {
        __typename: 'ArtifactCentralRepositoryDetails',
        name,
        description: OLD_DESCRIPTION,
      },
    });
  };

  const runUpdate = (errors = []) =>
    evictUpdatedRepositoryDetails(name)(cache, { data: { updateRepository: { errors } } });

  beforeEach(() => {
    cache = new InMemoryCache({
      typePolicies: { ...globalTypePolicies, ...typePolicies },
    });

    seedBothEntries();
  });

  const registryKey = () => cache.identify({ __typename: 'ArtifactCentral', id: REGISTRY_ID });

  const hasCachedRegistry = () =>
    Object.prototype.hasOwnProperty.call(
      cache.extract()[organizationKey()] ?? {},
      'artifactCentral',
    );

  const hasCachedStatistics = () =>
    Object.prototype.hasOwnProperty.call(cache.extract()[registryKey()] ?? {}, 'statistics');

  const seedOrganization = (fields) => {
    cache.restore({
      ROOT_QUERY: { __typename: 'Query', organization: { __ref: organizationKey() } },
      [organizationKey()]: {
        __typename: 'Organization',
        id: ORGANIZATION_GID,
        artifactCentral: { __ref: registryKey() },
        ...fields,
      },
      [registryKey()]: {
        __typename: 'ArtifactCentral',
        id: REGISTRY_ID,
        statistics: { __typename: 'ArtifactCentralNamespaceStatistics', repositoriesCount: '7' },
      },
    });
  };

  describe('evictArtifactEntry', () => {
    it('removes the target across sort orders without disturbing siblings or page cursors', () => {
      const query = gql`
        query versions($sort: String!) {
          versions(sort: $sort) {
            nodes {
              id
            }
            pageInfo {
              startCursor
              endCursor
            }
          }
        }
      `;
      const node = (id) => ({ __typename: 'ArtifactCentralVersion', id });
      const pageInfo = { __typename: 'PageInfo', startCursor: 'first', endCursor: 'last' };
      const sorts = ['ASC', 'DESC'];
      sorts.forEach((sort) =>
        cache.writeQuery({
          query,
          variables: { sort },
          data: {
            versions: {
              __typename: 'ArtifactCentralVersionConnection',
              nodes: [node('target'), node('sibling')],
              pageInfo,
            },
          },
        }),
      );

      evictArtifactEntry(cache, 'target', 'ArtifactCentralVersion');

      sorts.forEach((sort) => {
        expect(cache.readQuery({ query, variables: { sort } }).versions).toMatchObject({
          nodes: [node('sibling')],
          pageInfo,
        });
      });
    });
  });

  describe('evictRepositoriesList', () => {
    const UNFILTERED = 'artifactCentralRepositories({})';
    const FILTERED = 'artifactCentralRepositories({"kind":"REMOTE"})';

    const cachedVariants = () =>
      Object.keys(cache.extract()[organizationKey()] ?? {}).filter((field) =>
        field.startsWith('artifactCentralRepositories'),
      );

    const runCreate = (errors = []) =>
      evictRepositoriesList(ORGANIZATION_GID)(cache, {
        data: { createRepository: { errors } },
      });

    beforeEach(() => {
      seedOrganization({ [UNFILTERED]: { nodes: [] }, [FILTERED]: { nodes: [] } });
    });

    it('seeds both variants and the registry statistics, so the assertions below distinguish them', () => {
      expect(cachedVariants()).toEqual([UNFILTERED, FILTERED]);
      expect(hasCachedStatistics()).toBe(true);
    });

    it('drops every cached variant of the list field', () => {
      runCreate();

      expect(cachedVariants()).toEqual([]);
    });

    it('drops only the statistics off the registry, leaving the parent the create form still reads', () => {
      runCreate();

      expect(hasCachedStatistics()).toBe(false);
      expect(hasCachedRegistry()).toBe(true);
    });

    describe('when the create reported errors', () => {
      beforeEach(() => {
        runCreate(['Name has already been taken']);
      });

      it('leaves them alone', () => {
        expect(cachedVariants()).toEqual([UNFILTERED, FILTERED]);

        expect(hasCachedStatistics()).toBe(true);
      });
    });
  });

  describe('evictRpmSigningKeys', () => {
    const FIRST_PAGE = 'rpmSigningKeys({"first":10})';
    const SELECT_PAGE = 'rpmSigningKeys({"first":20})';
    const OTHER_ORGANIZATION_GID = 'gid://gitlab/Organizations::Organization/1013';

    const otherOrganizationKey = () =>
      cache.identify({ __typename: 'Organization', id: OTHER_ORGANIZATION_GID });

    const cachedKeyPages = () =>
      Object.keys(cache.extract()[registryKey()] ?? {}).filter((field) =>
        field.startsWith('rpmSigningKeys'),
      );

    const runCreate = (signingKey) =>
      evictRpmSigningKeys(cache, { data: { createSigningKey: { signingKey, errors: [] } } });

    beforeEach(() => {
      cache.restore({
        ROOT_QUERY: { __typename: 'Query', organization: { __ref: otherOrganizationKey() } },
        [otherOrganizationKey()]: {
          __typename: 'Organization',
          id: OTHER_ORGANIZATION_GID,
          artifactCentral: { __ref: registryKey() },
        },
        [registryKey()]: {
          __typename: 'ArtifactCentral',
          id: REGISTRY_ID,
          [FIRST_PAGE]: { nodes: [] },
          [SELECT_PAGE]: { nodes: [] },
        },
      });
    });

    it('seeds two pages of keys under another organization ID', () => {
      expect(cachedKeyPages()).toEqual([FIRST_PAGE, SELECT_PAGE]);
    });

    it('drops every cached page of keys, whatever the organization ID', () => {
      runCreate({ id: 'key-1', name: 'release-key' });

      expect(cachedKeyPages()).toEqual([]);
      expect(cache.extract()[registryKey()]).toBeDefined();
    });

    describe('when a repository entry shares the registry typename prefix', () => {
      beforeEach(() => {
        const seeded = cache.extract();

        cache.restore({
          ...seeded,
          ROOT_QUERY: { ...seeded.ROOT_QUERY, listed: { __ref: listKey() } },
          [listKey()]: {
            __typename: 'ArtifactCentralRepository',
            name,
            [FIRST_PAGE]: { nodes: [] },
          },
        });
        runCreate({ id: 'key-1', name: 'release-key' });
      });

      it('leaves the repository entry alone', () => {
        expect(cache.extract()[listKey()]).toHaveProperty([FIRST_PAGE]);
      });
    });

    describe('when the create returned no key', () => {
      beforeEach(() => {
        runCreate(null);
      });

      it('leaves them alone', () => {
        expect(cachedKeyPages()).toEqual([FIRST_PAGE, SELECT_PAGE]);
      });
    });

    describe.each`
      case                                 | data                                                                      | evicts
      ${'a key was set as the default'}    | ${{ setDefaultSigningKey: { signingKey: { id: 'key-1' }, errors: [] } }}  | ${true}
      ${'setting the default failed'}      | ${{ setDefaultSigningKey: { signingKey: null, errors: ['Not found.'] } }} | ${false}
      ${'a key was deleted'}               | ${{ deleteSigningKey: { deleted: true, errors: [] } }}                    | ${true}
      ${'the key to delete was not found'} | ${{ deleteSigningKey: { deleted: false, errors: [] } }}                   | ${true}
      ${'the delete was refused'}          | ${{ deleteSigningKey: { deleted: null, errors: ['Key in use.'] } }}       | ${false}
      ${'the delete returned no payload'}  | ${{ deleteSigningKey: null }}                                             | ${false}
    `('when $case', ({ data, evicts }) => {
      beforeEach(() => {
        evictRpmSigningKeys(cache, { data });
      });

      it(`drops the cached pages of keys: ${evicts}`, () => {
        expect(cachedKeyPages()).toEqual(evicts ? [] : [FIRST_PAGE, SELECT_PAGE]);
      });
    });
  });

  describe('evictDebianSigningKeys', () => {
    const DEBIAN_PAGE = 'debianSigningKeys({"first":10})';
    const RPM_PAGE = 'rpmSigningKeys({"first":10})';

    const cachedFields = () => Object.keys(cache.extract()[registryKey()] ?? {});

    const runCreate = (signingKey) =>
      evictDebianSigningKeys(cache, { data: { createSigningKey: { signingKey, errors: [] } } });

    beforeEach(() => {
      cache.restore({
        ROOT_QUERY: { __typename: 'Query', registry: { __ref: registryKey() } },
        [registryKey()]: {
          __typename: 'ArtifactCentral',
          id: REGISTRY_ID,
          [DEBIAN_PAGE]: { nodes: [] },
          [RPM_PAGE]: { nodes: [] },
        },
      });
    });

    it('drops the cached Debian keys and keeps the RPM keys', () => {
      runCreate({ id: 'key-1', name: 'apt-key' });

      expect(cachedFields()).not.toContain(DEBIAN_PAGE);
      expect(cachedFields()).toContain(RPM_PAGE);
    });

    describe('when the create returned no key', () => {
      beforeEach(() => {
        runCreate(null);
      });

      it('keeps the cached Debian keys', () => {
        expect(cachedFields()).toContain(DEBIAN_PAGE);
      });
    });
  });

  describe('evictDeletedRepository', () => {
    const runDelete = (errors = []) =>
      evictDeletedRepository(ORGANIZATION_GID, name)(cache, {
        data: { deleteRepository: { errors } },
      });

    beforeEach(() => {
      seedOrganization({ 'artifactCentralRepositories({})': { nodes: [] } });
    });

    it('drops only the statistics off the registry, so the header count is re-read', () => {
      runDelete();

      expect(hasCachedStatistics()).toBe(false);
      expect(hasCachedRegistry()).toBe(true);
    });

    describe('when the delete reported errors', () => {
      beforeEach(() => {
        runDelete(['Repository not found']);
      });

      it('leaves the statistics alone', () => {
        expect(hasCachedStatistics()).toBe(true);
      });
    });
  });

  describe('evictUpdatedRepositoryDetails', () => {
    it('seeds both entries, so the assertions below distinguish them', () => {
      expect(Object.keys(cache.extract())).toEqual(
        expect.arrayContaining([listKey(), detailKey()]),
      );
    });

    it('drops the detail entry an update cannot reach', () => {
      runUpdate();

      expect(cache.extract()[detailKey()]).toBeUndefined();
    });

    it('keeps the list entry, which the payload just rewrote', () => {
      runUpdate();

      expect(cache.extract()[listKey()]).toMatchObject({ description: OLD_DESCRIPTION });
    });

    describe('when the update reported errors', () => {
      beforeEach(() => {
        runUpdate(['Repository could not be updated']);
      });

      it('leaves both entries alone', () => {
        expect(cache.extract()[detailKey()]).toMatchObject({ description: OLD_DESCRIPTION });

        expect(cache.extract()[listKey()]).toMatchObject({ description: OLD_DESCRIPTION });
      });
    });
  });

  describe('evictClearedRepositoryDetails', () => {
    const runClear = (errors = []) =>
      evictClearedRepositoryDetails(name)(cache, { data: { clearRepositoryCache: { errors } } });

    it('drops the detail entry of the named repository', () => {
      runClear();

      expect(cache.extract()[detailKey()]).toBeUndefined();
    });

    it('leaves the list entry, which the clear does not touch', () => {
      runClear();

      expect(cache.extract()[listKey()]).toMatchObject({ description: OLD_DESCRIPTION });
    });

    describe('when the clear was refused', () => {
      beforeEach(() => {
        runClear(['Repository not found.']);
      });

      it('leaves the detail entry alone', () => {
        expect(cache.extract()[detailKey()]).toMatchObject({ description: OLD_DESCRIPTION });
      });
    });
  });

  describe('writeProbedRepositoryHealth', () => {
    const PROBED_AT = '2026-07-14T00:00:00Z';
    const REMOTE_URL = 'https://repo.example.com/maven2';
    const OTHER_NAME = 'another-repository';

    const storedSettings = {
      __typename: 'ArtifactCentralRemoteSettings',
      url: REMOTE_URL,
      cacheValidityHours: 48,
      lastHealthStatus: 'HEALTHY',
      lastHealthCheckedAt: '2026-07-12T00:00:00Z',
    };

    const otherKey = () =>
      cache.identify({ __typename: 'ArtifactCentralRepositoryDetails', name: OTHER_NAME });

    const seedSettings = (settings) =>
      cache.restore({
        ...cache.extract(),
        [detailKey()]: { ...cache.extract()[detailKey()], settings },
        [otherKey()]: {
          __typename: 'ArtifactCentralRepositoryDetails',
          name: OTHER_NAME,
          settings: storedSettings,
        },
      });

    const runProbe = (errors = [], probeName = name) =>
      writeProbedRepositoryHealth(probeName)(cache, {
        data: {
          testConnection: {
            lastHealthStatus: 'UNHEALTHY',
            lastHealthCheckedAt: PROBED_AT,
            errors,
          },
        },
      });

    beforeEach(() => {
      seedSettings(storedSettings);
    });

    it('writes the probed health into the settings and keeps the other fields', () => {
      runProbe();

      expect(cache.extract()[detailKey()].settings).toEqual({
        ...storedSettings,
        lastHealthStatus: 'UNHEALTHY',
        lastHealthCheckedAt: PROBED_AT,
      });
    });

    describe('when the probe reported errors', () => {
      it('leaves the cache unchanged', () => {
        const before = cache.extract();

        runProbe(['Repository not found.']);

        expect(cache.extract()).toEqual(before);
      });
    });

    it('does not touch the list entry or another repository’s details entry', () => {
      runProbe();

      expect(cache.extract()[listKey()]).toMatchObject({ description: OLD_DESCRIPTION });
      expect(cache.extract()[otherKey()].settings).toEqual(storedSettings);
    });

    describe('when the settings are null', () => {
      beforeEach(() => {
        seedSettings(null);
      });

      it('does nothing', () => {
        runProbe();

        expect(cache.extract()[detailKey()].settings).toBeNull();
      });
    });

    describe('when the details entry is missing', () => {
      it('does nothing', () => {
        const before = cache.extract();

        runProbe([], 'unknown-repository');

        expect(cache.extract()).toEqual(before);
      });
    });
  });

  describe('removeRevokedRoleAssignment', () => {
    const OTHER_REPOSITORY_ID = '01937b2e-0000-7000-8000-000000000499';
    const [{ assignee }] = mockRoleAssignmentsTwoMembers.nodes;

    // `roles` is a key argument of the connection, so this read is cached apart from the card's.
    const roleFilteredAssignmentsQuery = gql`
      query roleFilteredAssignments($resourceId: String!, $roles: [ArtifactCentralRole!]) {
        artifactCentralRoleAssignments(resourceIds: [$resourceId], roles: $roles) {
          nodes {
            role
            assignee {
              id
            }
          }
        }
      }
    `;
    const roleFilter = {
      resourceId: REPOSITORY_ID,
      roles: ['ARTIFACT_MANAGER', 'ARTIFACT_VIEWER'],
    };

    const assigneeIds = ({ artifactCentralRoleAssignments }) =>
      artifactCentralRoleAssignments.nodes.map((node) => node.assignee.id);

    const readAssigneeIds = (resourceId) =>
      assigneeIds(
        cache.readQuery({
          query: getRepositoryRoleAssignmentsQuery,
          variables: { resourceId, first: 100 },
        }),
      );

    const readRoleFilteredAssigneeIds = () =>
      assigneeIds(cache.readQuery({ query: roleFilteredAssignmentsQuery, variables: roleFilter }));

    const runRevoke = (errors = []) =>
      removeRevokedRoleAssignment({ assigneeId: assignee.id, resourceId: REPOSITORY_ID })(cache, {
        data: { revokeRole: { errors } },
      });

    beforeEach(() => {
      [REPOSITORY_ID, OTHER_REPOSITORY_ID].forEach((resourceId) =>
        cache.writeQuery({
          query: getRepositoryRoleAssignmentsQuery,
          variables: { resourceId, first: 100 },
          data: { artifactCentralRoleAssignments: mockRoleAssignmentsTwoMembers },
        }),
      );
    });

    it('drops only the assignment of the member from the connection of the repository', () => {
      runRevoke();

      expect(readAssigneeIds(REPOSITORY_ID)).toEqual(['gid://gitlab/User/902']);
    });

    it('drops the assignment from every cached variant of the connection of the repository', () => {
      cache.writeQuery({
        query: roleFilteredAssignmentsQuery,
        variables: roleFilter,
        data: { artifactCentralRoleAssignments: mockRoleAssignmentsTwoMembers },
      });

      runRevoke();

      expect(readAssigneeIds(REPOSITORY_ID)).toEqual(['gid://gitlab/User/902']);
      expect(readRoleFilteredAssigneeIds()).toEqual(['gid://gitlab/User/902']);
    });

    it('leaves the assignment the same member holds on another repository', () => {
      runRevoke();

      expect(readAssigneeIds(OTHER_REPOSITORY_ID)).toEqual([
        'gid://gitlab/User/901',
        'gid://gitlab/User/902',
      ]);
    });

    describe('when the revoke was refused', () => {
      beforeEach(() => {
        runRevoke(['Assignee not found.']);
      });

      it('leaves the connection alone', () => {
        expect(readAssigneeIds(REPOSITORY_ID)).toEqual([
          'gid://gitlab/User/901',
          'gid://gitlab/User/902',
        ]);
      });
    });
  });

  describe('updateGrantedRoleAssignment', () => {
    const OTHER_REPOSITORY_ID = '01937b2e-0000-7000-8000-000000000499';
    const [{ assignee }] = mockRoleAssignmentsTwoMembers.nodes;

    const roleFilteredAssignmentsQuery = gql`
      query roleFilteredAssignments($resourceId: String!, $roles: [ArtifactCentralRole!]) {
        artifactCentralRoleAssignments(resourceIds: [$resourceId], roles: $roles) {
          nodes {
            role
            assignee {
              id
            }
          }
        }
      }
    `;
    const roleFilter = {
      resourceId: REPOSITORY_ID,
      roles: ['ARTIFACT_MANAGER', 'ARTIFACT_VIEWER'],
    };

    const roles = ({ artifactCentralRoleAssignments }) =>
      artifactCentralRoleAssignments.nodes.map((node) => node.role);

    const readRoles = (resourceId) =>
      roles(
        cache.readQuery({
          query: getRepositoryRoleAssignmentsQuery,
          variables: { resourceId, first: 100 },
        }),
      );

    const readRoleFilteredRoles = () =>
      roles(cache.readQuery({ query: roleFilteredAssignmentsQuery, variables: roleFilter }));

    const runGrant = (errors = []) =>
      updateGrantedRoleAssignment({
        assigneeId: assignee.id,
        resourceId: REPOSITORY_ID,
        role: 'ARTIFACT_CONTRIBUTOR',
      })(cache, { data: { grantRole: { errors } } });

    beforeEach(() => {
      [REPOSITORY_ID, OTHER_REPOSITORY_ID].forEach((resourceId) =>
        cache.writeQuery({
          query: getRepositoryRoleAssignmentsQuery,
          variables: { resourceId, first: 100 },
          data: { artifactCentralRoleAssignments: mockRoleAssignmentsTwoMembers },
        }),
      );
    });

    it('sets the role of only the member in the connection of the repository', () => {
      runGrant();

      expect(readRoles(REPOSITORY_ID)).toEqual(['ARTIFACT_CONTRIBUTOR', 'ARTIFACT_VIEWER']);
    });

    it('sets the role in every cached variant of the connection of the repository', () => {
      cache.writeQuery({
        query: roleFilteredAssignmentsQuery,
        variables: roleFilter,
        data: { artifactCentralRoleAssignments: mockRoleAssignmentsTwoMembers },
      });

      runGrant();

      expect(readRoles(REPOSITORY_ID)).toEqual(['ARTIFACT_CONTRIBUTOR', 'ARTIFACT_VIEWER']);
      expect(readRoleFilteredRoles()).toEqual(['ARTIFACT_CONTRIBUTOR', 'ARTIFACT_VIEWER']);
    });

    it('leaves the role the same member holds on another repository', () => {
      runGrant();

      expect(readRoles(OTHER_REPOSITORY_ID)).toEqual(['ARTIFACT_MANAGER', 'ARTIFACT_VIEWER']);
    });

    describe('when the grant was refused', () => {
      beforeEach(() => {
        runGrant(['Not allowed.']);
      });

      it('leaves the connection alone', () => {
        expect(readRoles(REPOSITORY_ID)).toEqual(['ARTIFACT_MANAGER', 'ARTIFACT_VIEWER']);
      });
    });
  });
});

describe('rereadRepositoryDetails', () => {
  let client;
  let result;

  describe('when the re-read succeeds', () => {
    beforeEach(async () => {
      client = { refetchQueries: jest.fn().mockResolvedValue([]) };
      await rereadRepositoryDetails(client);
    });

    it('refetches the repository detail read', () => {
      expect(client.refetchQueries).toHaveBeenCalledWith({ include: [getRepositoryDetailQuery] });
    });
  });

  describe('when the re-read fails', () => {
    beforeEach(async () => {
      client = { refetchQueries: jest.fn().mockRejectedValue(new Error('read failed')) };
      result = await rereadRepositoryDetails(client);
    });

    it('resolves without an error, since the update went through', () => {
      expect(result).toBeUndefined();
    });
  });
});
