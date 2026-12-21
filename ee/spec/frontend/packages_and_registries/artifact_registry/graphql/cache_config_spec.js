import { InMemoryCache } from '@apollo/client/core';
import { typePolicies } from 'ee/packages_and_registries/artifact_registry/graphql/cache_config';
import getArtifactQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_artifact.query.graphql';
import getArtifactManifestsQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_artifact_manifests.query.graphql';
import getArtifactVersionsQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_artifact_versions.query.graphql';
import getManifestReferrersQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_manifest_referrers.query.graphql';
import getFilteredArtifactManifestsQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_filtered_artifact_manifests.query.graphql';
import getFilteredArtifactVersionsQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_filtered_artifact_versions.query.graphql';
import getVersionFilesQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_version_files.query.graphql';
import getRepositoriesQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repositories.query.graphql';
import getRepositoryImagesQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_images.query.graphql';
import getRepositoryPackagesQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_packages.query.graphql';
import getSearchedRepositoryPackagesQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_searched_repository_packages.query.graphql';
import getRepositoryQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository.query.graphql';
import getRepositoryRoleAssignmentsQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_role_assignments.query.graphql';
import getRepositoryUpstreamRepositoriesQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_upstream_repositories.query.graphql';
import getUpstreamRepositoryCandidatesQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_upstream_repository_candidates.query.graphql';
import { ARTIFACT_SORT_DEFAULT } from 'ee/packages_and_registries/artifact_registry/constants';
import {
  ARTIFACT_ID_FOR,
  FIRST_PAGE_END_CURSOR,
  MANIFEST_DIGEST,
  MANIFEST_ID,
  ORGANIZATION_GID,
  REPOSITORY_ID,
  SECOND_PAGE_START_CURSOR,
  mockArtifactRepository,
  mockFirstFilePage,
  mockFirstImagePage,
  mockFirstManifestPage,
  mockFirstVersionPage,
  mockManifestReferrer,
  mockManifestReferrers,
  mockMavenPackagePage,
  mockNpmPackagePage,
  mockPrefilledRepository,
  mockRepositoriesResponse,
  mockRepository,
  mockRepositoryArtifacts,
  mockRepositoryPage,
  mockRepositoryPermissions,
  mockRoleAssignmentsLastPage,
  mockRpmPackagePage,
  mockSearchedRpmPackagePage,
  mockSecondFilePage,
  mockSecondImagePage,
  mockSecondManifestPage,
  mockSecondVersionPage,
  mockUntouchedRepository,
  mockUpstreamRepositories,
  mockUpstreamRepositoryCandidatePages,
  mockUpstreamRepositoryCandidatesResponse,
  mockVersionDetails,
} from '../mock_data';

