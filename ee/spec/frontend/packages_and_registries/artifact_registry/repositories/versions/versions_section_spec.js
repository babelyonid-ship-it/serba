import { GlAlert, GlButton, GlModal, GlSkeletonLoader } from '@gitlab/ui';
import { print } from 'graphql';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import { typePolicies as globalTypePolicies } from '~/lib/graphql';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import ConfirmDangerModal from '~/vue_shared/components/confirm_danger/confirm_danger_modal.vue';
import { typePolicies } from 'ee/packages_and_registries/artifact_registry/graphql/cache_config';
import bulkDeleteManifestsMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/bulk_delete_manifests.mutation.graphql';
import bulkDeleteVersionsMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/bulk_delete_versions.mutation.graphql';
import getArtifactManifestSelectionQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_artifact_manifest_selection.query.graphql';
import getArtifactMatchingManifestsCountQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_artifact_matching_manifests_count.query.graphql';
import getArtifactMatchingVersionsCountQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_artifact_matching_versions_count.query.graphql';
import getArtifactVersionSelectionQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_artifact_version_selection.query.graphql';
import BulkDeleteModal from 'ee/packages_and_registries/artifact_registry/repositories/versions/bulk_delete_modal.vue';
import SelectionBar from 'ee/packages_and_registries/artifact_registry/repositories/versions/selection_bar.vue';
import { createRouter } from 'ee/packages_and_registries/artifact_registry/router';
import ManifestsTable from 'ee/packages_and_registries/artifact_registry/repositories/versions/manifests_table.vue';
import VersionListEmptyState from 'ee/packages_and_registries/artifact_registry/repositories/versions/version_list_empty_state.vue';
import VersionListNoMatchState from 'ee/packages_and_registries/artifact_registry/repositories/versions/version_list_no_match_state.vue';
import VersionsSection from 'ee/packages_and_registries/artifact_registry/repositories/versions/versions_section.vue';
import VersionsTable from 'ee/packages_and_registries/artifact_registry/repositories/versions/versions_table.vue';
import {
  BASE_PATH,
  ORGANIZATION_GID,
  REPOSITORY_ID,
  createBreadCrumbState,
  mockDeniedRepositoryPermissions,
  mockManifests,
  mockRepositoryArtifacts,
  mockRepositoryPermissions,
  mockRepositoryResponse,
  mockVersions,
} from '../../mock_data';

jest.mock('~/alert');
jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const artifactFor = (format) => {
  const { image, package: pkg } = mockRepositoryArtifacts(format);

  return pkg ?? image;
};

const DEFAULT_SORT = { sortBy: 'createdAt', sortDesc: true };

describe('ArtifactRegistryVersionsSection', () => {
  let wrapper;

  const findSkeleton = () => wrapper.findComponent(GlSkeletonLoader);
  const findAlert = () => wrapper.findComponent(GlAlert);
  const findTable = () => wrapper.findComponent(VersionsTable);
  const findManifestsTable = () => wrapper.findComponent(ManifestsTable);
  const findEmptyState = () => wrapper.findComponent(VersionListEmptyState);
  const findNoMatchState = () => wrapper.findComponent(VersionListNoMatchState);

  const createComponent = ({ format = 'MAVEN', sort = DEFAULT_SORT, ...props } = {}) => {
    wrapper = shallowMountExtended(VersionsSection, {
      propsData: { format, artifact: artifactFor(format), name: 'my-repository', sort, ...props },
    });
  };

  describe('while the first read is in flight', () => {
    beforeEach(() => createComponent({ loading: true }));

    it('renders a loading affordance', () => {
      expect(findSkeleton().exists()).toBe(true);
    });

    it('spaces the skeleton below the filter band', () => {
      expect(findSkeleton().classes()).toContain('gl-mt-3');
    });

    it('renders no table, so an in-flight read is not mistaken for a version-less package', () => {
      expect(findTable().exists()).toBe(false);
      expect(findManifestsTable().exists()).toBe(false);
      expect(findEmptyState().exists()).toBe(false);
      expect(findAlert().exists()).toBe(false);
    });
  });

  describe('when the read failed', () => {
    beforeEach(() => createComponent({ hasError: true }));

    it.each`
      format      | message
      ${'MAVEN'}  | ${'Failed to load versions.'}
      ${'NPM'}    | ${'Failed to load versions.'}
      ${'DOCKER'} | ${'Failed to load manifests.'}
      ${'OCI'}    | ${'Failed to load manifests.'}
    `('says in this region that the $format rows failed to load', ({ format, message }) => {
      createComponent({ format, hasError: true });

      expect(wrapper.findByTestId('versions-error').text()).toBe(message);
    });

    it('renders no table and no skeleton', () => {
      expect(findTable().exists()).toBe(false);
      expect(findSkeleton().exists()).toBe(false);
    });

    it('spaces the alert below the filter band', () => {
      expect(findAlert().classes()).toContain('gl-mt-3');
    });

    it('reports the failure ahead of an empty page, which it cannot vouch for', () => {
      createComponent({ hasError: true, rows: [] });

      expect(findAlert().exists()).toBe(true);
      expect(findEmptyState().exists()).toBe(false);
      expect(findTable().exists()).toBe(false);
    });
  });

  describe.each(['MAVEN', 'NPM'])('for a %s artifact', (format) => {
    beforeEach(() => createComponent({ format, rows: mockVersions }));

    it('renders the rows as versions', () => {
      expect(findTable().props('versions')).toBe(mockVersions);
    });

    it('renders the table flush below the filter band', () => {
      expect(findTable().classes()).not.toContain('gl-mt-3');
    });

    it('hands the table the artifact its row actions compose a command from', () => {
      expect(findTable().props()).toMatchObject({ format, artifact: artifactFor(format) });
    });

    it('hands the table the repository name, which the row link addresses', () => {
      expect(findTable().props('name')).toBe('my-repository');
    });

    describe('on a remote repository', () => {
      beforeEach(() => createComponent({ format, rows: mockVersions, kind: 'REMOTE' }));

      it('hands the table the kind, which decides what an empty tag list may claim', () => {
        expect(findTable().props('kind')).toBe('REMOTE');
      });
    });

    it('renders no manifests table, no empty state, no skeleton, and no alert', () => {
      expect(findManifestsTable().exists()).toBe(false);
      expect(findEmptyState().exists()).toBe(false);
      expect(findSkeleton().exists()).toBe(false);
      expect(findAlert().exists()).toBe(false);
    });
  });

  describe.each(['DOCKER', 'OCI'])('for a %s artifact', (format) => {
    beforeEach(() => createComponent({ format, rows: mockManifests }));

    it('renders the rows as manifests, which is what a container version is', () => {
      expect(findManifestsTable().props('manifests')).toBe(mockManifests);
    });

    it('hands the table the image and repository its row actions compose a command from', () => {
      expect(findManifestsTable().props()).toMatchObject({
        format,
        artifact: artifactFor(format),
        name: 'my-repository',
      });
    });

    it('threads the repository name and the image id the row delete needs', () => {
      expect(findManifestsTable().props()).toMatchObject({
        name: 'my-repository',
        imageId: artifactFor(format).id,
      });
    });

    it('renders no versions table, no empty state, no skeleton, and no alert', () => {
      expect(findTable().exists()).toBe(false);
      expect(findEmptyState().exists()).toBe(false);
      expect(findSkeleton().exists()).toBe(false);
      expect(findAlert().exists()).toBe(false);
    });
  });

  describe.each`
    format      | holds
    ${'MAVEN'}  | ${'versions'}
    ${'NPM'}    | ${'versions'}
    ${'DOCKER'} | ${'manifests'}
    ${'OCI'}    | ${'manifests'}
  `('when a $format artifact holds no $holds', ({ format }) => {
    beforeEach(() => createComponent({ format, rows: [] }));

    it('renders the empty state, which words itself from the format', () => {
      expect(findEmptyState().props()).toStrictEqual({ format, name: 'my-repository' });
    });

    it('renders neither table, so no column headers stand over nothing', () => {
      expect(findTable().exists()).toBe(false);
      expect(findManifestsTable().exists()).toBe(false);
    });

    it('renders no no-match state, since no filter is applied', () => {
      expect(findNoMatchState().exists()).toBe(false);
    });
  });

  describe('when a filter is applied and the page holds nothing', () => {
    beforeEach(() => createComponent({ rows: [], filtered: true }));

    it('renders the no-match state instead of the empty state', () => {
      expect(findNoMatchState().props()).toStrictEqual({ format: 'MAVEN' });
      expect(findEmptyState().exists()).toBe(false);
      expect(findTable().exists()).toBe(false);
    });

    it('passes its clear-filters action up, because the page owns the route query', () => {
      findNoMatchState().vm.$emit('clear-filters');

      expect(wrapper.emitted('clear-filters')).toHaveLength(1);
    });
  });

  it('stands the skeleton in for a filtered first read, not the no-match state', () => {
    createComponent({ rows: [], loading: true, filtered: true });

    expect(findSkeleton().exists()).toBe(true);
    expect(findNoMatchState().exists()).toBe(false);
  });

  it('reports a failed filtered read as a failure, not as no match', () => {
    createComponent({ rows: [], filtered: true, hasError: true });

    expect(findAlert().exists()).toBe(true);
    expect(findNoMatchState().exists()).toBe(false);
  });

  it('renders the rows of a filtered page in the table', () => {
    createComponent({ rows: mockVersions, filtered: true });

    expect(findTable().props('versions')).toBe(mockVersions);
    expect(findNoMatchState().exists()).toBe(false);
  });

  describe.each`
    format      | rows             | table
    ${'MAVEN'}  | ${mockVersions}  | ${VersionsTable}
    ${'DOCKER'} | ${mockManifests} | ${ManifestsTable}
  `('the $format sort', ({ format, rows, table }) => {
    beforeEach(() =>
      createComponent({ format, rows, sort: { sortBy: 'version', sortDesc: false } }),
    );

    it('hands the table the active sort, so the header renders the order the page read', () => {
      expect(wrapper.findComponent(table).props('sort')).toEqual({
        sortBy: 'version',
        sortDesc: false,
      });
    });

    it('passes a header sort request up, because the page owns the route query it lands in', () => {
      wrapper
        .findComponent(table)
        .vm.$emit('sort-changed', { sortBy: 'createdAt', sortDesc: true });

      expect(wrapper.emitted('sort-changed')).toEqual([[{ sortBy: 'createdAt', sortDesc: true }]]);
    });
  });
  describe.each`
    format      | rows             | table
    ${'MAVEN'}  | ${mockVersions}  | ${VersionsTable}
    ${'DOCKER'} | ${mockManifests} | ${ManifestsTable}
  `('while a re-read of a $format artifact is in flight', ({ format, rows, table }) => {
    beforeEach(() => createComponent({ format, rows, loading: true }));

    it('keeps the table it already has rows for, rather than standing the skeleton in for it', () => {
      expect(wrapper.findComponent(table).exists()).toBe(true);
      expect(findSkeleton().exists()).toBe(false);
    });

    it('marks the table loading, so the rows it holds are not read as the arriving page', () => {
      expect(wrapper.findComponent(table).props('isLoading')).toBe(true);
    });
  });

  describe.each`
    format      | rows             | table
    ${'MAVEN'}  | ${mockVersions}  | ${VersionsTable}
    ${'DOCKER'} | ${mockManifests} | ${ManifestsTable}
  `('the $format table', ({ format, rows, table }) => {
    const findRenderedTable = () => wrapper.findComponent(table);

    describe('when the page carries the repository verdicts', () => {
      const permissions = mockRepositoryPermissions();

      beforeEach(() => createComponent({ format, rows, permissions }));

      it('hands them down, because the row delete reads them', () => {
        expect(findRenderedTable().props('permissions')).toBe(permissions);
      });
    });

    describe('when the page carries no verdict yet', () => {
      beforeEach(() => createComponent({ format, rows }));

      it('hands the table none, so no row delete renders optimistically', () => {
        expect(findRenderedTable().props('permissions')).toBeNull();
      });
    });
  });

  describe('bulk delete', () => {
    const MAVEN_PACKAGE = artifactFor('MAVEN');
    const [firstVersion, secondVersion] = mockVersions;
    const READ_VARIABLES = { sort: 'CREATED_AT_ASC', createdBefore: '2026-10-28T12:00:00.000Z' };
    const THIRD_VERSION = { id: '01937b2e-0000-7000-8000-000000000103', version: '1.0.0' };
    const BULK_DELETE_FORMATS = [
      ['MAVEN', 'ArtifactCentralMavenPackageDetails'],
      ['NPM', 'ArtifactCentralNpmPackageDetails'],
    ];
    const toast = { show: jest.fn() };

    let router;
    let mockApollo;
    let countHandler;
    let selectionHandler;
    let mutationHandler;
    let manifestCountHandler;
    let manifestSelectionHandler;
    let manifestMutationHandler;

    const packageResponse = (
      fields,
      { typename = 'ArtifactCentralMavenPackageDetails', id = MAVEN_PACKAGE.id } = {},
    ) =>
      mockRepositoryResponse({
        __typename: 'ArtifactCentralRepositoryDetails',
        id: REPOSITORY_ID,
        name: 'my-repository',
        package: {
          __typename: typename,
          id,
          ...fields,
        },
      });

    const countResponse = (count, pkg) =>
      packageResponse(
        {
          matchingVersionsCount: count && { __typename: 'ArtifactCentralListCount', ...count },
        },
        pkg,
      );

    const selectionResponse = (nodes, pkg) =>
      packageResponse(
        {
          versionSelection: nodes && {
            __typename: 'ArtifactCentralVersionSelection',
            nodes: nodes.map(({ id, version }) => ({
              __typename: 'ArtifactCentralVersion',
              id,
              version,
            })),
            hasMore: false,
          },
        },
        pkg,
      );

    const mutationResponse = ({ deletedCount = 2, errors = [] } = {}) => ({
      data: {
        bulkDeleteVersions: {
          __typename: 'ArtifactCentralVersionsBulkDeletePayload',
          deletedCount,
          errors,
        },
      },
    });

    const DOCKER_IMAGE = artifactFor('DOCKER');
    // The child names the index among its parents.
    const [indexManifest, childManifest] = mockManifests;

    const imageResponse = (fields) =>
      mockRepositoryResponse({
        __typename: 'ArtifactCentralRepositoryDetails',
        id: REPOSITORY_ID,
        name: 'my-repository',
        image: { __typename: 'ArtifactCentralImage', id: DOCKER_IMAGE.id, ...fields },
      });

    const manifestCountResponse = (count) =>
      imageResponse({
        matchingManifestsCount: count && { __typename: 'ArtifactCentralListCount', ...count },
      });

    const manifestSelectionResponse = (nodes) =>
      imageResponse({
        manifestSelection: nodes && {
          __typename: 'ArtifactCentralManifestSelection',
          nodes: nodes.map(({ id, digest, parentsPreview }) => ({
            __typename: 'ArtifactCentralManifest',
            id,
            digest,
            parentsPreview,
          })),
          hasMore: false,
        },
      });

    const manifestMutationResponse = ({ deletedCount = 2, errors = [] } = {}) => ({
      data: {
        bulkDeleteManifests: {
          __typename: 'ArtifactCentralManifestsBulkDeletePayload',
          deletedCount,
          errors,
        },
      },
    });

    const findBar = () => wrapper.findComponent(SelectionBar);
    const findDeleteButton = () => findBar().find('[data-testid="delete-selection"]');
    const findDialog = () => wrapper.findComponent(BulkDeleteModal);

    const createBulkComponent = async ({
      rows = mockVersions,
      pageInfo = { hasNextPage: true, hasPreviousPage: false },
      permissions = mockRepositoryPermissions(),
      format = 'MAVEN',
      artifact = artifactFor(format),
      provide = {},
      stubs = {},
      ...props
    } = {}) => {
      router = createRouter(BASE_PATH, createBreadCrumbState());
      await router.push({ path: `/my-repository/${artifact.id}` });

      mockApollo = createControlledMockApollo(
        [
          [getArtifactMatchingVersionsCountQuery, countHandler],
          [getArtifactVersionSelectionQuery, selectionHandler],
          [bulkDeleteVersionsMutation, mutationHandler],
          [getArtifactMatchingManifestsCountQuery, manifestCountHandler],
          [getArtifactManifestSelectionQuery, manifestSelectionHandler],
          [bulkDeleteManifestsMutation, manifestMutationHandler],
        ],
        {},
        { typePolicies: { ...globalTypePolicies, ...typePolicies } },
      );

      wrapper = shallowMountExtended(VersionsSection, {
        router,
        propsData: {
          format,
          artifact,
          name: 'my-repository',
          sort: DEFAULT_SORT,
          rows,
          pageInfo,
          permissions,
          readVariables: READ_VARIABLES,
          ...props,
        },
        provide: { organizationGid: ORGANIZATION_GID, ...provide },
        stubs,
        mocks: { $toast: toast },
        attachTo: document.body,
        apolloProvider: mockApollo.apolloProvider,
      });
      await nextTick();
    };

    const findRenderedTable = () => (findTable().exists() ? findTable() : findManifestsTable());

    const toggleRow = async (row, checked = true) => {
      findRenderedTable().vm.$emit('toggle-row', { row, checked });
      await waitForPromises();
    };

    const toggleAll = async (checked = true) => {
      findRenderedTable().vm.$emit('toggle-all', checked);
      await waitForPromises();
    };

    const startSelectMatching = async () => {
      await toggleAll();
      findBar().vm.$emit('select-matching');
      await waitForPromises();
    };

    const selectionQuery = () =>
      findManifestsTable().exists()
        ? getArtifactManifestSelectionQuery
        : getArtifactVersionSelectionQuery;
    const deleteMutation = () =>
      findManifestsTable().exists() ? bulkDeleteManifestsMutation : bulkDeleteVersionsMutation;

    const selectMatching = async (response) => {
      await startSelectMatching();
      await mockApollo.resolveQuery(selectionQuery(), response);
    };

    const startConfirmDelete = async () => {
      findBar().vm.$emit('delete');
      await nextTick();
      findDialog().vm.$emit('confirm');
      await waitForPromises();
    };

    const confirmDelete = async (response) => {
      await startConfirmDelete();
      await mockApollo.resolveMutation(deleteMutation(), response);
    };

    beforeEach(() => {
      countHandler = jest.fn().mockReturnValue(countResponse({ count: 42, hasMore: false }));
      selectionHandler = jest.fn().mockReturnValue(selectionResponse(mockVersions));
      mutationHandler = jest.fn().mockReturnValue(mutationResponse());
      manifestCountHandler = jest
        .fn()
        .mockReturnValue(manifestCountResponse({ count: 42, hasMore: false }));
      manifestSelectionHandler = jest
        .fn()
        .mockReturnValue(manifestSelectionResponse(mockManifests));
      manifestMutationHandler = jest.fn().mockReturnValue(manifestMutationResponse());
    });

    afterEach(() => {
      mockApollo = null;
    });

    describe('on an allowing delete_artifact verdict', () => {
      beforeEach(() => createBulkComponent());

      it('renders the selection bar, the dialog, and the table checkboxes', () => {
        expect(findBar().props()).toMatchObject({ family: 'packages', selectedCount: 0 });
        expect(findDialog().props()).toMatchObject({ family: 'packages', visible: false });
        expect(findTable().props('selection')).toMatchObject({ entries: [] });
      });

      it('selects a checked row, and the header selects the rendered page only', async () => {
        await toggleRow(secondVersion);

        expect(findBar().props('selectedCount')).toBe(1);
        expect(findTable().props('selection').entries).toEqual([secondVersion]);

        await toggleAll();

        expect(findBar().props('selectedCount')).toBe(mockVersions.length);
      });

      it('keeps the selection out of the route query', async () => {
        await toggleAll();

        expect(router.currentRoute.query).toEqual({});
      });
    });

    describe.each`
      format      | rows
      ${'MAVEN'}  | ${mockVersions}
      ${'DOCKER'} | ${mockManifests}
    `('on a $format artifact', ({ format, rows }) => {
      describe.each`
        case                                   | options
        ${'a denying verdict'}                 | ${{ permissions: mockDeniedRepositoryPermissions() }}
        ${'a verdict denying delete_artifact'} | ${{ permissions: mockRepositoryPermissions({ deleteArtifact: false }) }}
        ${'no verdict (remote)'}               | ${{ permissions: null }}
        ${'a suspended registry'}              | ${{ provide: { isRegistryReadOnly: true, isRegistryDeleteBlocked: true } }}
      `('on $case', ({ options }) => {
        beforeEach(() => createBulkComponent({ format, rows, ...options }));

        it('renders no checkbox, bar, or dialog', () => {
          expect(findBar().exists()).toBe(false);
          expect(findDialog().exists()).toBe(false);
          expect(findRenderedTable().props('selection')).toBeNull();
        });
      });
    });

    describe.each`
      format      | rows
      ${'MAVEN'}  | ${mockVersions}
      ${'DOCKER'} | ${mockManifests}
    `('on a usage-limit-blocked registry, on a $format artifact', ({ format, rows }) => {
      beforeEach(() =>
        createBulkComponent({ format, rows, provide: { isRegistryReadOnly: true } }),
      );

      it('renders the checkboxes, because deletes are still served', () => {
        expect(findRenderedTable().props('selection')).not.toBeNull();
      });
    });

    describe('when a reused route moves from a container image to a package', () => {
      beforeEach(async () => {
        await createBulkComponent({ format: 'DOCKER', rows: mockManifests });
        await wrapper.setProps({
          format: 'MAVEN',
          artifact: artifactFor('MAVEN'),
          rows: mockVersions,
        });
      });

      it('selects only the checked row, matched by its ID', async () => {
        await toggleRow(secondVersion);

        expect(findTable().props('selection')).toMatchObject({
          family: 'packages',
          entries: [secondVersion],
        });
      });

      it('deletes only the checked row', async () => {
        await toggleRow(secondVersion);
        await confirmDelete();

        expect(mutationHandler).toHaveBeenCalledWith({
          input: { name: 'my-repository', packageId: MAVEN_PACKAGE.id, ids: [secondVersion.id] },
        });
      });
    });

    describe('when a reused route moves from a package to a container image', () => {
      beforeEach(async () => {
        await createBulkComponent();
        await wrapper.setProps({ format: 'DOCKER', artifact: DOCKER_IMAGE, rows: mockManifests });
      });

      it('selects only the checked manifest, matched by its digest', async () => {
        await toggleRow(childManifest);

        expect(findManifestsTable().props('selection')).toMatchObject({
          family: 'containers',
          entries: [childManifest],
        });
      });

      it('deletes only the checked manifest', async () => {
        await toggleRow(childManifest);
        await confirmDelete();

        expect(manifestMutationHandler).toHaveBeenCalledWith({
          input: { name: 'my-repository', imageId: DOCKER_IMAGE.id, ids: [childManifest.digest] },
        });
        expect(mutationHandler).not.toHaveBeenCalled();
      });
    });

    describe.each(['GO', 'RPM', 'DEBIAN'])(
      'on a %s package, whose batch Artifact Registry does not apply in the request',
      (format) => {
        beforeEach(() => createBulkComponent({ format, artifact: artifactFor('MAVEN') }));

        it('renders no checkbox, bar, or dialog', () => {
          expect(findBar().exists()).toBe(false);
          expect(findDialog().exists()).toBe(false);
          expect(findTable().props('selection')).toBeNull();
        });
      },
    );

    describe('the matching count', () => {
      it('is not read while only some rows on the page are selected', async () => {
        await createBulkComponent();
        await toggleRow(firstVersion);

        expect(countHandler).not.toHaveBeenCalled();
        expect(findBar().props('matchingCount')).toBeNull();
      });

      describe('when the list has no other page', () => {
        beforeEach(async () => {
          await createBulkComponent({ pageInfo: { hasNextPage: false, hasPreviousPage: false } });
          await toggleAll();
        });

        it('does not read the count', () => {
          expect(countHandler).not.toHaveBeenCalled();
        });
      });

      describe.each(BULK_DELETE_FORMATS)(
        'on a %s package once every row on the page is selected',
        (format, typename) => {
          let artifact;

          beforeEach(async () => {
            artifact = artifactFor(format);
            countHandler.mockReturnValue(
              countResponse({ count: 42, hasMore: false }, { typename, id: artifact.id }),
            );
            await createBulkComponent({ format, artifact });
            await toggleAll();
            await mockApollo.resolveQuery(getArtifactMatchingVersionsCountQuery);
          });

          it('reads the count under the view filters', () => {
            expect(countHandler).toHaveBeenCalledTimes(1);
            expect(countHandler).toHaveBeenCalledWith({
              organizationId: ORGANIZATION_GID,
              name: 'my-repository',
              artifactId: artifact.id,
              createdBefore: READ_VARIABLES.createdBefore,
            });
            expect(findBar().props()).toMatchObject({
              matchingCount: { count: 42, hasMore: false },
              firstPage: true,
            });
          });
        },
      );

      describe('when the page is not the first', () => {
        beforeEach(async () => {
          await createBulkComponent({ pageInfo: { hasNextPage: false, hasPreviousPage: true } });
          await toggleAll();
        });

        it('tells the bar', () => {
          expect(findBar().props('firstPage')).toBe(false);
        });
      });

      it('offers no count from an earlier read while the count is read again', async () => {
        await createBulkComponent();
        await toggleAll();
        await mockApollo.resolveQuery(getArtifactMatchingVersionsCountQuery);

        expect(findBar().props('matchingCount')).toMatchObject({ count: 42, hasMore: false });

        await toggleRow(firstVersion, false);
        await toggleRow(firstVersion);

        expect(countHandler).toHaveBeenCalledTimes(2);
        expect(findBar().props('matchingCount')).toBeNull();
      });

      describe('when the count is read again and fails', () => {
        beforeEach(async () => {
          await createBulkComponent();
          await toggleAll();
          await mockApollo.resolveQuery(getArtifactMatchingVersionsCountQuery);

          await toggleRow(firstVersion, false);
          await toggleRow(firstVersion);
          await mockApollo.rejectQuery(
            getArtifactMatchingVersionsCountQuery,
            new Error('Unavailable'),
          );
        });

        it('offers no count from the earlier read', () => {
          expect(findBar().props('matchingCount')).toBeNull();
        });
      });

      it('reports a failed count to error tracking, with no alert', async () => {
        await createBulkComponent();
        await toggleAll();
        await mockApollo.rejectQuery(
          getArtifactMatchingVersionsCountQuery,
          new Error('Unavailable'),
        );

        expect(Sentry.captureException).toHaveBeenCalledTimes(1);
        expect(createAlert).not.toHaveBeenCalled();
      });

      describe.each`
        outcome            | settle
        ${'resolves null'} | ${() => mockApollo.resolveQuery(getArtifactMatchingVersionsCountQuery, countResponse(null))}
        ${'fails'}         | ${() => mockApollo.rejectQuery(getArtifactMatchingVersionsCountQuery, new Error('Unavailable'))}
      `('when the count $outcome', ({ settle }) => {
        beforeEach(async () => {
          await createBulkComponent();
          await toggleAll();
          await settle();
        });

        it('offers nothing and alerts nothing', () => {
          expect(findBar().props('matchingCount')).toBeNull();
          expect(createAlert).not.toHaveBeenCalled();
          expect(findBar().props('selectedCount')).toBe(mockVersions.length);
        });
      });
    });

    describe('selecting every matching version', () => {
      describe.each(BULK_DELETE_FORMATS)('on a %s package', (format, typename) => {
        let artifact;

        beforeEach(async () => {
          artifact = artifactFor(format);
          selectionHandler.mockReturnValue(
            selectionResponse([...mockVersions, THIRD_VERSION], { typename, id: artifact.id }),
          );
          await createBulkComponent({ format, artifact });
          await startSelectMatching();
        });

        it('reads the selection under the view sort and filters, showing Selecting… meanwhile', async () => {
          expect(findBar().props('selecting')).toBe(true);
          expect(selectionHandler).toHaveBeenCalledWith({
            organizationId: ORGANIZATION_GID,
            name: 'my-repository',
            artifactId: artifact.id,
            ...READ_VARIABLES,
          });

          await mockApollo.resolveQuery(getArtifactVersionSelectionQuery);

          expect(findBar().props()).toMatchObject({ selecting: false, selectedCount: 3 });
        });
      });

      describe('when cleared and retried while the first selection read is still in flight', () => {
        beforeEach(async () => {
          await createBulkComponent();
          // Production's Apollo client deduplicates identical in-flight queries unless opted out.
          mockApollo.client.queryManager.queryDeduplication = true;
          await startSelectMatching();
          findBar().vm.$emit('clear');
          await nextTick();
          await startSelectMatching();
          await mockApollo.resolveQuery(
            getArtifactVersionSelectionQuery,
            selectionResponse(mockVersions),
          );
          await mockApollo.resolveQuery(
            getArtifactVersionSelectionQuery,
            selectionResponse([...mockVersions, THIRD_VERSION]),
          );
        });

        it('issues a fresh read instead of reusing the cleared request', () => {
          expect(selectionHandler).toHaveBeenCalledTimes(2);
          expect(findBar().props()).toMatchObject({ selecting: false, selectedCount: 3 });
        });
      });

      describe.each`
        outcome            | settle
        ${'resolves null'} | ${() => mockApollo.resolveQuery(getArtifactVersionSelectionQuery, selectionResponse(null))}
        ${'raises'}        | ${() => mockApollo.rejectQuery(getArtifactVersionSelectionQuery, new Error('Unavailable'))}
      `('when the selection read $outcome', ({ settle }) => {
        beforeEach(async () => {
          await createBulkComponent();
          await startSelectMatching();
          await settle();
        });

        it('alerts and keeps the page selection', () => {
          expect(createAlert).toHaveBeenCalledWith(
            expect.objectContaining({ message: 'The versions could not be selected. Try again.' }),
          );
          expect(findBar().props()).toMatchObject({ selecting: false, selectedCount: 2 });
        });
      });

      describe('focus once the read settles, since the offer that started it is gone', () => {
        const stubs = {
          SelectionBar,
          GlButton,
          VersionsTable: {
            props: ['versions'],
            template:
              '<table><tbody><tr v-for="row in versions" :key="row.id"><td><input type="checkbox" /></td></tr></tbody></table>',
          },
        };

        beforeEach(() => createBulkComponent({ stubs }));

        describe('when the read selects versions', () => {
          beforeEach(async () => {
            await selectMatching();
            await nextTick();
          });

          it('moves focus to Delete', () => {
            expect(document.activeElement).toBe(findDeleteButton().element);
          });
        });

        it('leaves focus the user moved while the read ran', async () => {
          await startSelectMatching();
          const rowCheckbox = wrapper.find('tbody input[type="checkbox"]').element;
          rowCheckbox.focus();

          await mockApollo.resolveQuery(
            getArtifactVersionSelectionQuery,
            selectionResponse(mockVersions),
          );
          await nextTick();

          expect(document.activeElement).toBe(rowCheckbox);
        });

        describe('when the read selects nothing', () => {
          beforeEach(async () => {
            await selectMatching(selectionResponse([]));
            await nextTick();
          });

          it('hides the bar, announces 0 selected, and moves focus to the first row checkbox', () => {
            expect(findBar().find('[data-testid="selection-bar"]').exists()).toBe(false);
            expect(findBar().find('[data-testid="selection-announcement"]').text()).toBe(
              '0 selected',
            );
            expect(document.activeElement).toBe(
              wrapper.find('tbody input[type="checkbox"]').element,
            );
          });
        });
      });

      describe('when the view changes before the read resolves', () => {
        beforeEach(async () => {
          await createBulkComponent();
          await startSelectMatching();
          await router.push({ query: { sort: 'version_asc' } });
        });

        it('applies nothing on a late response', async () => {
          await mockApollo.resolveQuery(
            getArtifactVersionSelectionQuery,
            selectionResponse(mockVersions),
          );

          expect(findBar().props()).toMatchObject({ selecting: false, selectedCount: 0 });
          expect(createAlert).not.toHaveBeenCalled();
        });

        it('alerts nothing on a late failure', async () => {
          await mockApollo.rejectQuery(getArtifactVersionSelectionQuery, new Error('Unavailable'));

          expect(createAlert).not.toHaveBeenCalled();
        });
      });

      describe('when a checkbox changes under a matching selection', () => {
        beforeEach(async () => {
          await createBulkComponent();
          await selectMatching(selectionResponse([...mockVersions, THIRD_VERSION]));
          await toggleRow(firstVersion, false);
        });

        it('drops back to a page selection of the rows checked', () => {
          expect(findTable().props('selection')).toMatchObject({
            type: 'page',
            entries: [secondVersion],
          });
        });
      });
    });

    describe.each([
      ['the page', { after: 'cursor' }],
      ['a filter', { published_more_than: '30' }],
      ['the sort', { sort: 'version_asc' }],
      ['the referrer preference', { include_referrers: 'false' }],
      ['the search', { search: 'rc' }],
    ])('when %s changes', (_, query) => {
      beforeEach(async () => {
        await createBulkComponent();
        await toggleAll();
        await router.push({ query });
        await nextTick();
      });

      it('clears the selection', () => {
        expect(findBar().props('selectedCount')).toBe(0);
      });
    });

    describe('when the route moves to another artifact', () => {
      beforeEach(async () => {
        await createBulkComponent();
        await toggleAll();
        await router.push({ path: '/my-repository/another-artifact' });
        await nextTick();
      });

      it('clears the selection', () => {
        expect(findBar().props('selectedCount')).toBe(0);
      });
    });

    describe('when a row is deleted through its own menu', () => {
      beforeEach(async () => {
        await createBulkComponent();
        await toggleAll();
        findTable().vm.$emit('delete-accepted');
        await nextTick();
      });

      it('clears the selection', () => {
        expect(findBar().props('selectedCount')).toBe(0);
        expect(wrapper.emitted('delete-accepted')).toHaveLength(1);
      });
    });

    describe('the confirmation dialog', () => {
      let readsBeforeOpen;

      const readCount = () => countHandler.mock.calls.length + selectionHandler.mock.calls.length;

      beforeEach(async () => {
        await createBulkComponent();
        await toggleRow(secondVersion);
        await toggleRow(firstVersion);
        readsBeforeOpen = readCount();
        findBar().vm.$emit('delete');
        await waitForPromises();
      });

      it('opens on Delete with the selected count, issuing no read', () => {
        expect(findDialog().props()).toMatchObject({ visible: true, count: 2 });
        expect(readCount()).toBe(readsBeforeOpen);
      });

      it('sends nothing and keeps the selection on Cancel', async () => {
        findDialog().vm.$emit('change', false);
        await nextTick();

        expect(mutationHandler).not.toHaveBeenCalled();
        expect(findBar().props('selectedCount')).toBe(2);
      });

      it('sends one mutation naming the selected UUIDs, in the selection order', async () => {
        findDialog().vm.$emit('confirm');
        await nextTick();

        expect(findDialog().props('loading')).toBe(true);

        await mockApollo.resolveMutation(bulkDeleteVersionsMutation);

        expect(mutationHandler).toHaveBeenCalledTimes(1);
        expect(mutationHandler).toHaveBeenCalledWith({
          input: {
            name: 'my-repository',
            packageId: MAVEN_PACKAGE.id,
            ids: [firstVersion.id, secondVersion.id],
          },
        });
        expect(findDialog().props('loading')).toBe(false);
      });

      describe('when the selection clears', () => {
        beforeEach(async () => {
          findBar().vm.$emit('clear');
          await nextTick();
        });

        it('closes the dialog', () => {
          expect(findDialog().props('visible')).toBe(false);
        });
      });
    });

    describe('after the delete', () => {
      beforeEach(() => createBulkComponent());

      it.each`
        deletedCount | notice
        ${2}         | ${'2 versions deleted.'}
        ${null}      | ${'The selected versions were deleted.'}
      `(
        'notices $notice, clears the selection, and asks for a re-read of the page',
        async ({ deletedCount, notice }) => {
          await toggleAll();

          await confirmDelete(mutationResponse({ deletedCount }));

          expect(toast.show).toHaveBeenCalledWith(notice);
          expect(findBar().props('selectedCount')).toBe(0);
          expect(wrapper.emitted('bulk-delete-settled')).toEqual([
            [{ selectionType: 'page', outcomeKnown: true }],
          ]);
        },
      );

      it('deletes every version the matching selection read, and says so for the re-read', async () => {
        await selectMatching(selectionResponse([...mockVersions, THIRD_VERSION]));

        findBar().vm.$emit('delete');
        await nextTick();

        expect(findDialog().props('count')).toBe(3);

        findDialog().vm.$emit('confirm');
        await waitForPromises();
        await mockApollo.resolveMutation(bulkDeleteVersionsMutation);

        expect(mutationHandler).toHaveBeenCalledWith({
          input: {
            name: 'my-repository',
            packageId: MAVEN_PACKAGE.id,
            ids: [firstVersion.id, secondVersion.id, THIRD_VERSION.id],
          },
        });
        expect(wrapper.emitted('bulk-delete-settled')).toEqual([
          [{ selectionType: 'matching', outcomeKnown: true }],
        ]);
      });

      it('renders a payload error and keeps the selection, with no re-read', async () => {
        await toggleAll();

        await confirmDelete(mutationResponse({ deletedCount: null, errors: ['Not found.'] }));

        expect(createAlert).toHaveBeenCalledWith({ message: 'Not found.' });
        expect(findBar().props('selectedCount')).toBe(2);
        expect(toast.show).not.toHaveBeenCalled();
        expect(wrapper.emitted('bulk-delete-settled')).toBeUndefined();
      });

      describe.each`
        case                   | settle
        ${'a network error'}   | ${() => mockApollo.rejectMutation(bulkDeleteVersionsMutation, new Error('Network error'))}
        ${'a top-level error'} | ${() => mockApollo.resolveMutation(bulkDeleteVersionsMutation, { errors: [{ message: 'The Artifact Registry service is unavailable.' }] })}
      `('on $case', ({ settle }) => {
        beforeEach(async () => {
          await toggleAll();
          await startConfirmDelete();
          await settle();
        });

        it('claims no outcome, but clears and re-reads', () => {
          expect(createAlert).toHaveBeenCalledWith(
            expect.objectContaining({
              message: 'Something went wrong. Please try again.',
              captureError: true,
            }),
          );
          expect(toast.show).not.toHaveBeenCalled();
          expect(findBar().props('selectedCount')).toBe(0);
          expect(wrapper.emitted('bulk-delete-settled')).toEqual([
            [{ selectionType: 'page', outcomeKnown: false }],
          ]);
        });
      });

      describe('when the route moved while the delete ran', () => {
        beforeEach(async () => {
          await toggleAll();
          await startConfirmDelete();
          await router.push({ query: { after: 'cursor' } });
          await mockApollo.resolveMutation(bulkDeleteVersionsMutation);
        });

        it('asks for no re-read', () => {
          expect(toast.show).toHaveBeenCalledWith('2 versions deleted.');
          expect(wrapper.emitted('bulk-delete-settled')).toBeUndefined();
        });
      });
    });

    describe('focus once the re-read after a delete renders', () => {
      const stubs = {
        VersionsTable: {
          props: ['versions'],
          template:
            '<table><tbody><tr v-for="row in versions" :key="row.id"><td><input type="checkbox" /></td></tr></tbody></table>',
        },
        VersionListNoMatchState: { template: '<div><button>Clear filters</button></div>' },
        VersionListEmptyState: { template: '<div><a href="#">Go to repository</a></div>' },
      };

      const deleteAndReread = async (rows) => {
        await toggleAll();
        await confirmDelete();
        await wrapper.setProps({ loading: true });
        await wrapper.setProps({ loading: false, rows });
        await nextTick();
      };

      describe('when rows render', () => {
        beforeEach(async () => {
          await createBulkComponent({ stubs });
          await deleteAndReread([secondVersion]);
        });

        it('moves focus to the first row checkbox', () => {
          expect(document.activeElement).toBe(wrapper.find('tbody input').element);
        });
      });

      describe('when a filtered list renders no rows', () => {
        beforeEach(async () => {
          await createBulkComponent({ stubs, filtered: true });
          await deleteAndReread([]);
        });

        it('moves focus to the clear-filters action', () => {
          expect(document.activeElement).toBe(wrapper.find('button').element);
        });
      });

      describe('when an unfiltered list renders no rows', () => {
        beforeEach(async () => {
          await createBulkComponent({ stubs });
          await deleteAndReread([]);
        });

        it('moves focus to the empty state action', () => {
          expect(document.activeElement).toBe(wrapper.find('a').element);
        });
      });

      describe('after a network error on the delete', () => {
        beforeEach(async () => {
          await createBulkComponent({ stubs });
          await toggleAll();
          await startConfirmDelete();
          await mockApollo.rejectMutation(bulkDeleteVersionsMutation, new Error('Network error'));
          await wrapper.setProps({ loading: true });
          await wrapper.setProps({ loading: false, rows: [secondVersion] });
          await nextTick();
        });

        it('moves focus to the first row checkbox', () => {
          expect(document.activeElement).toBe(wrapper.find('tbody input').element);
        });
      });

      describe('when the re-read fails', () => {
        beforeEach(async () => {
          await createBulkComponent({ stubs });
          await toggleAll();
          await confirmDelete();
          await wrapper.setProps({ loading: true });
          await wrapper.setProps({ loading: false, hasError: true, rows: [] });
          await nextTick();
        });

        it('moves focus to the error alert', () => {
          expect(document.activeElement).toBe(wrapper.findByTestId('versions-error').element);
        });
      });

      describe('after Clear all, which unmounts the bar', () => {
        beforeEach(async () => {
          await createBulkComponent({ stubs });
          await toggleAll();
          findBar().vm.$emit('clear');
          await nextTick();
          await nextTick();
        });

        it('moves focus back to the first row checkbox', () => {
          expect(findBar().props('selectedCount')).toBe(0);
          expect(document.activeElement).toBe(wrapper.find('tbody input').element);
        });
      });

      describe('before the re-read settles', () => {
        beforeEach(async () => {
          await createBulkComponent({ stubs });
          await toggleAll();
          await confirmDelete();
          await nextTick();
        });

        it('keeps focus put', () => {
          expect(document.activeElement).toBe(document.body);
        });
      });

      describe('when loading toggles with no delete', () => {
        beforeEach(async () => {
          await createBulkComponent({ stubs });
          await wrapper.setProps({ loading: true });
          await wrapper.setProps({ loading: false });
          await nextTick();
        });

        it('does not move focus', () => {
          expect(document.activeElement).toBe(document.body);
        });
      });

      describe('when focus moved elsewhere while the post-delete re-read ran', () => {
        let externalInput;

        beforeEach(async () => {
          externalInput = document.createElement('input');
          document.body.appendChild(externalInput);
          await createBulkComponent({ stubs });
          await toggleAll();
          await confirmDelete();
          await wrapper.setProps({ loading: true });
          externalInput.focus();
          await wrapper.setProps({ loading: false, rows: [secondVersion] });
          await nextTick();
        });

        afterEach(() => {
          externalInput.remove();
        });

        it('leaves focus where the user moved it', () => {
          expect(document.activeElement).toBe(externalInput);
        });
      });

      describe('when focus is still inside the closing bulk-delete dialog as the re-read settles', () => {
        let modalEl;

        beforeEach(async () => {
          modalEl = document.createElement('div');
          modalEl.id = 'artifact-registry-bulk-delete-modal';
          const confirmBtn = document.createElement('button');
          modalEl.appendChild(confirmBtn);
          document.body.appendChild(modalEl);
          await createBulkComponent({ stubs });
          await toggleAll();
          await confirmDelete();
          await wrapper.setProps({ loading: true });
          confirmBtn.focus();
          await wrapper.setProps({ loading: false, rows: [secondVersion] });
          await nextTick();
        });

        afterEach(() => {
          modalEl.remove();
        });

        it('moves focus to the first row checkbox', () => {
          expect(document.activeElement).toBe(wrapper.find('tbody input').element);
        });
      });

      describe('when the page moves to another page after the delete', () => {
        beforeEach(async () => {
          await createBulkComponent({ stubs });
          await toggleAll();
          await confirmDelete();
          await wrapper.setProps({ loading: true });
          await router.push({ query: { before: 'cursor' } });
          await wrapper.setProps({ loading: false, rows: [secondVersion] });
          await nextTick();
        });

        it('moves focus to the first row checkbox once that page renders', () => {
          expect(document.activeElement).toBe(wrapper.find('tbody input').element);
        });
      });

      describe('when the user changes the sort from another control while the post-delete re-read runs', () => {
        let externalInput;

        beforeEach(async () => {
          externalInput = document.createElement('input');
          document.body.appendChild(externalInput);
          await createBulkComponent({ stubs });
          await toggleAll();
          await confirmDelete();
          await wrapper.setProps({ loading: true });
          externalInput.focus();
          await router.push({ query: { sort: 'version_asc' } });
          await wrapper.setProps({ loading: false, rows: [secondVersion] });
          await nextTick();
        });

        afterEach(() => {
          externalInput.remove();
        });

        it('leaves focus on that control', () => {
          expect(document.activeElement).toBe(externalInput);
        });
      });
    });

    describe('on the manifests list', () => {
      const MANIFEST_READ_VARIABLES = { ...READ_VARIABLES, includeReferrers: true };
      const SKIPPED_BODY =
        'This action permanently deletes the selected manifests and all of their tags. This action cannot be undone.';

      const createManifestsComponent = (options = {}) =>
        createBulkComponent({
          format: 'DOCKER',
          rows: mockManifests,
          readVariables: MANIFEST_READ_VARIABLES,
          ...options,
        });

      const openDialog = async () => {
        findBar().vm.$emit('delete');
        await nextTick();
      };

      describe.each(['DOCKER', 'OCI'])('on a %s image, on an allowing verdict', (format) => {
        beforeEach(() => createManifestsComponent({ format, artifact: artifactFor(format) }));

        it('renders the selection bar, the dialog, and the table checkboxes', () => {
          expect(findBar().props()).toMatchObject({ family: 'containers', selectedCount: 0 });
          expect(findDialog().props()).toMatchObject({ family: 'containers', visible: false });
          expect(findManifestsTable().props('selection')).toMatchObject({ entries: [] });
        });
      });

      it('selects a checked manifest, and the header selects the rendered page only', async () => {
        await createManifestsComponent();

        await toggleRow(childManifest);

        expect(findManifestsTable().props('selection').entries).toEqual([childManifest]);

        await toggleAll();

        expect(findBar().props('selectedCount')).toBe(mockManifests.length);
      });

      it('reads the count under the view filters and the referrer preference', async () => {
        await createManifestsComponent();
        await toggleAll();

        expect(manifestCountHandler).toHaveBeenCalledTimes(1);
        expect(manifestCountHandler).toHaveBeenCalledWith({
          organizationId: ORGANIZATION_GID,
          name: 'my-repository',
          artifactId: DOCKER_IMAGE.id,
          createdBefore: READ_VARIABLES.createdBefore,
          includeReferrers: true,
        });
        expect(countHandler).not.toHaveBeenCalled();

        await mockApollo.resolveQuery(getArtifactMatchingManifestsCountQuery);

        expect(findBar().props('matchingCount')).toMatchObject({ count: 42, hasMore: false });
      });

      describe('when the count resolves null', () => {
        beforeEach(async () => {
          await createManifestsComponent();
          await toggleAll();
          await mockApollo.resolveQuery(
            getArtifactMatchingManifestsCountQuery,
            manifestCountResponse(null),
          );
        });

        it('offers nothing and alerts nothing', () => {
          expect(findBar().props('matchingCount')).toBeNull();
          expect(createAlert).not.toHaveBeenCalled();
        });
      });

      describe('selecting every matching manifest', () => {
        it('reads the selection under the view sort, filters, and referrer preference', async () => {
          await createManifestsComponent();

          await selectMatching(manifestSelectionResponse([childManifest]));

          expect(manifestSelectionHandler).toHaveBeenCalledWith({
            organizationId: ORGANIZATION_GID,
            name: 'my-repository',
            artifactId: DOCKER_IMAGE.id,
            ...MANIFEST_READ_VARIABLES,
          });
          expect(selectionHandler).not.toHaveBeenCalled();
          expect(findBar().props()).toMatchObject({
            selecting: false,
            selectedCount: 1,
          });
        });

        describe.each`
          outcome            | settle
          ${'resolves null'} | ${() => mockApollo.resolveQuery(getArtifactManifestSelectionQuery, manifestSelectionResponse(null))}
          ${'raises'}        | ${() => mockApollo.rejectQuery(getArtifactManifestSelectionQuery, new Error('Unavailable'))}
        `('when the selection read $outcome', ({ settle }) => {
          beforeEach(async () => {
            await createManifestsComponent();
            await startSelectMatching();
            await settle();
          });

          it('alerts and keeps the page selection', () => {
            expect(createAlert).toHaveBeenCalledWith(
              expect.objectContaining({
                message: 'The manifests could not be selected. Try again.',
              }),
            );
            expect(findBar().props()).toMatchObject({
              selecting: false,
              selectedCount: mockManifests.length,
            });
          });
        });
      });

      describe('the skipped-manifest warning', () => {
        describe('with a selected manifest whose named parent is outside the selection', () => {
          beforeEach(async () => {
            await createManifestsComponent();
            await toggleRow(childManifest);
            await openDialog();
          });

          it('is predicted', () => {
            expect(findDialog().props()).toMatchObject({ visible: true, skipsManifests: true });
          });
        });

        describe('with every parent a selected manifest names also selected', () => {
          beforeEach(async () => {
            await createManifestsComponent();
            await toggleRow(childManifest);
            await toggleRow(indexManifest);
            await openDialog();
          });

          it('is not predicted', () => {
            expect(findDialog().props()).toMatchObject({ count: 2, skipsManifests: false });
          });
        });

        describe('with a selected manifest whose parents preview is null', () => {
          beforeEach(async () => {
            const orphan = { ...childManifest, parentsPreview: null };
            await createManifestsComponent({ rows: [indexManifest, orphan] });
            await toggleRow(orphan);
            await openDialog();
          });

          it('is not predicted', () => {
            expect(findDialog().props('skipsManifests')).toBe(false);
          });
        });

        describe('with a matching selection', () => {
          beforeEach(async () => {
            await createManifestsComponent();
            await selectMatching(manifestSelectionResponse([childManifest]));
            await openDialog();
          });

          it('is predicted from the parents the selection read', () => {
            expect(findDialog().props()).toMatchObject({ count: 1, skipsManifests: true });
          });

          // The read skips the cache, so a mocked response would carry the field even if the
          // document stopped asking for it.
          it('asks the selection for each manifest digest and parents', () => {
            const document = print(getArtifactManifestSelectionQuery);

            expect(document).toMatch(/nodes \{\s+id\s+digest\s+parentsPreview\s+\}/);
          });
        });
      });

      describe('the mounted dialog', () => {
        const stubs = {
          BulkDeleteModal,
          ConfirmDangerModal,
          // The real GlModal renders its content only once shown.
          GlModal: stubComponent(GlModal),
        };

        const findWarning = () => findDialog().findComponent(GlAlert);
        const findBody = () => findDialog().find('[data-testid="confirm-danger-warning"]');

        describe('with a selected manifest whose named parent is outside the selection', () => {
          beforeEach(async () => {
            await createManifestsComponent({ stubs });
            await toggleRow(childManifest);
            await openDialog();
          });

          it('warns that some manifests will be skipped, and names no count', () => {
            expect(findWarning().props('title')).toBe("Some manifests won't be deleted");
            expect(findWarning().text()).toBe(
              'Manifests that belong to an unselected index will be skipped. To delete them, select or delete their parent index first.',
            );
            expect(findBody().text()).toBe(SKIPPED_BODY);
          });
        });

        describe('with every named parent also selected', () => {
          beforeEach(async () => {
            await createManifestsComponent({ stubs });
            await toggleRow(childManifest);
            await toggleRow(indexManifest);
            await openDialog();
          });

          it('names the count, with no warning', () => {
            expect(findWarning().exists()).toBe(false);
            expect(findBody().text()).toBe(
              'This action permanently deletes 2 manifests and all of their tags. This action cannot be undone.',
            );
          });
        });
      });

      it('sends one mutation naming the selected digests, in the selection order', async () => {
        await createManifestsComponent();
        await toggleRow(childManifest);
        await toggleRow(indexManifest);

        await confirmDelete();

        expect(manifestMutationHandler).toHaveBeenCalledTimes(1);
        expect(manifestMutationHandler).toHaveBeenCalledWith({
          input: {
            name: 'my-repository',
            imageId: DOCKER_IMAGE.id,
            ids: [indexManifest.digest, childManifest.digest],
          },
        });
        expect(mutationHandler).not.toHaveBeenCalled();
      });

      describe('after the delete', () => {
        it.each`
          deletedCount | notice
          ${2}         | ${'2 manifests deleted.'}
          ${null}      | ${'The selected manifests were deleted, except any that other manifests reference.'}
        `(
          'notices $notice, clears the selection, and asks for a re-read of the page',
          async ({ deletedCount, notice }) => {
            await createManifestsComponent();
            await toggleAll();

            await confirmDelete(manifestMutationResponse({ deletedCount }));

            expect(toast.show).toHaveBeenCalledWith(notice);
            expect(findBar().props('selectedCount')).toBe(0);
            expect(wrapper.emitted('bulk-delete-settled')).toEqual([
              [{ selectionType: 'page', outcomeKnown: true }],
            ]);
          },
        );

        it('deletes every manifest the matching selection read, and says so for the re-read', async () => {
          await createManifestsComponent();
          await selectMatching();

          await confirmDelete();

          expect(manifestMutationHandler).toHaveBeenCalledWith({
            input: {
              name: 'my-repository',
              imageId: DOCKER_IMAGE.id,
              ids: mockManifests.map(({ digest }) => digest),
            },
          });
          expect(wrapper.emitted('bulk-delete-settled')).toEqual([
            [{ selectionType: 'matching', outcomeKnown: true }],
          ]);
        });

        it('renders a payload error and keeps the selection, with no re-read', async () => {
          await createManifestsComponent();
          await toggleAll();

          await confirmDelete(
            manifestMutationResponse({ deletedCount: null, errors: ['Not found.'] }),
          );

          expect(createAlert).toHaveBeenCalledWith({ message: 'Not found.' });
          expect(findBar().props('selectedCount')).toBe(mockManifests.length);
          expect(wrapper.emitted('bulk-delete-settled')).toBeUndefined();
        });

        describe('when a reused route moves to a package while the delete runs', () => {
          beforeEach(async () => {
            await createManifestsComponent();
            await toggleAll();
            await startConfirmDelete();
            await wrapper.setProps({
              format: 'MAVEN',
              artifact: MAVEN_PACKAGE,
              rows: mockVersions,
            });
            await mockApollo.resolveMutation(bulkDeleteManifestsMutation);
          });

          it('words the notice for manifests', () => {
            expect(toast.show).toHaveBeenCalledWith('2 manifests deleted.');
          });
        });
      });

      it('clears the selection after a manifest is deleted through its own menu', async () => {
        await createManifestsComponent();
        await toggleAll();

        findManifestsTable().vm.$emit('delete-accepted');
        await nextTick();

        expect(findBar().props('selectedCount')).toBe(0);
        expect(wrapper.emitted('delete-accepted')).toHaveLength(1);
      });

      it('moves focus to the first row checkbox once the re-read after a delete renders', async () => {
        await createManifestsComponent({
          stubs: {
            // Renders a real checkbox per row for focus to land on.
            ManifestsTable: {
              props: ['manifests'],
              template:
                '<table><tbody><tr v-for="row in manifests" :key="row.digest"><td><input type="checkbox" /></td></tr></tbody></table>',
            },
          },
        });
        await toggleAll();
        await confirmDelete();

        await wrapper.setProps({ loading: true });
        await wrapper.setProps({ loading: false, rows: [childManifest] });
        await nextTick();

        expect(document.activeElement).toBe(wrapper.find('tbody input').element);
      });
    });
  });
});