describe('Artifact registry cache config', () => {
  describe.each([
    {
      connection: 'images',
      document: getRepositoryImagesQuery,
      repository: (page) => ({ format: mockUntouchedRepository.format, images: page }),
      read: (repository) => repository.images,
      firstPage: mockFirstImagePage,
      secondPage: mockSecondImagePage,
    },
    {
      connection: 'packages',
      document: getRepositoryPackagesQuery,
      repository: (page) => ({ format: 'NPM', packages: page }),
      read: (repository) => repository.packages,
      firstPage: { ...mockMavenPackagePage, pageInfo: mockFirstImagePage.pageInfo },
      secondPage: { ...mockNpmPackagePage, pageInfo: mockSecondImagePage.pageInfo },
    },
    {
      connection: 'files',
      document: getVersionFilesQuery,
      variables: { artifactId: ARTIFACT_ID_FOR.MAVEN, versionId: mockVersionDetails().id },
      repository: (page) => ({
        format: 'MAVEN',
        kind: 'HOSTED',
        version: {
          __typename: 'ArtifactCentralVersionDetails',
          id: mockVersionDetails().id,
          files: page,
        },
      }),
      read: (repository) => repository.version.files,
      firstPage: mockFirstFilePage,
      secondPage: mockSecondFilePage,
    },
    {
      connection: 'referrers',
      document: getManifestReferrersQuery,
      variables: { artifactId: ARTIFACT_ID_FOR.DOCKER, digest: MANIFEST_DIGEST },
      repository: (page) => ({
        manifest: {
          __typename: 'ArtifactCentralManifestDetails',
          id: MANIFEST_ID,
          referrers: page,
        },
      }),
      read: (repository) => repository.manifest.referrers,
      firstPage: mockManifestReferrers([mockManifestReferrer({ marker: 'c' })], {
        hasNextPage: true,
        endCursor: FIRST_PAGE_END_CURSOR,
      }),
      secondPage: mockManifestReferrers([mockManifestReferrer({ marker: 'd' })], {
        hasPreviousPage: true,
        startCursor: SECOND_PAGE_START_CURSOR,
      }),
    },
  ])(
    'the $connection connection policy',
    ({ document, variables = {}, repository, read, firstPage, secondPage }) => {
      let cache;

      const { name } = mockUntouchedRepository;

      const variablesFor = (after) => ({
        organizationId: ORGANIZATION_GID,
        name,
        ...variables,
        first: 20,
        after,
      });

      const writePage = (page, after) =>
        cache.writeQuery({
          query: document,
          variables: variablesFor(after),
          data: {
            organization: {
              __typename: 'Organization',
              id: ORGANIZATION_GID,
              artifactCentralRepository: {
                __typename: 'ArtifactCentralRepositoryDetails',
                id: REPOSITORY_ID,
                name,
                ...repository(page),
              },
            },
          },
        });

      const readPage = (after) =>
        read(
          cache.readQuery({ query: document, variables: variablesFor(after) }).organization
            .artifactCentralRepository,
        );

      beforeEach(() => {
        cache = new InMemoryCache({ typePolicies });

        writePage(firstPage);
        writePage(secondPage, FIRST_PAGE_END_CURSOR);
      });

      it('holds every cursor under one entry the incoming page replaces, page info included', () => {
        expect(readPage().nodes).toEqual(secondPage.nodes);
        expect(readPage().pageInfo).toEqual(secondPage.pageInfo);
      });
    },
  );

  describe('the packages connection policy and the search', () => {
    let cache;

    const { name } = mockUntouchedRepository;

    const variablesFor = (filters) => ({
      organizationId: ORGANIZATION_GID,
      name,
      first: 20,
      ...filters,
    });

    const dataFor = (packages) => ({
      organization: {
        __typename: 'Organization',
        id: ORGANIZATION_GID,
        artifactCentralRepository: {
          __typename: 'ArtifactCentralRepositoryDetails',
          id: REPOSITORY_ID,
          name,
          format: 'RPM',
          packages,
        },
      },
    });

    const queryFor = (filters) =>
      filters?.search ? getSearchedRepositoryPackagesQuery : getRepositoryPackagesQuery;

    const writePage = (packages, filters) =>
      cache.writeQuery({
        query: queryFor(filters),
        variables: variablesFor(filters),
        data: dataFor(packages),
      });

    const readPage = (filters) =>
      cache.readQuery({ query: queryFor(filters), variables: variablesFor(filters) })?.organization
        .artifactCentralRepository.packages;

    beforeEach(() => {
      cache = new InMemoryCache({ typePolicies });
    });

    it('holds a searched page under its own entry, leaving the unsearched page in place', () => {
      writePage(mockRpmPackagePage);
      writePage(mockSearchedRpmPackagePage, { search: 'agent' });

      expect(readPage().nodes).toEqual(mockRpmPackagePage.nodes);
      expect(readPage({ search: 'agent' }).nodes).toEqual(mockSearchedRpmPackagePage.nodes);
    });

    it('reads no page for a search nothing has been written under', () => {
      writePage(mockRpmPackagePage);

      expect(readPage({ search: 'agent' })).toBeUndefined();
    });

    it('holds every cursor of one search under one entry the incoming page replaces', () => {
      writePage(mockRpmPackagePage, { search: 'payment' });
      writePage(mockSearchedRpmPackagePage, { search: 'payment', after: FIRST_PAGE_END_CURSOR });

      expect(readPage({ search: 'payment' }).nodes).toEqual(mockSearchedRpmPackagePage.nodes);
    });
  });

  describe.each([
    {
      connection: 'versions',
      artifactField: 'package',
      artifactTypename: 'ArtifactCentralMavenPackageDetails',
      document: getArtifactVersionsQuery,
      format: 'MAVEN',
      artifactId: ARTIFACT_ID_FOR.MAVEN,
      firstPage: mockFirstVersionPage,
      secondPage: mockSecondVersionPage,
    },
    {
      connection: 'versions',
      artifactField: 'package',
      artifactTypename: 'ArtifactCentralNpmPackageDetails',
      document: getArtifactVersionsQuery,
      format: 'NPM',
      artifactId: ARTIFACT_ID_FOR.NPM,
      firstPage: mockFirstVersionPage,
      secondPage: mockSecondVersionPage,
    },
    {
      connection: 'versions',
      artifactField: 'package',
      artifactTypename: 'ArtifactCentralDebianPackageDetails',
      document: getArtifactVersionsQuery,
      format: 'DEBIAN',
      artifactId: ARTIFACT_ID_FOR.DEBIAN,
      firstPage: mockFirstVersionPage,
      secondPage: mockSecondVersionPage,
    },
    {
      connection: 'versions',
      artifactField: 'package',
      artifactTypename: 'ArtifactCentralRpmPackageDetails',
      document: getArtifactVersionsQuery,
      format: 'RPM',
      artifactId: ARTIFACT_ID_FOR.RPM,
      firstPage: mockFirstVersionPage,
      secondPage: mockSecondVersionPage,
    },
    {
      connection: 'manifests',
      artifactField: 'image',
      artifactTypename: 'ArtifactCentralImage',
      document: getArtifactManifestsQuery,
      format: 'DOCKER',
      artifactId: ARTIFACT_ID_FOR.DOCKER,
      firstPage: mockFirstManifestPage,
      secondPage: mockSecondManifestPage,
    },
  ])(
    'the $connection connection policy on $artifactTypename',
    ({
      connection,
      artifactField,
      artifactTypename,
      document,
      format,
      artifactId,
      firstPage,
      secondPage,
    }) => {
      let cache;

      const { name } = mockUntouchedRepository;

      const variablesFor = (after, sort = ARTIFACT_SORT_DEFAULT) => ({
        organizationId: ORGANIZATION_GID,
        name,
        artifactId,
        sort,
        first: 20,
        after,
      });

      const dataFor = (page) => ({
        organization: {
          __typename: 'Organization',
          id: ORGANIZATION_GID,
          artifactCentralRepository: {
            __typename: 'ArtifactCentralRepositoryDetails',
            id: REPOSITORY_ID,
            name,
            format,
            [artifactField]: {
              __typename: artifactTypename,
              id: artifactId,
              [connection]: page,
            },
          },
        },
      });

      const writePage = (page, after, sort) =>
        cache.writeQuery({
          query: document,
          variables: variablesFor(after, sort),
          data: dataFor(page),
        });

      const readPage = (after, sort) =>
        cache.readQuery({ query: document, variables: variablesFor(after, sort) }).organization
          .artifactCentralRepository[artifactField][connection];

      beforeEach(() => {
        cache = new InMemoryCache({ typePolicies });

        writePage(firstPage);
        writePage(secondPage, FIRST_PAGE_END_CURSOR);
      });

      it('holds every cursor under one entry the incoming page replaces, page info included', () => {
        expect(readPage().nodes).toEqual(secondPage.nodes);
        expect(readPage().pageInfo).toEqual(secondPage.pageInfo);
      });

      // The sort is applied server-side, so each ordering is a distinct result rather than a
      // view of one cached list.
      it('holds a differently sorted page under its own entry', () => {
        writePage(firstPage, undefined, 'CREATED_AT_ASC');

        expect(readPage(undefined, 'CREATED_AT_ASC').nodes).toEqual(firstPage.nodes);
        expect(readPage().nodes).toEqual(secondPage.nodes);
      });
    },
  );

  describe('the repository key', () => {
    let cache;

    beforeEach(() => {
      cache = new InMemoryCache({ typePolicies });
    });

    it.each([
      ['ArtifactCentralRepository', 'ArtifactCentralRepository:{"name":"my-repository"}'],
      [
        'ArtifactCentralRepositoryDetails',
        'ArtifactCentralRepositoryDetails:{"name":"my-repository"}',
      ],
    ])('keys %s on its name, ignoring the Artifact Registry id', (__typename, expected) => {
      const key = cache.identify({
        __typename,
        id: '01a0b226-be19-7bd3-b65a-f842cc8194b7',
        name: 'my-repository',
      });

      expect(key).toBe(expected);
    });

    describe('when the Artifact Registry id comes back null', () => {
      let nodes;

      beforeEach(() => {
        const variables = { organizationId: ORGANIZATION_GID };
        const data = {
          organization: {
            __typename: 'Organization',
            id: ORGANIZATION_GID,
            artifactCentralRepositories: {
              ...mockRepositoryPage,
              nodes: [
                { ...mockRepository, id: null, name: 'maven-releases' },
                { ...mockRepository, id: null, name: 'npm-internal' },
              ],
            },
          },
        };
        cache.writeQuery({ query: getRepositoriesQuery, variables, data });
        ({ nodes } = cache.readQuery({
          query: getRepositoriesQuery,
          variables,
        }).organization.artifactCentralRepositories);
      });

      it('keeps a list distinct', () => {
        expect(nodes.map((node) => node.name)).toEqual(['maven-releases', 'npm-internal']);
      });
    });
  });

  describe('the upstream list policies', () => {
    let cache;

    const { name } = mockUntouchedRepository;

    const variables = { organizationId: ORGANIZATION_GID, name };

    const selected = mockUpstreamRepositories.map(
      ({
        upstreamRepository: {
          format,
          userPermissions: { __typename, updateRepository, deleteArtifact },
          ...summary
        },
        ...association
      }) => ({
        ...association,
        upstreamRepository: {
          ...summary,
          userPermissions: { __typename, updateRepository, deleteArtifact },
        },
      }),
    );

    const writeList = (upstreamRepositories) =>
      cache.writeQuery({
        query: getRepositoryUpstreamRepositoriesQuery,
        variables,
        data: {
          organization: {
            __typename: 'Organization',
            id: ORGANIZATION_GID,
            artifactCentralRepository: {
              __typename: 'ArtifactCentralRepositoryDetails',
              id: REPOSITORY_ID,
              name,
              kind: 'VIRTUAL',
              upstreamRepositories,
            },
          },
        },
      });

    const readList = () =>
      cache.readQuery({ query: getRepositoryUpstreamRepositoriesQuery, variables }).organization
        .artifactCentralRepository.upstreamRepositories;

    beforeEach(() => {
      cache = new InMemoryCache({ typePolicies });
    });

    it('leaves the summary unnormalized, embedded in its association', () => {
      writeList(selected);

      expect(cache.identify(selected[0].upstreamRepository)).toBeUndefined();
    });

    it('replaces the whole list on a re-read, without Apollo warning that data was lost', () => {
      writeList(selected);
      writeList(selected.slice(0, 1));

      expect(readList()).toEqual(selected.slice(0, 1));
    });
  });

  describe('the manifests connection policy and the referrer argument', () => {
    let cache;

    const { name } = mockUntouchedRepository;
    const artifactId = ARTIFACT_ID_FOR.DOCKER;

    const variablesFor = (includeReferrers) => ({
      organizationId: ORGANIZATION_GID,
      name,
      artifactId,
      sort: ARTIFACT_SORT_DEFAULT,
      includeReferrers,
      first: 20,
    });

    const dataFor = (page) => ({
      organization: {
        __typename: 'Organization',
        id: ORGANIZATION_GID,
        artifactCentralRepository: {
          __typename: 'ArtifactCentralRepositoryDetails',
          id: REPOSITORY_ID,
          name,
          format: 'DOCKER',
          image: {
            __typename: 'ArtifactCentralImage',
            id: artifactId,
            manifests: page,
          },
        },
      },
    });

    const writePage = (page, includeReferrers) =>
      cache.writeQuery({
        query: getArtifactManifestsQuery,
        variables: variablesFor(includeReferrers),
        data: dataFor(page),
      });

    const readPage = (includeReferrers) =>
      cache.readQuery({
        query: getArtifactManifestsQuery,
        variables: variablesFor(includeReferrers),
      })?.organization.artifactCentralRepository.image.manifests;

    beforeEach(() => {
      cache = new InMemoryCache({ typePolicies });
    });

    it('holds each referrer inclusion under its own entry', () => {
      writePage(mockFirstManifestPage, true);
      writePage(mockSecondManifestPage, false);

      expect(readPage(true).nodes).toEqual(mockFirstManifestPage.nodes);
      expect(readPage(false).nodes).toEqual(mockSecondManifestPage.nodes);
    });
  });

  describe('the manifests connection policy and the date filters', () => {
    let cache;

    const { name } = mockUntouchedRepository;
    const artifactId = ARTIFACT_ID_FOR.DOCKER;

    const variablesFor = (filters) => ({
      organizationId: ORGANIZATION_GID,
      name,
      artifactId,
      sort: ARTIFACT_SORT_DEFAULT,
      includeReferrers: true,
      first: 20,
      ...filters,
    });

    const dataFor = (page) => ({
      organization: {
        __typename: 'Organization',
        id: ORGANIZATION_GID,
        artifactCentralRepository: {
          __typename: 'ArtifactCentralRepositoryDetails',
          id: REPOSITORY_ID,
          name,
          format: 'DOCKER',
          image: { __typename: 'ArtifactCentralImage', id: artifactId, manifests: page },
        },
      },
    });

    const writePage = (page, filters) =>
      cache.writeQuery({
        query: getFilteredArtifactManifestsQuery,
        variables: variablesFor(filters),
        data: dataFor(page),
      });

    const readPage = (filters) =>
      cache.readQuery({
        query: getFilteredArtifactManifestsQuery,
        variables: variablesFor(filters),
      })?.organization.artifactCentralRepository.image.manifests;

    beforeEach(() => {
      cache = new InMemoryCache({ typePolicies });
    });

    it.each([
      { createdAfter: '2026-10-28T12:00:00.000Z' },
      { createdBefore: '2026-10-28T12:00:00.000Z' },
    ])('holds a page filtered by %o under its own entry', (filters) => {
      writePage(mockFirstManifestPage);
      writePage(mockSecondManifestPage, filters);

      expect(readPage().nodes).toEqual(mockFirstManifestPage.nodes);
      expect(readPage(filters).nodes).toEqual(mockSecondManifestPage.nodes);
    });
  });

  describe.each`
    format     | artifactTypename
    ${'MAVEN'} | ${'ArtifactCentralMavenPackageDetails'}
    ${'NPM'}   | ${'ArtifactCentralNpmPackageDetails'}
  `(
    'the $format versions connection policy and the filter arguments',
    ({ format, artifactTypename }) => {
      let cache;

      const { name } = mockUntouchedRepository;
      const artifactId = ARTIFACT_ID_FOR[format];

      const variablesFor = (filters) => ({
        organizationId: ORGANIZATION_GID,
        name,
        artifactId,
        sort: ARTIFACT_SORT_DEFAULT,
        first: 20,
        ...filters,
      });

      const dataFor = (page) => ({
        organization: {
          __typename: 'Organization',
          id: ORGANIZATION_GID,
          artifactCentralRepository: {
            __typename: 'ArtifactCentralRepositoryDetails',
            id: REPOSITORY_ID,
            name,
            format,
            package: {
              __typename: artifactTypename,
              id: artifactId,
              versions: page,
            },
          },
        },
      });

      const writePage = (page, filters) =>
        cache.writeQuery({
          query: getFilteredArtifactVersionsQuery,
          variables: variablesFor(filters),
          data: dataFor(page),
        });

      const readPage = (filters) =>
        cache.readQuery({
          query: getFilteredArtifactVersionsQuery,
          variables: variablesFor(filters),
        })?.organization.artifactCentralRepository.package.versions;

      beforeEach(() => {
        cache = new InMemoryCache({ typePolicies });
      });

      it.each([
        { createdAfter: '2026-10-28T12:00:00.000Z' },
        { createdBefore: '2026-10-28T12:00:00.000Z' },
        { search: 'rc' },
      ])(
        'holds a page filtered by %o under its own entry, leaving the unfiltered page in place',
        (filters) => {
          writePage(mockFirstVersionPage);
          writePage(mockSecondVersionPage, filters);

          expect(readPage().nodes).toEqual(mockFirstVersionPage.nodes);
          expect(readPage(filters).nodes).toEqual(mockSecondVersionPage.nodes);
        },
      );

      it('reads no page for filters nothing has been written under', () => {
        writePage(mockFirstVersionPage);

        expect(readPage({ search: 'rc' })).toBeUndefined();
      });
    },
  );

  describe('the RPM versions connection policy and the architecture filter', () => {
    let cache;

    const { name } = mockUntouchedRepository;
    const artifactId = ARTIFACT_ID_FOR.RPM;

    const variablesFor = (filters) => ({
      organizationId: ORGANIZATION_GID,
      name,
      artifactId,
      sort: ARTIFACT_SORT_DEFAULT,
      first: 20,
      ...filters,
    });

    const dataFor = (page) => ({
      organization: {
        __typename: 'Organization',
        id: ORGANIZATION_GID,
        artifactCentralRepository: {
          __typename: 'ArtifactCentralRepositoryDetails',
          id: REPOSITORY_ID,
          name,
          format: 'RPM',
          package: {
            __typename: 'ArtifactCentralRpmPackageDetails',
            id: artifactId,
            versions: page,
          },
        },
      },
    });

    const writePage = (page, filters) =>
      cache.writeQuery({
        query: getFilteredArtifactVersionsQuery,
        variables: variablesFor(filters),
        data: dataFor(page),
      });

    const readPage = (filters) =>
      cache.readQuery({
        query: getFilteredArtifactVersionsQuery,
        variables: variablesFor(filters),
      })?.organization.artifactCentralRepository.package.versions;

    beforeEach(() => {
      cache = new InMemoryCache({ typePolicies });
    });

    it('holds a page filtered by architecture under its own entry, leaving the unfiltered page in place', () => {
      writePage(mockFirstVersionPage);
      writePage(mockSecondVersionPage, { architecture: 'x86_64' });

      expect(readPage().nodes).toEqual(mockFirstVersionPage.nodes);
      expect(readPage({ architecture: 'x86_64' }).nodes).toEqual(mockSecondVersionPage.nodes);
    });

    it('reads no page for an architecture nothing has been written under', () => {
      writePage(mockFirstVersionPage, { architecture: 'x86_64' });

      expect(readPage({ architecture: 'noarch' })).toBeUndefined();
    });
  });

  describe('the organization repositories policy and the arguments it is keyed on', () => {
    let cache;

    const [firstCandidatePage, secondCandidatePage] = mockUpstreamRepositoryCandidatePages;

    const firstListPage = { ...mockRepositoryPage, nodes: [mockRepository] };

    const secondListPage = { ...mockRepositoryPage, nodes: [mockUntouchedRepository] };

    const candidateVariables = (overrides = {}) => ({
      organizationId: ORGANIZATION_GID,
      kinds: ['HOSTED', 'REMOTE'],
      formats: ['MAVEN'],
      first: 20,
      ...overrides,
    });

    const listVariables = (overrides = {}) => ({
      organizationId: ORGANIZATION_GID,
      format: 'MAVEN',
      kind: 'HOSTED',
      sort: 'LAST_UPDATED_AT_DESC',
      first: 20,
      ...overrides,
    });

    const writeCandidates = (page, overrides) =>
      cache.writeQuery({
        query: getUpstreamRepositoryCandidatesQuery,
        variables: candidateVariables(overrides),
        data: mockUpstreamRepositoryCandidatesResponse(page).data,
      });

    const readCandidates = (overrides) =>
      cache.readQuery({
        query: getUpstreamRepositoryCandidatesQuery,
        variables: candidateVariables(overrides),
      })?.organization.artifactCentralRepositories;

    const writeList = (page, overrides) =>
      cache.writeQuery({
        query: getRepositoriesQuery,
        variables: listVariables(overrides),
        data: mockRepositoriesResponse(page).data,
      });

    const readList = (overrides) =>
      cache.readQuery({
        query: getRepositoriesQuery,
        variables: listVariables(overrides),
      })?.organization.artifactCentralRepositories;

    const listNames = (overrides) => readList(overrides).nodes.map(({ name }) => name);

    beforeEach(() => {
      cache = new InMemoryCache({ typePolicies });
    });

    describe.each([
      { argument: 'formats', changed: { formats: ['DOCKER', 'OCI'] } },
      { argument: 'kinds', changed: { kinds: ['HOSTED'] } },
    ])('the $argument argument the picker narrows by', ({ changed }) => {
      beforeEach(() => {
        writeCandidates(firstCandidatePage);
        writeCandidates(secondCandidatePage, changed);
      });

      it('holds each value under an entry of its own', () => {
        expect(readCandidates().nodes).toEqual(firstCandidatePage.nodes);
        expect(readCandidates(changed).nodes).toEqual(secondCandidatePage.nodes);
      });
    });

    describe.each([
      { argument: 'format', changed: { format: 'NPM' } },
      { argument: 'kind', changed: { kind: 'VIRTUAL' } },
      { argument: 'sort', changed: { sort: 'NAME_ASC' } },
    ])('the $argument argument the list narrows by', ({ changed }) => {
      beforeEach(() => {
        writeList(firstListPage);
        writeList(secondListPage, changed);
      });

      it('holds each value under an entry of its own', () => {
        expect(listNames()).toEqual(['my-repository']);
        expect(listNames(changed)).toEqual(['container-images']);
      });
    });

    it('holds every cursor of one filter under the entry the incoming page replaces', () => {
      writeCandidates(firstCandidatePage);
      writeCandidates(secondCandidatePage, { after: firstCandidatePage.pageInfo.endCursor });

      expect(readCandidates().nodes).toEqual(secondCandidatePage.nodes);
    });
  });

  describe('the repository verdict policy', () => {
    let cache;

    const { name } = mockRepository;

    const variables = { organizationId: ORGANIZATION_GID, name };

    const response = (repository) => ({
      organization: {
        __typename: 'Organization',
        id: ORGANIZATION_GID,
        artifactCentralRepository: repository,
      },
    });

    const writeArtifactRead = (userPermissions) =>
      cache.writeQuery({
        query: getArtifactQuery,
        variables: { ...variables, artifactId: ARTIFACT_ID_FOR.MAVEN },
        data: response({
          ...mockArtifactRepository(),
          ...mockRepositoryArtifacts('MAVEN'),
          userPermissions,
        }),
      });

    const writePrefillRead = (userPermissions) =>
      cache.writeQuery({
        query: getRepositoryQuery,
        variables,
        data: response({ ...mockPrefilledRepository(), userPermissions }),
      });

    const readArtifactVerdicts = () =>
      cache.readQuery({
        query: getArtifactQuery,
        variables: { ...variables, artifactId: ARTIFACT_ID_FOR.MAVEN },
      }).organization.artifactCentralRepository.userPermissions;

    beforeEach(() => {
      cache = new InMemoryCache({ typePolicies });
    });

    it('keeps every verdict readable after a read selecting fewer of them, without Apollo warning that data was lost', () => {
      writeArtifactRead(mockRepositoryPermissions());
      writePrefillRead({
        __typename: 'ArtifactCentralRepositoryPermissions',
        updateRepository: true,
        deleteRepository: true,
        deleteArtifact: false,
      });

      expect(readArtifactVerdicts()).toEqual(mockRepositoryPermissions({ deleteArtifact: false }));
    });
  });

  describe('the role assignments policy', () => {
    let cache;

    const firstPage = {
      ...mockRoleAssignmentsLastPage,
      nodes: [
        {
          ...mockRoleAssignmentsLastPage.nodes[0],
          role: 'ARTIFACT_ADMIN',
        },
      ],
      pageInfo: { ...mockRoleAssignmentsLastPage.pageInfo, hasNextPage: true, endCursor: 'next' },
    };

    const variablesFor = (after, resourceId = REPOSITORY_ID) => ({
      resourceId,
      first: 100,
      after,
    });

    const writePage = (connection, after, resourceId) =>
      cache.writeQuery({
        query: getRepositoryRoleAssignmentsQuery,
        variables: variablesFor(after, resourceId),
        data: { artifactCentralRoleAssignments: connection },
      });

    const readPage = (after, resourceId) =>
      cache.readQuery({
        query: getRepositoryRoleAssignmentsQuery,
        variables: variablesFor(after, resourceId),
      })?.artifactCentralRoleAssignments;

    const roles = (connection) => connection.nodes.map(({ role }) => role);

    beforeEach(() => {
      cache = new InMemoryCache({ typePolicies });
      writePage(firstPage);
    });

    it('appends a page read after a cursor and takes its page info', () => {
      writePage(mockRoleAssignmentsLastPage, 'next');

      expect(roles(readPage())).toEqual(['ARTIFACT_ADMIN', 'ARTIFACT_MANAGER']);
      expect(readPage().pageInfo).toEqual(mockRoleAssignmentsLastPage.pageInfo);
    });

    describe('when the first page is read again', () => {
      beforeEach(() => {
        writePage(mockRoleAssignmentsLastPage, 'next');
        writePage(firstPage);
      });

      it('replaces the loaded pages', () => {
        expect(roles(readPage())).toEqual(['ARTIFACT_ADMIN']);

        expect(readPage().pageInfo).toEqual(firstPage.pageInfo);
      });
    });

    it('holds each repository under its own entry', () => {
      const otherRepositoryId = '01937b2e-0000-7000-8000-000000000402';

      writePage(mockRoleAssignmentsLastPage, undefined, otherRepositoryId);

      expect(roles(readPage())).toEqual(['ARTIFACT_ADMIN']);
      expect(roles(readPage(undefined, otherRepositoryId))).toEqual(['ARTIFACT_MANAGER']);
    });
  });
});
