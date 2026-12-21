import {
  GlAlert,
  GlDisclosureDropdown,
  GlKeysetPagination,
  GlSearchBoxByClick,
  GlSkeletonLoader,
} from '@gitlab/ui';
import { isUndefined, omitBy } from 'lodash-es';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import detailFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_detail.query.graphql.json';
import imagesFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_images.query.graphql.json';
import packagesFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_packages.query.graphql.json';
import npmPackagesFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_packages.npm.query.graphql.json';
import goPackagesFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_packages.go.query.graphql.json';
import debianPackagesFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_packages.debian.query.graphql.json';
import rpmPackagesFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_packages.rpm.query.graphql.json';
import upstreamFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_upstream_repositories.query.graphql.json';
import containerUpstreamFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_upstream_repositories.container.query.graphql.json';
import statisticsFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_statistics.query.graphql.json';
import containerStatisticsFixture from 'test_fixtures/ee/graphql/packages_and_registries/artifact_registry/graphql/queries/get_repository_statistics.container.query.graphql.json';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective } from 'helpers/vue_mock_directive';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import { stubComponent } from 'helpers/stub_component';
import { typePolicies as globalTypePolicies } from '~/lib/graphql';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import BaseLayout from '~/vue_shared/components/base_layout.vue';
import DetailLayout from '~/vue_shared/components/detail_layout.vue';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import NotFound from 'ee/packages_and_registries/artifact_registry/components/not_found.vue';
import {
  GRAPHQL_PAGE_SIZE,
  REPOSITORY_KIND_HOSTED,
  REPOSITORY_KIND_REMOTE,
  REPOSITORY_KIND_VIRTUAL,
} from 'ee/packages_and_registries/artifact_registry/constants';
import { typePolicies as artifactRegistryTypePolicies } from 'ee/packages_and_registries/artifact_registry/graphql/cache_config';
import clearRepositoryCacheMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/clear_repository_cache.mutation.graphql';
import getRegistryPermissionsQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_registry_permissions.query.graphql';
import getRepositoryDetailQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_detail.query.graphql';
import getRepositoryImagesQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_images.query.graphql';
import getRepositoryPackagesQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_packages.query.graphql';
import getSearchedRepositoryPackagesQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_searched_repository_packages.query.graphql';
import getRepositoryStatisticsQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_statistics.query.graphql';
import getRepositoryUpstreamRepositoriesQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_repository_upstream_repositories.query.graphql';
import AccessSidePanel from 'ee/packages_and_registries/artifact_registry/repositories/detail/access/access_side_panel.vue';
import ArtifactsNoMatchState from 'ee/packages_and_registries/artifact_registry/repositories/detail/artifacts_no_match_state.vue';
import ArtifactsSection from 'ee/packages_and_registries/artifact_registry/repositories/detail/artifacts_section.vue';
import SigningKeyRotationActionModal from 'ee/packages_and_registries/artifact_registry/repositories/detail/signing_key_rotation_action_modal.vue';
import SigningKeyRotationDrawer from 'ee/packages_and_registries/artifact_registry/repositories/detail/signing_key_rotation_drawer.vue';
import SigningKeySection from 'ee/packages_and_registries/artifact_registry/repositories/detail/signing_key_section.vue';
import RepositoryActions from 'ee/packages_and_registries/artifact_registry/repositories/detail/repository_actions.vue';
import RepositoryDetail from 'ee/packages_and_registries/artifact_registry/repositories/detail/repository_detail.vue';
import RepositoryHeading from 'ee/packages_and_registries/artifact_registry/repositories/detail/repository_heading.vue';
import RepositorySidebar from 'ee/packages_and_registries/artifact_registry/repositories/detail/repository_sidebar.vue';
import SetupDrawer from 'ee/packages_and_registries/artifact_registry/repositories/detail/setup_instructions/setup_drawer.vue';
import UpstreamRepositoriesEmptyState from 'ee/packages_and_registries/artifact_registry/repositories/detail/upstream_repositories_empty_state.vue';
import UpstreamRepositoriesTable from 'ee/packages_and_registries/artifact_registry/repositories/detail/upstream_repositories_table.vue';
import { createRouter } from 'ee/packages_and_registries/artifact_registry/router';
import { isContainerFormat } from 'ee/packages_and_registries/artifact_registry/utils';
import {
  BASE_PATH,
  CLIENT_BASE_URL,
  FIRST_PAGE_END_CURSOR,
  ORGANIZATION_GID,
  SECOND_PAGE_START_CURSOR,
  SLUG,
  REPOSITORY_ID,
  mockClearRepositoryCacheResponse,
  mockDeniedNamespacePermissions,
  mockDeniedRepositoryPermissions,
  mockEmptyImagePage,
  mockEmptyPackagePage,
  mockFirstImagePage,
  mockFullUpstreamRepositories,
  mockImagePage,
  mockNamespacePermissions,
  mockRegistryPermissionsResponse,
  mockRemoteSettings,
  mockRepository,
  mockRepositoryPermissions,
  mockRpmPackagePage,
  mockSearchedRpmPackagePage,
  mockSecondImagePage,
} from '../../mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const REPOSITORY_NAME = mockRepository.name;

// From the generated fixture rather than a transcription of it, so a change to the schema's
// field set fails here rather than drifting. The format is overridden per example, because it
// decides which artifact connection the page then reads, and the kind because it decides the
// shape the table renders that connection in.
const serverRepository = (format = 'MAVEN', kind = REPOSITORY_KIND_HOSTED, overrides = {}) => ({
  ...detailFixture.data.organization.artifactCentralRepository,
  format,
  kind,
  ...overrides,
});

const organizationResponse = (repository) => ({
  data: {
    organization: {
      __typename: 'Organization',
      id: ORGANIZATION_GID,
      artifactCentralRepository: repository,
    },
  },
});

const serverImagePage = imagesFixture.data.organization.artifactCentralRepository.images;

const serverPackagePage = packagesFixture.data.organization.artifactCentralRepository.packages;

const serverNpmPackagePage =
  npmPackagesFixture.data.organization.artifactCentralRepository.packages;

const serverGoPackagePage = goPackagesFixture.data.organization.artifactCentralRepository.packages;
const serverDebianPackagePage =
  debianPackagesFixture.data.organization.artifactCentralRepository.packages;
const serverRpmPackagePage =
  rpmPackagesFixture.data.organization.artifactCentralRepository.packages;

const serverUpstreamList =
  upstreamFixture.data.organization.artifactCentralRepository.upstreamRepositories;

const serverContainerUpstreamList =
  containerUpstreamFixture.data.organization.artifactCentralRepository.upstreamRepositories;

const statisticsRepository = statisticsFixture.data.organization.artifactCentralRepository;

const serverStatistics = statisticsRepository.statistics;

const serverContainerStatistics =
  containerStatisticsFixture.data.organization.artifactCentralRepository.statistics;

const statisticsResponse = (statistics, name = REPOSITORY_NAME) =>
  organizationResponse({ ...statisticsRepository, name, statistics });

const statisticsRepositoryHandler = (statistics = serverStatistics) =>
  jest.fn(({ name }) => statisticsResponse(statistics, name));

const ARTIFACT_CONNECTION = {
  DOCKER: serverImagePage,
  OCI: serverImagePage,
  GO: serverGoPackagePage,
  MAVEN: serverPackagePage,
  NPM: serverNpmPackagePage,
  DEBIAN: serverDebianPackagePage,
  RPM: serverRpmPackagePage,
};

// Echoes the name it was asked for, which makes the repository a read addresses legible.
const artifactRepositoryHandler = (format, connection = ARTIFACT_CONNECTION[format]) =>
  jest.fn(({ name }) =>
    organizationResponse({
      __typename: 'ArtifactCentralRepositoryDetails',
      id: REPOSITORY_ID,
      name,
      format,
      ...(isContainerFormat(format) ? { images: connection } : { packages: connection }),
    }),
  );

const upstreamRepositoryHandler = (
  kind = REPOSITORY_KIND_VIRTUAL,
  upstreamRepositories = serverUpstreamList,
) =>
  jest.fn(({ name }) =>
    organizationResponse({
      __typename: 'ArtifactCentralRepositoryDetails',
      id: REPOSITORY_ID,
      name,
      kind,
      upstreamRepositories,
    }),
  );

describe('ArtifactRegistryRepositoryDetail', () => {
  let wrapper;
  let router;
  let mockApollo;

  const findHeaderSkeleton = () => wrapper.findComponent(GlSkeletonLoader);
  const findAlert = () => wrapper.findComponent(GlAlert);
  const findStatisticsAlert = () => wrapper.findComponentByTestId('statistics-error');
  const findNotFound = () => wrapper.findComponent(NotFound);
  const findHeading = () => wrapper.findByTestId('page-heading');
  const findName = () => wrapper.findByTestId('repository-name');
  const findSetupButton = () => wrapper.findByTestId('setup-instructions');
  const findMainColumn = () => wrapper.findByTestId('detail-layout-content');
  const findSidebar = () => wrapper.findByTestId('detail-layout-sidebar');
  const findArtifactsSection = () => wrapper.findComponent(ArtifactsSection);
  const findSidebarComponent = () => wrapper.findComponent(RepositorySidebar);
  const findPagination = () => wrapper.findComponent(GlKeysetPagination);
  const findAnnouncement = () => wrapper.findByTestId('artifacts-announcement');

  // A variable the page leaves out arrives as an absent key, and one it passes as undefined as
  // a key holding undefined. Dropping those makes both comparable whole, so an unexpected
  // variable or argument fails rather than passing a partial match.
  const lastQueryVariables = (handler) => omitBy(handler.mock.calls.at(-1)[0], isUndefined);

  const createComponent = async ({
    format = 'MAVEN',
    kind = REPOSITORY_KIND_HOSTED,
    connection = ARTIFACT_CONNECTION[format],
    detailHandler = jest
      .fn()
      .mockResolvedValue(organizationResponse(serverRepository(format, kind))),
    artifactHandler = artifactRepositoryHandler(format, connection),
    searchedArtifactHandler = artifactHandler,
    upstreamRepositories = serverUpstreamList,
    upstreamHandler = upstreamRepositoryHandler(kind, upstreamRepositories),
    statisticsHandler = statisticsRepositoryHandler(
      isContainerFormat(format) ? serverContainerStatistics : serverStatistics,
    ),
    clearCacheHandler = jest.fn().mockResolvedValue(mockClearRepositoryCacheResponse()),
    registryHandler = jest.fn().mockResolvedValue(mockRegistryPermissionsResponse()),
    path = `/${REPOSITORY_NAME}`,
    query = {},
    provide = {},
    mountFn = shallowMountExtended,
    stubs = {},
    attachTo,
  } = {}) => {
    router = createRouter(BASE_PATH);
    await router.push({ path, query });

    mockApollo = createMockApollo(
      [
        [getRepositoryDetailQuery, detailHandler],
        [getRepositoryImagesQuery, artifactHandler],
        [getRepositoryPackagesQuery, artifactHandler],
        [getSearchedRepositoryPackagesQuery, searchedArtifactHandler],
        [getRepositoryUpstreamRepositoriesQuery, upstreamHandler],
        [getRepositoryStatisticsQuery, statisticsHandler],
        [clearRepositoryCacheMutation, clearCacheHandler],
        [getRegistryPermissionsQuery, registryHandler],
      ],
      {},
      // The mock cache is built from whatever options it is handed rather than from a merge,
      // so passing the view's own policies alone would drop every global one. Handing it the
      // view's connection policy puts the cursor-agnostic cache key under test.
      {
        typePolicies: { ...globalTypePolicies, ...artifactRegistryTypePolicies },
      },
    );

    wrapper = mountFn(RepositoryDetail, {
      router,
      apolloProvider: mockApollo,
      provide: {
        organizationGid: ORGANIZATION_GID,
        slug: SLUG,
        clientBaseUrl: CLIENT_BASE_URL,
        ...provide,
      },
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
      stubs: { BaseLayout, DetailLayout, PageHeading, RepositoryHeading, ...stubs },
      attachTo,
    });

    await nextTick();
  };

  const createResolvedComponent = async (options) => {
    await createComponent(options);
    await waitForPromises();
  };

  it('reads the repository the route names, so a shared URL opens that repository', async () => {
    const detailHandler = jest
      .fn()
      .mockResolvedValue(organizationResponse(serverRepository('MAVEN')));

    await createResolvedComponent({ detailHandler, path: '/payment-core' });

    expect(lastQueryVariables(detailHandler)).toStrictEqual({
      organizationId: ORGANIZATION_GID,
      name: 'payment-core',
    });
  });

  describe('while the detail query is in flight', () => {
    beforeEach(async () => {
      await createComponent({ detailHandler: jest.fn().mockReturnValue(new Promise(() => {})) });
    });

    it('renders the header skeleton, so the page reads as the shape it is about to be', () => {
      expect(findHeaderSkeleton().exists()).toBe(true);
    });

    it('renders no heading, because there is nothing yet to name the repository with', () => {
      expect(findHeading().exists()).toBe(false);
    });

    it('renders neither page region, so an in-flight query is not mistaken for a result', () => {
      expect(findMainColumn().exists()).toBe(false);
      expect(findSidebar().exists()).toBe(false);
    });

    it('renders neither the not-found state nor an error', () => {
      expect(findNotFound().exists()).toBe(false);
      expect(findAlert().exists()).toBe(false);
    });
  });

  describe('when the repository loads', () => {
    beforeEach(async () => {
      await createResolvedComponent();
    });

    it('lays out the main column and the sidebar the page regions fill', () => {
      expect(findMainColumn().exists()).toBe(true);
      expect(findSidebar().exists()).toBe(true);
    });

    it('names the page after the repository the read resolved', () => {
      expect(findName().text()).toBe(REPOSITORY_NAME);
    });

    it('hands the sidebar the same repository, so the two cannot disagree', () => {
      expect(findSidebarComponent().props('repository')).toEqual(serverRepository());
    });

    it('hands the sidebar the verdicts the read resolved', () => {
      expect(findSidebarComponent().props('permissions')).toEqual(
        serverRepository().userPermissions,
      );
    });

    it('renders the sidebar inside the sidebar column, not loose on the page', () => {
      expect(findSidebar().findComponent(RepositorySidebar).exists()).toBe(true);
    });

    it('renders no loading affordance, not-found state, or error', () => {
      expect(findHeaderSkeleton().exists()).toBe(false);
      expect(findNotFound().exists()).toBe(false);
      expect(findAlert().exists()).toBe(false);
    });

    it('renders the artifacts section in the main column, not loose on the page', () => {
      expect(findMainColumn().findComponent(ArtifactsSection).exists()).toBe(true);
    });
  });

  describe('the header', () => {
    const findRepositoryHeading = () => wrapper.findComponent(RepositoryHeading);
    const findDescription = () => wrapper.findByTestId('repository-description');
    const findActionArea = () => wrapper.findByTestId('page-heading-actions');
    const findActions = () => findActionArea().findComponent(RepositoryActions);
    const findEditButton = () => wrapper.findByTestId('edit-repository');
    const findSetupDrawer = () => wrapper.findComponent(SetupDrawer);

    const createHeaderComponent = (overrides = {}, options = {}) => {
      const { format = 'MAVEN', kind = REPOSITORY_KIND_HOSTED } = overrides;
      const repository = serverRepository(format, kind, overrides);

      return createResolvedComponent({
        format,
        kind,
        detailHandler: jest.fn().mockResolvedValue(organizationResponse(repository)),
        mountFn: mountExtended,
        stubs: {
          ArtifactsSection: true,
          RepositoryActions: true,
          RepositorySidebar: true,
          SetupDrawer: true,
        },
        ...options,
      });
    };

    const createRemoteComponent = (overrides = {}, options = {}) =>
      createHeaderComponent(
        { kind: REPOSITORY_KIND_REMOTE, settings: mockRemoteSettings, ...overrides },
        options,
      );

    it('hands the heading the repository the read resolved', async () => {
      await createHeaderComponent();

      expect(findRepositoryHeading().props('repository')).toEqual(serverRepository());
    });

    it('renders the actions in the heading action area, not loose in the header', async () => {
      await createHeaderComponent();

      expect(findActions().exists()).toBe(true);
      expect(findActions().props('repository')).toEqual(serverRepository());
    });

    it('hands the actions the verdicts the read resolved', async () => {
      await createHeaderComponent();

      expect(findActions().props('permissions')).toEqual(serverRepository().userPermissions);
    });

    describe('the edit button', () => {
      beforeEach(async () => {
        await createHeaderComponent({ name: 'payment-core' }, { path: '/payment-core' });
      });

      it('renders in the heading action area, before the kebab', () => {
        expect(findActionArea().exists()).toBe(true);
        expect(findEditButton().exists()).toBe(true);
        expect(findEditButton().element.nextElementSibling).toBe(findActions().element);
      });

      it('links to the edit view for the repository the page names', () => {
        expect(findEditButton().attributes('href')).toBe(`${BASE_PATH}/payment-core/edit`);
      });

      it('is labelled Edit', () => {
        expect(findEditButton().text()).toBe('Edit');
      });
    });

    describe('the update verdict', () => {
      describe('when it allows', () => {
        beforeEach(async () => {
          await createHeaderComponent({ userPermissions: mockRepositoryPermissions() });
        });

        it('renders the edit button', () => {
          expect(findEditButton().exists()).toBe(true);
        });
      });

      describe('when it denies', () => {
        beforeEach(async () => {
          await createHeaderComponent({
            userPermissions: mockRepositoryPermissions({ updateRepository: false }),
          });
        });

        it('renders no edit button', () => {
          expect(findEditButton().exists()).toBe(false);
        });

        it('keeps the rest of the action area', () => {
          expect(findSetupButton().exists()).toBe(true);
          expect(findActions().exists()).toBe(true);
        });
      });

      describe('when it allows but the registry is read-only', () => {
        beforeEach(async () => {
          await createHeaderComponent({}, { provide: { isRegistryReadOnly: true } });
        });

        it('renders no edit button', () => {
          expect(findEditButton().exists()).toBe(false);
        });

        it('keeps the rest of the action area', () => {
          expect(findSetupButton().exists()).toBe(true);
          expect(findActions().exists()).toBe(true);
        });
      });
    });

    describe('the setup instructions button', () => {
      it.each([REPOSITORY_KIND_HOSTED, REPOSITORY_KIND_REMOTE])(
        'renders on a %s repository',
        async (kind) => {
          await createHeaderComponent({
            kind,
            settings: kind === REPOSITORY_KIND_REMOTE ? mockRemoteSettings : null,
          });

          expect(findSetupButton().exists()).toBe(true);
          expect(findSetupButton().text()).toBe('Setup instructions');
        },
      );

      describe('when no client base URL is provided', () => {
        beforeEach(async () => {
          await createHeaderComponent({}, { provide: { clientBaseUrl: null } });
        });

        it('is left out, the rest of the header intact', () => {
          expect(findSetupButton().exists()).toBe(false);
          expect(findEditButton().exists()).toBe(true);
        });
      });

      describe('when the repository holds no artifacts', () => {
        it('is left out on a hosted repository, whose empty state carries the steps inline', async () => {
          await createHeaderComponent(
            { format: 'DOCKER', kind: REPOSITORY_KIND_HOSTED },
            { connection: mockEmptyImagePage },
          );

          expect(findSetupButton().exists()).toBe(false);
          expect(findEditButton().exists()).toBe(true);
        });

        it('is left out on a remote repository, whose empty state carries the steps inline', async () => {
          await createRemoteComponent({ format: 'DOCKER' }, { connection: mockEmptyImagePage });

          expect(findSetupButton().exists()).toBe(false);
        });
      });

      it('stays on a hosted repository that holds artifacts', async () => {
        await createHeaderComponent({ kind: REPOSITORY_KIND_HOSTED });

        expect(findSetupButton().exists()).toBe(true);
      });

      describe('the drawer it owns', () => {
        beforeEach(async () => {
          await createRemoteComponent({ format: 'NPM' });
        });

        it('hands the drawer the repository it instructs for', () => {
          expect(findSetupDrawer().props()).toMatchObject({
            name: REPOSITORY_NAME,
            format: 'NPM',
            kind: REPOSITORY_KIND_REMOTE,
          });
        });

        it('stays closed until the button is pressed', () => {
          expect(findSetupDrawer().props('open')).toBe(false);
        });

        describe('when the button is pressed', () => {
          beforeEach(async () => {
            await findSetupButton().trigger('click');
          });

          it('opens', () => {
            expect(findSetupDrawer().props('open')).toBe(true);
          });
        });

        describe('when the drawer reports it was dismissed', () => {
          beforeEach(async () => {
            await findSetupButton().trigger('click');
            findSetupDrawer().vm.$emit('close');
            await nextTick();
          });

          it('closes again', () => {
            expect(findSetupDrawer().props('open')).toBe(false);
          });
        });
      });
    });

    describe('the access panel', () => {
      let detailHandler;

      const findAccessPanel = () => wrapper.findComponent(AccessSidePanel);
      const findActionsToggle = () =>
        findActions().findComponent(GlDisclosureDropdown).find('button').element;

      beforeEach(async () => {
        detailHandler = jest
          .fn()
          .mockResolvedValue(
            organizationResponse(
              serverRepository('MAVEN', REPOSITORY_KIND_HOSTED, { name: 'payment-core' }),
            ),
          );

        await createHeaderComponent(
          { name: 'payment-core' },
          {
            path: '/payment-core',
            attachTo: document.body,
            detailHandler,
            stubs: {
              AccessSidePanel: stubComponent(AccessSidePanel, { methods: { focus: jest.fn() } }),
              ArtifactsSection: true,
              RepositorySidebar: true,
              SetupDrawer: true,
            },
          },
        );
      });

      it('hands the panel the repository it manages access for, with its verdicts', () => {
        expect(findAccessPanel().props()).toMatchObject({
          repositoryId: detailFixture.data.organization.artifactCentralRepository.id,
          repositoryName: 'payment-core',
          permissions: serverRepository().userPermissions,
        });
      });

      it('stays closed until the kebab asks for it', () => {
        expect(findAccessPanel().props('open')).toBe(false);
      });

      describe('when the kebab asks for it', () => {
        beforeEach(async () => {
          findActions().vm.$emit('manage-access');
          await nextTick();
        });

        it('opens', () => {
          expect(findAccessPanel().props('open')).toBe(true);
        });
      });

      describe('when the panel reports the viewer changed their own role', () => {
        let callsBefore;

        beforeEach(async () => {
          callsBefore = detailHandler.mock.calls.length;

          findAccessPanel().vm.$emit('own-role-changed');
          await waitForPromises();
        });

        it('re-reads the repository', () => {
          expect(callsBefore).toBe(1);
          expect(detailHandler).toHaveBeenCalledTimes(2);
        });
      });

      describe('tracking', () => {
        const { bindInternalEventDocument } = useMockInternalEventsTracking();

        const openPanel = async () => {
          findActions().vm.$emit('manage-access');
          await nextTick();
        };

        it('tracks opening the panel, and not choosing it again while it is open', async () => {
          const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

          await openPanel();
          await openPanel();

          expect(trackEventSpy).toHaveBeenCalledTimes(1);
          expect(trackEventSpy).toHaveBeenCalledWith(
            'open_artifact_registry_manage_access',
            {},
            undefined,
          );
        });

        describe('when the panel was closed', () => {
          beforeEach(async () => {
            await openPanel();
            findAccessPanel().vm.$emit('close');
            await nextTick();
          });

          it('tracks the next open again', async () => {
            const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

            await openPanel();

            expect(trackEventSpy).toHaveBeenCalledTimes(2);
          });
        });
      });

      describe('when the panel reports it was closed', () => {
        beforeEach(async () => {
          findActions().vm.$emit('manage-access');
          await nextTick();

          findAccessPanel().vm.$emit('close');
          await nextTick();
        });

        it('closes the panel', () => {
          expect(findAccessPanel().props('open')).toBe(false);
        });

        it('returns focus to the kebab toggle', () => {
          expect(findActionsToggle()).not.toBeNull();
          expect(document.activeElement).toBe(findActionsToggle());
        });
      });
    });

    describe('choosing Manage access from the kebab', () => {
      let portalTarget;
      let toggleFocus;

      const findPanel = () => document.querySelector('[data-testid="access-side-panel"]');

      const chooseManageAccess = async () => {
        const toggle = findActions().findComponent(GlDisclosureDropdown).find('button');
        await toggle.trigger('click');
        await waitForPromises();
        toggleFocus = jest.spyOn(toggle.element, 'focus');

        const item = findActions().find('[data-testid="manage-access"] button').element;
        item.focus();
        // Vue 3 ignores a bubbled event stamped in the same millisecond its listener was attached,
        // and open and click happen in the same millisecond here
        const dateNowSpy = jest.spyOn(Date, 'now').mockReturnValue(Date.now() + 1);
        item.click();
        dateNowSpy.mockRestore();
        await waitForPromises();
      };

      beforeEach(async () => {
        portalTarget = document.createElement('div');
        portalTarget.id = 'contextual-panel-portal';
        document.body.appendChild(portalTarget);

        await createHeaderComponent(
          { name: 'payment-core' },
          {
            path: '/payment-core',
            attachTo: document.body,
            provide: { glFeatures: { artifactRegistryRepositoryRoleManagementUi: true } },
            stubs: { ArtifactsSection: true, RepositorySidebar: true, SetupDrawer: true },
          },
        );

        await chooseManageAccess();
      });

      afterEach(() => {
        portalTarget.remove();
      });

      it('moves focus into the panel after the dropdown returns focus to its toggle', () => {
        expect(toggleFocus).toHaveBeenCalled();
        expect(findPanel()).not.toBeNull();
        expect(document.activeElement).toBe(findPanel());
      });

      describe('when chosen again', () => {
        beforeEach(async () => {
          await chooseManageAccess();
        });

        it('moves focus back into the open panel', () => {
          expect(toggleFocus).toHaveBeenCalled();

          expect(document.activeElement).toBe(findPanel());
        });
      });
    });

    describe('the description', () => {
      it('renders the repository description', async () => {
        await createHeaderComponent({ description: 'Artifacts for the payments monorepo' });

        expect(findDescription().text()).toBe('Artifacts for the payments monorepo');
      });

      describe('when the repository has none', () => {
        beforeEach(async () => {
          await createHeaderComponent({ description: null });
        });

        it('is left out, and the rest of the header still renders', () => {
          expect(findDescription().exists()).toBe(false);
          expect(findName().exists()).toBe(true);
        });
      });
    });

    describe('the signing key', () => {
      const findSigningKeySection = () => wrapper.findComponent(SigningKeySection);
      const rpmSettings = {
        __typename: 'ArtifactCentralRpmSettingsDetails',
        signingKeyId: 'key-1',
        signingKeyFingerprint: '978E4558B3AB8B882ABC96A6F0EBA7F48E1FD8F0',
        signingKey: {
          __typename: 'ArtifactCentralRpmSigningKey',
          id: 'key-1',
          publicKey:
            '-----BEGIN PGP PUBLIC KEY BLOCK-----\n\nmQINBGrelease\n-----END PGP PUBLIC KEY BLOCK-----\n',
        },
        secondarySigningKeyId: null,
        secondarySigningKeyFingerprint: null,
        secondarySigningKey: null,
      };
      const withRpmUi = { provide: { glFeatures: { artifactRegistryGoDebianRpm: true } } };

      describe('for a hosted RPM repository with a key', () => {
        beforeEach(async () => {
          await createHeaderComponent({ format: 'RPM', description: null, rpmSettings }, withRpmUi);
        });

        it('shows the key in the header, with the key URL', () => {
          expect(findSigningKeySection().props()).toEqual({
            settings: rpmSettings,
            keyUrl:
              'https://artifact-registry.example.com/acme/rpm/my-repository/repodata/repomd.xml.key',
          });
        });

        it('shows no description', () => {
          expect(findDescription().exists()).toBe(false);
        });
      });

      describe('for a repository with a description', () => {
        beforeEach(async () => {
          await createHeaderComponent(
            { format: 'RPM', description: 'RPM packages', rpmSettings },
            withRpmUi,
          );
        });

        it('shows the description and then the key', () => {
          expect(findDescription().text()).toBe('RPM packages');
          expect(
            findDescription().element.compareDocumentPosition(findSigningKeySection().element),
          ).toBe(Node.DOCUMENT_POSITION_FOLLOWING);
        });
      });

      describe('for a repository with no signing key', () => {
        beforeEach(async () => {
          await createHeaderComponent({ format: 'MAVEN' }, withRpmUi);
        });

        it('shows no key', () => {
          expect(findSigningKeySection().exists()).toBe(false);
        });
      });

      describe('for a hosted Debian repository with a key', () => {
        const debianSettings = {
          __typename: 'ArtifactCentralDebianSettings',
          signingKeyId: 'key-1',
          signingKeyFingerprint: '978E4558B3AB8B882ABC96A6F0EBA7F48E1FD8F0',
          secondarySigningKeyId: null,
          secondarySigningKeyFingerprint: null,
        };

        beforeEach(async () => {
          await createHeaderComponent(
            { format: 'DEBIAN', description: null, debianSettings },
            {
              provide: {
                glFeatures: { artifactRegistryGoDebianRpm: true },
              },
            },
          );
        });

        it('shows the key in the header, with the key.asc URL', () => {
          expect(findSigningKeySection().props()).toEqual({
            settings: debianSettings,
            keyUrl: 'https://artifact-registry.example.com/acme/debian/my-repository/key.asc',
          });
        });
      });

      describe('for a hosted Debian repository during a key rotation', () => {
        const debianSettings = {
          __typename: 'ArtifactRegistryDebianSettings',
          signingKeyId: 'key-1',
          signingKeyFingerprint: '978E4558B3AB8B882ABC96A6F0EBA7F48E1FD8F0',
          secondarySigningKeyId: 'key-2',
          secondarySigningKeyFingerprint: '60019DEE178AF12A5D68DD933B3BAD9997821172',
        };

        beforeEach(async () => {
          await createHeaderComponent(
            { format: 'DEBIAN', description: null, debianSettings },
            {
              provide: {
                glFeatures: { artifactRegistryGoDebianRpm: true },
              },
            },
          );
        });

        it('hands the header both keys', () => {
          expect(findSigningKeySection().props('settings')).toEqual(debianSettings);
        });
      });

      describe('rotation', () => {
        let registryHandler;

        const focusToggle = jest.fn();
        const findRotationDrawer = () => wrapper.findComponent(SigningKeyRotationDrawer);
        const findRotationModal = () => wrapper.findComponent(SigningKeyRotationActionModal);
        const rotatingSettings = {
          ...rpmSettings,
          secondarySigningKeyId: 'key-2',
          secondarySigningKeyFingerprint: '60019DEE178AF12A5D68DD933B3BAD9997821172',
        };

        const createRotationComponent = ({
          settings = rpmSettings,
          verdicts = mockNamespacePermissions(),
          repositoryVerdicts = mockRepositoryPermissions(),
          provide = {},
        } = {}) => {
          registryHandler = jest.fn().mockResolvedValue(mockRegistryPermissionsResponse(verdicts));

          return createHeaderComponent(
            {
              format: 'RPM',
              description: null,
              rpmSettings: settings,
              userPermissions: repositoryVerdicts,
            },
            {
              registryHandler,
              provide: { glFeatures: { artifactRegistryGoDebianRpm: true }, ...provide },
              stubs: {
                ArtifactsSection: true,
                RepositoryActions: stubComponent(RepositoryActions, { methods: { focusToggle } }),
                RepositorySidebar: true,
                SetupDrawer: true,
                SigningKeyRotationDrawer: true,
                SigningKeyRotationActionModal: true,
              },
            },
          );
        };

        describe('for an Artifact Admin', () => {
          beforeEach(async () => {
            await createRotationComponent();
          });

          it('reads the namespace verdicts', () => {
            expect(registryHandler).toHaveBeenCalledWith({ organizationId: ORGANIZATION_GID });
          });

          it('offers the Rotate signing key item and no swap or remove', () => {
            expect(findActions().props('canRotateSigningKey')).toBe(true);
            expect(findActions().props('canManageRotation')).toBe(false);
          });

          it('hands the closed drawer the repository and its current key', () => {
            expect(findRotationDrawer().props()).toMatchObject({
              open: false,
              currentKeyId: 'key-1',
            });
            expect(findRotationDrawer().props('repository').name).toBe(REPOSITORY_NAME);
          });

          describe('and the item is chosen', () => {
            beforeEach(async () => {
              findActions().vm.$emit('rotate-signing-key');
              await nextTick();
            });

            it('opens the drawer', () => {
              expect(findRotationDrawer().props('open')).toBe(true);
            });

            describe.each(['close', 'started'])('and the drawer emits %s', (event) => {
              beforeEach(async () => {
                findRotationDrawer().vm.$emit(event);
                await nextTick();
              });

              it('closes the drawer', () => {
                expect(findRotationDrawer().props('open')).toBe(false);
              });
            });
          });
        });

        describe('for an Artifact Admin during a rotation', () => {
          beforeEach(async () => {
            await createRotationComponent({ settings: rotatingSettings });
          });

          it('offers swap and remove instead of rotate', () => {
            expect(findActions().props()).toMatchObject({
              canRotateSigningKey: false,
              canManageRotation: true,
            });
          });

          it('hands the hidden modal the repository and both keys', () => {
            expect(findRotationModal().props()).toMatchObject({
              action: null,
              settings: rotatingSettings,
            });
            expect(findRotationModal().props('repository').name).toBe(REPOSITORY_NAME);
          });

          describe.each`
            event                     | action
            ${'swap-signing-keys'}    | ${'swap'}
            ${'remove-secondary-key'} | ${'remove'}
          `('and the menu emits $event', ({ event, action }) => {
            beforeEach(async () => {
              findActions().vm.$emit(event);
              await nextTick();
            });

            it(`opens the modal for ${action}`, () => {
              expect(findRotationModal().props('action')).toBe(action);
            });

            describe('and the modal clears its action', () => {
              beforeEach(async () => {
                findRotationModal().vm.$emit('change', null);
                await nextTick();
              });

              it('clears the action without moving focus yet', () => {
                expect(findRotationModal().props('action')).toBe(null);
                expect(focusToggle).not.toHaveBeenCalled();
              });
            });

            describe('and the modal finishes hiding', () => {
              beforeEach(async () => {
                findRotationModal().vm.$emit('hidden');
                await nextTick();
              });

              it('returns focus to the menu', () => {
                expect(focusToggle).toHaveBeenCalled();
              });
            });
          });
        });

        describe.each`
          case                                      | options
          ${'the create repository verdict denies'} | ${{ verdicts: mockDeniedNamespacePermissions(), settings: rotatingSettings }}
          ${'the registry is read-only'}            | ${{ provide: { isRegistryReadOnly: true }, settings: rotatingSettings }}
          ${'the update repository verdict denies'} | ${{ repositoryVerdicts: mockRepositoryPermissions({ updateRepository: false }), settings: rotatingSettings }}
        `('during a rotation, if $case', ({ options }) => {
          beforeEach(async () => {
            await createRotationComponent(options);
          });

          it('offers no swap or remove', () => {
            expect(findActions().props('canManageRotation')).toBe(false);
          });
        });

        describe('for an Artifact Admin, with a secondary key ID but no fingerprint', () => {
          beforeEach(async () => {
            await createRotationComponent({
              settings: { ...rpmSettings, secondarySigningKeyId: 'key-2' },
            });
          });

          it('treats it as no rotation, like the signing key badge does', () => {
            expect(findActions().props()).toMatchObject({
              canRotateSigningKey: true,
              canManageRotation: false,
            });
          });
        });

        describe.each`
          case                                      | options
          ${'the create repository verdict denies'} | ${{ verdicts: mockDeniedNamespacePermissions() }}
          ${'a rotation is in progress'}            | ${{ settings: { ...rpmSettings, secondarySigningKeyId: 'key-2', secondarySigningKeyFingerprint: '60019DEE178AF12A5D68DD933B3BAD9997821172' } }}
          ${'the registry is read-only'}            | ${{ provide: { isRegistryReadOnly: true } }}
          ${'the update repository verdict denies'} | ${{ repositoryVerdicts: mockRepositoryPermissions({ updateRepository: false }) }}
        `('if $case', ({ options }) => {
          beforeEach(async () => {
            await createRotationComponent(options);
          });

          it('offers no Rotate signing key item', () => {
            expect(findActions().props('canRotateSigningKey')).toBe(false);
          });
        });

        describe.each`
          case                                      | options
          ${'the update repository verdict denies'} | ${{ repositoryVerdicts: mockRepositoryPermissions({ updateRepository: false }) }}
          ${'the registry is read-only'}            | ${{ provide: { isRegistryReadOnly: true } }}
        `('if $case', ({ options }) => {
          beforeEach(async () => {
            await createRotationComponent(options);
          });

          it('does not read the namespace verdicts', () => {
            expect(registryHandler).not.toHaveBeenCalled();
          });
        });

        describe('for a repository with no signing key', () => {
          beforeEach(async () => {
            registryHandler = jest.fn().mockResolvedValue(mockRegistryPermissionsResponse());
            await createHeaderComponent(
              { format: 'MAVEN' },
              {
                registryHandler,
                ...withRpmUi,
                stubs: {
                  ArtifactsSection: true,
                  RepositoryActions: true,
                  RepositorySidebar: true,
                  SetupDrawer: true,
                },
              },
            );
          });

          it('reads no namespace verdicts and renders no drawer', () => {
            expect(registryHandler).not.toHaveBeenCalled();
            expect(findRotationDrawer().exists()).toBe(false);
            expect(findActions().props('canRotateSigningKey')).toBe(false);
          });

          it('renders no swap or remove modal', () => {
            expect(findRotationModal().exists()).toBe(false);
          });
        });
      });

      describe('for a hosted RPM repository with a key and the RPM UI flag off', () => {
        beforeEach(async () => {
          await createHeaderComponent({ format: 'RPM', description: null, rpmSettings });
        });

        it('shows no key', () => {
          expect(findSigningKeySection().exists()).toBe(false);
        });
      });
    });
  });

  describe('the artifact connection', () => {
    it.each(['DOCKER', 'OCI', 'GO', 'MAVEN', 'NPM', 'DEBIAN', 'RPM'])(
      'hands the section a %s repository’s own artifacts',
      async (format) => {
        await createResolvedComponent({ format });

        expect(findArtifactsSection().props()).toEqual({
          name: REPOSITORY_NAME,
          format,
          kind: REPOSITORY_KIND_HOSTED,
          artifacts: ARTIFACT_CONNECTION[format].nodes,
          loading: false,
          hasError: false,
          permissions: serverRepository().userPermissions,
          connectionQuery: isContainerFormat(format)
            ? getRepositoryImagesQuery
            : getRepositoryPackagesQuery,
        });
      },
    );

    // The kind arrives on the detail read rather than on the artifact one, so the page is what
    // carries it across to the table.
    it('hands the section the kind the repository read returned', async () => {
      await createResolvedComponent({ kind: REPOSITORY_KIND_REMOTE });

      expect(findArtifactsSection().props('kind')).toBe(REPOSITORY_KIND_REMOTE);
    });

    it('renders the not-found state for a null connection, not the table-region alert', async () => {
      await createResolvedComponent({ format: 'DOCKER', connection: null });

      expect(findNotFound().exists()).toBe(true);
      expect(findHeading().exists()).toBe(false);
      expect(findArtifactsSection().exists()).toBe(false);
      expect(findSidebar().exists()).toBe(false);
      expect(findAlert().exists()).toBe(false);
    });

    it('asks the server for the repository the route names, so the page addresses one throughout', async () => {
      const artifactHandler = artifactRepositoryHandler('MAVEN');

      await createResolvedComponent({ artifactHandler, path: '/payment-core' });

      expect(lastQueryVariables(artifactHandler)).toStrictEqual({
        organizationId: ORGANIZATION_GID,
        name: 'payment-core',
        first: GRAPHQL_PAGE_SIZE,
      });
    });

    describe('when the artifact read fails outright', () => {
      beforeEach(async () => {
        await createResolvedComponent({
          artifactHandler: jest.fn().mockRejectedValue(new Error('Artifact Registry is down')),
        });
      });

      it('stops loading', () => {
        expect(findArtifactsSection().props()).toMatchObject({ hasError: true, loading: false });

        expect(findHeading().exists()).toBe(true);

        expect(findSidebar().exists()).toBe(true);
      });
    });
  });

  // The document to issue follows the repository's format, so reading before the format has
  // landed would issue the packages document for a container repository and then swap it.
  describe('before the repository has resolved', () => {
    it('issues no artifact read while the repository read is still in flight', async () => {
      const artifactHandler = artifactRepositoryHandler('MAVEN');

      await createResolvedComponent({
        artifactHandler,
        detailHandler: jest.fn().mockReturnValue(new Promise(() => {})),
      });

      expect(artifactHandler).not.toHaveBeenCalled();
    });

    it('issues no artifact read for a repository that resolved null', async () => {
      const artifactHandler = artifactRepositoryHandler('MAVEN');

      await createResolvedComponent({
        artifactHandler,
        detailHandler: jest.fn().mockResolvedValue(organizationResponse(null)),
      });

      expect(artifactHandler).not.toHaveBeenCalled();
    });

    it('reads a container repository once, on the document its format names', async () => {
      const artifactHandler = artifactRepositoryHandler('DOCKER');

      await createResolvedComponent({ format: 'DOCKER', artifactHandler });

      expect(artifactHandler).toHaveBeenCalledTimes(1);
      expect(findArtifactsSection().props('artifacts')).toEqual(serverImagePage.nodes);
    });
  });

  describe('when the artifact connection comes back empty', () => {
    beforeEach(async () => {
      await createResolvedComponent({
        format: 'DOCKER',
        connection: mockEmptyImagePage,
      });
    });

    it('hides the sidebar stats even though the buffered count says otherwise', () => {
      expect(findSidebarComponent().props('repository').artifactsCount).not.toBe('0');
      expect(findSidebarComponent().props('hideStats')).toBe(true);
    });

    it('drops the setup button, because the empty state carries the steps inline', () => {
      expect(findSetupButton().exists()).toBe(false);
    });

    it('keeps the sidebar itself, which still carries the timestamps', () => {
      expect(findSidebar().exists()).toBe(true);
    });

    it('hands the section an empty page, so it shows the empty state', () => {
      expect(findArtifactsSection().props()).toMatchObject({
        artifacts: [],
        loading: false,
        hasError: false,
      });
    });

    it('renders no upstream empty state, which belongs to a virtual repository', () => {
      expect(wrapper.findComponent(UpstreamRepositoriesEmptyState).exists()).toBe(false);
    });
  });

  describe('when a hosted repository is empty', () => {
    it('hides the whole stats block, the figure included, whatever its statistics read returns', async () => {
      await createResolvedComponent({
        format: 'DOCKER',
        connection: mockEmptyImagePage,
        statisticsHandler: statisticsRepositoryHandler(serverContainerStatistics),
      });

      expect(findSidebarComponent().props('hideStats')).toBe(true);
    });
  });

  describe('the artifact pager', () => {
    // The request after the first page's end cursor answers the second page; every other
    // request answers the first, including the walk back from the second page's start cursor.
    const pagedArtifactHandler = () =>
      jest.fn(({ name, after }) =>
        organizationResponse({
          __typename: 'ArtifactCentralRepositoryDetails',
          id: REPOSITORY_ID,
          name,
          format: 'DOCKER',
          images: after === FIRST_PAGE_END_CURSOR ? mockSecondImagePage : mockFirstImagePage,
        }),
      );

    const pagedComponent = (options = {}) =>
      createResolvedComponent({
        format: 'DOCKER',
        artifactHandler: pagedArtifactHandler(),
        ...options,
      });

    const renderedNames = () =>
      findArtifactsSection()
        .props('artifacts')
        .map(({ name }) => name);

    const namesOf = ({ nodes }) => nodes.map(({ name }) => name);

    const pageTo = async (query) => {
      await router.push({ query });
      await waitForPromises();
    };

    it('drives the pager from the page info the connection returns', async () => {
      await pagedComponent();

      expect(findPagination().props()).toMatchObject({
        hasNextPage: true,
        hasPreviousPage: false,
        startCursor: null,
        endCursor: FIRST_PAGE_END_CURSOR,
      });
    });

    it('hands the pager no page either way for a single-page connection, which hides it', async () => {
      await createResolvedComponent({ format: 'DOCKER', connection: mockImagePage });

      expect(findPagination().props()).toMatchObject({
        hasNextPage: false,
        hasPreviousPage: false,
      });
    });

    it('renders the pager below the artifact section, inside the main column', async () => {
      await pagedComponent();

      expect(findMainColumn().findComponent(GlKeysetPagination).exists()).toBe(true);
    });

    it('writes the end cursor to the route query, so a page is shareable and survives a reload', async () => {
      await pagedComponent();

      findPagination().vm.$emit('next', FIRST_PAGE_END_CURSOR);
      await waitForPromises();

      expect(router.currentRoute.query).toEqual({ after: FIRST_PAGE_END_CURSOR });
    });

    it('clears the cursor pointing the other way, so the page just asked for is the one read', async () => {
      await pagedComponent();
      await pageTo({ after: FIRST_PAGE_END_CURSOR });

      findPagination().vm.$emit('prev', SECOND_PAGE_START_CURSOR);
      await waitForPromises();

      expect(router.currentRoute.query).toEqual({ before: SECOND_PAGE_START_CURSOR });
    });

    it('leaves query parameters it does not own alone', async () => {
      await pagedComponent({ query: { search: 'payment' } });

      findPagination().vm.$emit('next', FIRST_PAGE_END_CURSOR);
      await waitForPromises();

      expect(router.currentRoute.query).toEqual({
        search: 'payment',
        after: FIRST_PAGE_END_CURSOR,
      });
    });

    it.each`
      page          | query                                   | pageVariables
      ${'first'}    | ${{}}                                   | ${{ first: GRAPHQL_PAGE_SIZE }}
      ${'next'}     | ${{ after: FIRST_PAGE_END_CURSOR }}     | ${{ first: GRAPHQL_PAGE_SIZE, after: FIRST_PAGE_END_CURSOR }}
      ${'previous'} | ${{ before: SECOND_PAGE_START_CURSOR }} | ${{ last: GRAPHQL_PAGE_SIZE, before: SECOND_PAGE_START_CURSOR }}
    `(
      'asks the server for the $page page the route query names',
      async ({ query, pageVariables }) => {
        const artifactHandler = pagedArtifactHandler();

        await pagedComponent({ artifactHandler, query });

        expect(lastQueryVariables(artifactHandler)).toStrictEqual({
          organizationId: ORGANIZATION_GID,
          name: REPOSITORY_NAME,
          ...pageVariables,
        });
      },
    );

    describe('paging forward', () => {
      beforeEach(async () => {
        await pagedComponent();
        await pageTo({ after: FIRST_PAGE_END_CURSOR });
      });

      it('renders the next page alone, so a page replaces the previous one rather than extending it', () => {
        expect(renderedNames()).toEqual(namesOf(mockSecondImagePage));
      });
    });

    describe('paging back', () => {
      beforeEach(async () => {
        await pagedComponent();
        await pageTo({ after: FIRST_PAGE_END_CURSOR });
        await pageTo({ before: SECOND_PAGE_START_CURSOR });
      });

      it('renders the first page again', () => {
        expect(renderedNames()).toEqual(namesOf(mockFirstImagePage));
      });
    });

    describe('returning to a cursor already visited', () => {
      beforeEach(async () => {
        await pagedComponent();
        await pageTo({ after: FIRST_PAGE_END_CURSOR });
        await pageTo({ before: SECOND_PAGE_START_CURSOR });
        await pageTo({ after: FIRST_PAGE_END_CURSOR });
      });

      it('renders the second page rather than the entry the cursor already held', () => {
        expect(renderedNames()).toEqual(namesOf(mockSecondImagePage));
      });
    });
  });

  describe('the artifact live region', () => {
    it('announces the page once it has arrived', async () => {
      await createResolvedComponent();

      expect(findAnnouncement().text()).toBe('Artifact list updated.');
    });

    it('is polite and read whole, so a page change does not interrupt mid-sentence', async () => {
      await createResolvedComponent();

      expect(findAnnouncement().attributes()).toMatchObject({
        'aria-live': 'polite',
        'aria-atomic': 'true',
      });
    });

    it('announces again on a page change, so an unchanged message still reaches a reader', async () => {
      await createResolvedComponent({
        format: 'DOCKER',
        artifactHandler: jest.fn(({ name, after }) =>
          organizationResponse({
            __typename: 'ArtifactCentralRepositoryDetails',
            id: REPOSITORY_ID,
            name,
            format: 'DOCKER',
            images: after ? mockSecondImagePage : mockFirstImagePage,
          }),
        ),
      });

      expect(findAnnouncement().text()).toBe('Artifact list updated.');

      await router.push({ query: { after: FIRST_PAGE_END_CURSOR } });
      await nextTick();

      // A live region reads what changed, so a page landing in the same result state
      // needs the message to leave before it comes back.
      expect(findAnnouncement().text()).not.toBe('Artifact list updated.');

      await waitForPromises();

      expect(findAnnouncement().text()).toBe('Artifact list updated.');
    });

    it('does not render before the kind is known, so a virtual page makes no artifact announcement', async () => {
      await createComponent({ detailHandler: jest.fn().mockReturnValue(new Promise(() => {})) });

      expect(findAnnouncement().exists()).toBe(false);
    });

    it('says the artifacts are loading once the kind is known, before the first page arrives', async () => {
      await createResolvedComponent({
        artifactHandler: jest.fn().mockReturnValue(new Promise(() => {})),
      });

      expect(findAnnouncement().text()).toBe('Loading artifacts.');
    });

    describe('when their read fails', () => {
      beforeEach(async () => {
        await createResolvedComponent({
          artifactHandler: jest.fn().mockRejectedValue(new Error('Artifact Registry is down')),
        });
      });

      it('says the artifacts failed to load', () => {
        expect(findAnnouncement().text()).toBe('Failed to load artifacts.');
      });
    });
  });

  describe('the RPM package search', () => {
    const findSearchBox = () => wrapper.findComponent(GlSearchBoxByClick);
    const findSearchError = () => wrapper.findByTestId('package-search-error');
    const findNoMatchState = () => wrapper.findComponent(ArtifactsNoMatchState);

    const searchHandler = () =>
      jest.fn(({ name, search }) =>
        organizationResponse({
          __typename: 'ArtifactCentralRepositoryDetails',
          id: REPOSITORY_ID,
          name,
          format: 'RPM',
          packages: search ? mockSearchedRpmPackagePage : mockRpmPackagePage,
        }),
      );

    const createRpmComponent = (options = {}) =>
      createResolvedComponent({ format: 'RPM', artifactHandler: searchHandler(), ...options });

    const submitSearch = async (text) => {
      findSearchBox().vm.$emit('submit', text);
      await waitForPromises();
    };

    it('renders the search box above the package list', async () => {
      await createRpmComponent();

      expect(findSearchBox().props()).toMatchObject({
        value: '',
        placeholder: 'Filter results…',
      });
    });

    it('renders it for a repository with no packages at all', async () => {
      await createResolvedComponent({ format: 'RPM', connection: mockEmptyPackagePage });

      expect(findSearchBox().exists()).toBe(true);
    });

    it.each(['MAVEN', 'NPM', 'GO', 'DEBIAN', 'DOCKER'])(
      'renders no search box for a %s repository',
      async (format) => {
        await createResolvedComponent({ format });

        expect(findSearchBox().exists()).toBe(false);
      },
    );

    describe('without a search applied', () => {
      let artifactHandler;
      let searchedArtifactHandler;

      beforeEach(async () => {
        artifactHandler = searchHandler();
        searchedArtifactHandler = searchHandler();
        await createRpmComponent({ artifactHandler, searchedArtifactHandler });
      });

      it('reads the document that does not name the search argument', () => {
        expect(searchedArtifactHandler).not.toHaveBeenCalled();
        expect(lastQueryVariables(artifactHandler)).toStrictEqual({
          organizationId: ORGANIZATION_GID,
          name: REPOSITORY_NAME,
          first: GRAPHQL_PAGE_SIZE,
        });
      });
    });

    describe('with a search in the route query', () => {
      let artifactHandler;
      let searchedArtifactHandler;

      beforeEach(async () => {
        artifactHandler = searchHandler();
        searchedArtifactHandler = searchHandler();
        await createRpmComponent({
          artifactHandler,
          searchedArtifactHandler,
          query: { search: '  payment   agent ' },
        });
      });

      it('reads the normalized search through the searched document', () => {
        expect(artifactHandler).not.toHaveBeenCalled();
        expect(lastQueryVariables(searchedArtifactHandler)).toStrictEqual({
          organizationId: ORGANIZATION_GID,
          name: REPOSITORY_NAME,
          first: GRAPHQL_PAGE_SIZE,
          search: 'payment agent',
        });
      });

      it('hands the section the searched document, so a delete refetches that read', () => {
        expect(findArtifactsSection().props('connectionQuery')).toBe(
          getSearchedRepositoryPackagesQuery,
        );
      });

      it('shows it in the search box and hands the section the matching rows', () => {
        expect(findSearchBox().props('value')).toBe('payment agent');
        expect(findArtifactsSection().props('artifacts')).toEqual(mockSearchedRpmPackagePage.nodes);
        expect(findNoMatchState().exists()).toBe(false);
      });
    });

    it.each`
      case                     | search
      ${'too long'}            | ${'a'.repeat(256)}
      ${'a control character'} | ${'pay\u0000ment'}
      ${'empty'}               | ${'   '}
    `('ignores a search in the route query that is $case', async ({ search }) => {
      const artifactHandler = searchHandler();
      const searchedArtifactHandler = searchHandler();

      await createRpmComponent({ artifactHandler, searchedArtifactHandler, query: { search } });

      expect(searchedArtifactHandler).not.toHaveBeenCalled();
      expect(lastQueryVariables(artifactHandler)).not.toHaveProperty('search');
    });

    it('ignores a search in the route query of a repository that is not RPM', async () => {
      const artifactHandler = artifactRepositoryHandler('MAVEN');
      const searchedArtifactHandler = artifactRepositoryHandler('MAVEN');

      await createResolvedComponent({
        artifactHandler,
        searchedArtifactHandler,
        query: { search: 'payment' },
      });

      expect(searchedArtifactHandler).not.toHaveBeenCalled();
      expect(lastQueryVariables(artifactHandler)).toStrictEqual({
        organizationId: ORGANIZATION_GID,
        name: REPOSITORY_NAME,
        first: GRAPHQL_PAGE_SIZE,
      });
    });

    describe('submitting a search', () => {
      it('writes the normalized search to the route query, dropping the cursors', async () => {
        await createRpmComponent({ query: { after: FIRST_PAGE_END_CURSOR, other: 'kept' } });

        await submitSearch(' payment  agent ');

        expect(router.currentRoute.query).toEqual({ search: 'payment agent', other: 'kept' });
      });

      describe('with an empty box', () => {
        beforeEach(async () => {
          await createRpmComponent({ query: { search: 'payment' } });
          await submitSearch('  ');
        });

        it('clears the search', () => {
          expect(router.currentRoute.query).toEqual({});
        });
      });
    });

    describe('submitting an invalid search', () => {
      let artifactHandler;

      beforeEach(async () => {
        artifactHandler = searchHandler();
        await createRpmComponent({ artifactHandler, searchedArtifactHandler: artifactHandler });
        await submitSearch('a'.repeat(256));
      });

      it('says what a search accepts, in an alert under the box', () => {
        expect(findSearchError().attributes('role')).toBe('alert');
        expect(findSearchError().text()).toBe(
          'Search must be 255 bytes or fewer, with no control or invalid characters.',
        );
      });

      it('leaves the route and the read alone', () => {
        expect(router.currentRoute.query).toEqual({});
        expect(artifactHandler).toHaveBeenCalledTimes(1);
      });

      it('drops the error once the input changes', async () => {
        findSearchBox().vm.$emit('input', 'payment');
        await nextTick();

        expect(findSearchError().exists()).toBe(false);
      });

      it('drops the error once a valid search is applied', async () => {
        await submitSearch('payment');

        expect(findSearchError().exists()).toBe(false);
        expect(router.currentRoute.query).toEqual({ search: 'payment' });
      });

      it('drops the error once the route applies another search, as browser Back does', async () => {
        await router.push({ query: { search: 'payment' } });
        await waitForPromises();

        expect(findSearchError().exists()).toBe(false);
        expect(findSearchBox().props('value')).toBe('payment');
      });
    });

    describe('clearing the search from the box', () => {
      beforeEach(async () => {
        await createRpmComponent({
          query: { search: 'payment', after: FIRST_PAGE_END_CURSOR, other: 'kept' },
        });

        findSearchBox().vm.$emit('clear');
        await waitForPromises();
      });

      it('removes it from the route query, along with the cursors', () => {
        expect(router.currentRoute.query).toEqual({ other: 'kept' });
        expect(findSearchBox().props('value')).toBe('');
      });
    });

    describe('clearing the box with no search applied', () => {
      beforeEach(async () => {
        await createRpmComponent({ query: { after: FIRST_PAGE_END_CURSOR } });

        findSearchBox().vm.$emit('clear');
        await waitForPromises();
      });

      it('leaves the page where it is', () => {
        expect(router.currentRoute.query).toEqual({ after: FIRST_PAGE_END_CURSOR });
      });
    });

    describe('paging with a search applied', () => {
      beforeEach(async () => {
        await createRpmComponent({ query: { search: 'payment' } });

        findPagination().vm.$emit('next', FIRST_PAGE_END_CURSOR);
        await waitForPromises();
      });

      it('keeps the search in the route query', () => {
        expect(router.currentRoute.query).toEqual({
          search: 'payment',
          after: FIRST_PAGE_END_CURSOR,
        });
      });
    });

    describe('while a searched read is in flight', () => {
      beforeEach(async () => {
        await createResolvedComponent({
          format: 'RPM',
          artifactHandler: jest.fn().mockReturnValue(new Promise(() => {})),
          query: { search: 'payment' },
        });
      });

      it('shows the loading section rather than the no-match state', () => {
        expect(findNoMatchState().exists()).toBe(false);
        expect(findArtifactsSection().props('loading')).toBe(true);
        expect(findAnnouncement().text()).toBe('Loading artifacts.');
      });
    });

    describe('when a search matches nothing', () => {
      beforeEach(async () => {
        await createResolvedComponent({
          format: 'RPM',
          connection: mockEmptyPackagePage,
          query: { search: 'nothing' },
          stubs: {
            GlSearchBoxByClick: stubComponent(GlSearchBoxByClick, {
              template: '<div><input type="search" /></div>',
            }),
          },
          attachTo: document.body,
        });
      });

      it('shows the no-match state in place of the section', () => {
        expect(findNoMatchState().exists()).toBe(true);
        expect(findArtifactsSection().exists()).toBe(false);
      });

      it('keeps the setup button and the sidebar stats, which describe the repository', () => {
        expect(findSetupButton().exists()).toBe(true);
        expect(findSidebarComponent().props('hideStats')).toBe(false);
      });

      it('announces that no package matches', () => {
        expect(findAnnouncement().text()).toBe('No packages match your search.');
      });

      describe('and its Clear search is chosen', () => {
        beforeEach(async () => {
          findNoMatchState().vm.$emit('clear-search');
          await waitForPromises();
        });

        it('removes the search from the route query', () => {
          expect(router.currentRoute.query).toEqual({});
        });

        it('moves focus to the search box, since the button is gone', () => {
          expect(document.activeElement).toBe(findSearchBox().find('input').element);
        });
      });
    });

    describe('when a searched read fails', () => {
      beforeEach(async () => {
        await createResolvedComponent({
          format: 'RPM',
          artifactHandler: jest.fn().mockRejectedValue(new Error('Artifact Registry is down')),
          query: { search: 'payment' },
        });
      });

      it('shows the section with its error rather than the no-match state', () => {
        expect(findNoMatchState().exists()).toBe(false);
        expect(findArtifactsSection().props('hasError')).toBe(true);
      });

      it('reports the error to Sentry', () => {
        expect(Sentry.captureException).toHaveBeenCalledTimes(1);
      });
    });

    describe('when an unsearched read fails', () => {
      beforeEach(async () => {
        await createResolvedComponent({
          format: 'RPM',
          artifactHandler: jest.fn().mockRejectedValue(new Error('Artifact Registry is down')),
        });
      });

      it('shows the section with its error and reports nothing to Sentry', () => {
        expect(findArtifactsSection().props('hasError')).toBe(true);
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });
    });
  });

  describe('when the sidebar stats stay', () => {
    it('shows them for a populated repository', async () => {
      await createResolvedComponent();

      expect(findSidebarComponent().props('hideStats')).toBe(false);
      expect(findSetupButton().exists()).toBe(true);
    });

    describe('when the connection failed', () => {
      beforeEach(async () => {
        await createResolvedComponent({
          artifactHandler: jest.fn().mockRejectedValue(new Error('Artifact Registry is down')),
        });
      });

      it('shows them, which says nothing about the counts', () => {
        expect(findSidebarComponent().props('hideStats')).toBe(false);
      });
    });

    it('keeps them and the setup button while a later page is in flight', async () => {
      const artifactHandler = jest
        .fn()
        .mockResolvedValueOnce(
          organizationResponse({
            __typename: 'ArtifactCentralRepositoryDetails',
            id: REPOSITORY_ID,
            name: REPOSITORY_NAME,
            format: 'DOCKER',
            images: mockFirstImagePage,
          }),
        )
        .mockReturnValue(new Promise(() => {}));
      await createResolvedComponent({ format: 'DOCKER', artifactHandler });

      await router.push({ query: { after: FIRST_PAGE_END_CURSOR } });
      await waitForPromises();

      expect(artifactHandler).toHaveBeenCalledTimes(2);
      expect(findSidebarComponent().props('hideStats')).toBe(false);
      expect(findSetupButton().exists()).toBe(true);
    });
  });

  describe('while the first artifact page is in flight', () => {
    beforeEach(async () => {
      await createResolvedComponent({
        artifactHandler: jest.fn().mockReturnValue(new Promise(() => {})),
      });
    });

    it('hides the sidebar stats until the page arrives', () => {
      expect(findArtifactsSection().props('loading')).toBe(true);
      expect(findSidebarComponent().props('hideStats')).toBe(true);
    });

    it('hides the setup button until the page arrives', () => {
      expect(findSetupButton().exists()).toBe(false);
    });
  });

  describe('a virtual repository', () => {
    const findUpstreamTable = () => wrapper.findComponent(UpstreamRepositoriesTable);
    const findUpstreamEmptyState = () => wrapper.findComponent(UpstreamRepositoriesEmptyState);
    const findUpstreamSkeleton = () => wrapper.findByTestId('upstream-repositories-skeleton');
    const findUpstreamError = () => wrapper.findByTestId('upstream-repositories-error');

    const createVirtualComponent = (options = {}) =>
      createResolvedComponent({ kind: REPOSITORY_KIND_VIRTUAL, ...options });

    it('reads the upstream list for the repository the route names', async () => {
      const upstreamHandler = upstreamRepositoryHandler();

      await createVirtualComponent({ upstreamHandler });

      expect(lastQueryVariables(upstreamHandler)).toStrictEqual({
        organizationId: ORGANIZATION_GID,
        name: REPOSITORY_NAME,
      });
    });

    it('issues no artifact read, because a virtual repository holds no artifacts', async () => {
      const artifactHandler = artifactRepositoryHandler('MAVEN');

      await createVirtualComponent({ artifactHandler });

      expect(artifactHandler).not.toHaveBeenCalled();
    });

    it('renders the upstream table in the main column, not loose on the page', async () => {
      await createVirtualComponent();

      expect(findMainColumn().findComponent(UpstreamRepositoriesTable).exists()).toBe(true);
    });

    it('renders no artifact section and no pager', async () => {
      await createVirtualComponent();

      expect(findArtifactsSection().exists()).toBe(false);
      expect(findPagination().exists()).toBe(false);
    });

    it('renders no artifact live region, which would announce a read this kind never issues', async () => {
      await createVirtualComponent();

      expect(findAnnouncement().exists()).toBe(false);
    });

    it('keeps the header and the sidebar, which are kind-independent', async () => {
      await createVirtualComponent();

      expect(findName().text()).toBe(REPOSITORY_NAME);
      expect(findSidebar().exists()).toBe(true);
    });

    it('renders the sidebar whole, not just its slot', async () => {
      await createVirtualComponent({ mountFn: mountExtended });

      expect(wrapper.findByTestId('repository-created').text()).toContain('Created on');
      expect(wrapper.findComponent(UpstreamRepositoriesTable).exists()).toBe(true);
    });

    describe('with upstreams to show', () => {
      beforeEach(async () => {
        await createVirtualComponent();
      });

      it('keeps the sidebar stats, the way a populated page of any kind does', () => {
        expect(findSidebarComponent().props('hideStats')).toBe(false);
      });

      it('hands the sidebar the upstream count, the figure it renders on this kind', () => {
        expect(findSidebarComponent().props('upstreamRepositoriesCount')).toBe(3);
      });

      it('keeps the setup button, because a client pulls through the virtual URL', () => {
        expect(findSetupButton().exists()).toBe(true);
      });

      it('instructs for the virtual repository itself, so the drawer drops Publish', () => {
        expect(wrapper.findComponent(SetupDrawer).props()).toMatchObject({
          name: REPOSITORY_NAME,
          kind: REPOSITORY_KIND_VIRTUAL,
        });
      });
    });

    describe.each([
      ['MAVEN', serverUpstreamList],
      ['NPM', serverUpstreamList],
      ['DOCKER', serverContainerUpstreamList],
      ['OCI', serverContainerUpstreamList],
    ])('of %s format', (format, upstreamRepositories) => {
      beforeEach(async () => {
        await createVirtualComponent({ format, upstreamRepositories });
      });

      it('hands the table the upstream list in the order it arrived', () => {
        expect(findUpstreamTable().props('upstreamRepositories')).toEqual(upstreamRepositories);
      });

      it('renders no artifact section', () => {
        expect(findArtifactsSection().exists()).toBe(false);
      });
    });

    it('reads no format on an upstream, because nothing on the page renders one', async () => {
      await createVirtualComponent({
        format: 'DOCKER',
        upstreamRepositories: serverContainerUpstreamList,
      });

      const summaries = findUpstreamTable()
        .props('upstreamRepositories')
        .map(({ upstreamRepository }) => Object.keys(upstreamRepository).sort());

      expect(summaries).toEqual([
        ['__typename', 'id', 'kind', 'name', 'settings', 'sizeBytes', 'userPermissions'],
        ['__typename', 'id', 'kind', 'name', 'settings', 'sizeBytes', 'userPermissions'],
      ]);
    });

    it('hands the table a full 20-upstream list whole, because the list is unpaginated', async () => {
      await createVirtualComponent({ upstreamRepositories: mockFullUpstreamRepositories });

      expect(findUpstreamTable().props('upstreamRepositories')).toHaveLength(20);
      expect(findPagination().exists()).toBe(false);
    });

    it('counts the whole list for the sidebar figure, not the buffered artifact count', async () => {
      await createVirtualComponent({ upstreamRepositories: mockFullUpstreamRepositories });

      expect(findSidebarComponent().props('upstreamRepositoriesCount')).toBe(20);
      expect(findSidebarComponent().props('repository').artifactsCount).not.toBe('20');
    });

    describe('while the upstream list is in flight', () => {
      beforeEach(async () => {
        await createComponent({
          kind: REPOSITORY_KIND_VIRTUAL,
          upstreamHandler: jest.fn().mockReturnValue(new Promise(() => {})),
        });
        await waitForPromises();
      });

      it('renders the loading affordance in place of the table', () => {
        expect(findUpstreamSkeleton().exists()).toBe(true);
        expect(findUpstreamTable().exists()).toBe(false);
      });

      it('renders the header and the sidebar, which the repository read already answered', () => {
        expect(findName().text()).toBe(REPOSITORY_NAME);
        expect(findSidebar().exists()).toBe(true);
      });

      it('hands the sidebar a null count, so no figure renders before the list arrives', () => {
        expect(findSidebarComponent().props('upstreamRepositoriesCount')).toBeNull();
      });

      it('hides the sidebar stats and the setup button until the list arrives', () => {
        expect(findSidebarComponent().props('hideStats')).toBe(true);
        expect(findSetupButton().exists()).toBe(false);
      });
    });

    describe('when the upstream list comes back empty', () => {
      beforeEach(async () => {
        await createVirtualComponent({ upstreamRepositories: [] });
      });

      it('renders the empty state in place of the table', () => {
        expect(findUpstreamEmptyState().exists()).toBe(true);
        expect(findUpstreamTable().exists()).toBe(false);
      });

      it('renders no artifact section, because a virtual repository holds none', () => {
        expect(findArtifactsSection().exists()).toBe(false);
      });

      it('hides the sidebar stats, the way every kind does on an empty main region', () => {
        expect(findSidebarComponent().props('hideStats')).toBe(true);
      });

      it('drops the setup button', () => {
        expect(findSetupButton().exists()).toBe(false);
      });
    });

    describe('the Add repository action in the empty state', () => {
      const findAddButton = () => wrapper.findByTestId('add-upstream-repository');

      const createEmptyVirtualComponent = (
        userPermissions = mockRepositoryPermissions(),
        provide,
      ) =>
        createVirtualComponent({
          provide,
          upstreamRepositories: [],
          detailHandler: jest.fn().mockResolvedValue(
            organizationResponse(
              serverRepository('MAVEN', REPOSITORY_KIND_VIRTUAL, {
                name: 'payment-core',
                userPermissions,
              }),
            ),
          ),
          path: '/payment-core',
          mountFn: mountExtended,
          stubs: { RepositoryActions: true, RepositorySidebar: true, SetupDrawer: true },
        });

      describe('when the update verdict allows', () => {
        beforeEach(async () => {
          await createEmptyVirtualComponent();
        });

        it('renders Add repository inside the empty state', () => {
          expect(
            findUpstreamEmptyState().find('[data-testid="add-upstream-repository"]').text(),
          ).toBe('Add repository');
        });

        it('links to the edit view for the repository the page names', () => {
          expect(findAddButton().attributes('href')).toBe(`${BASE_PATH}/payment-core/edit`);
        });
      });

      describe('when the update verdict denies', () => {
        beforeEach(async () => {
          await createEmptyVirtualComponent(mockRepositoryPermissions({ updateRepository: false }));
        });

        it('renders no Add repository', () => {
          expect(findUpstreamEmptyState().exists()).toBe(true);

          expect(findAddButton().exists()).toBe(false);
        });
      });

      it('renders no Add repository while the registry is read-only', async () => {
        await createEmptyVirtualComponent(undefined, { isRegistryReadOnly: true });

        expect(findUpstreamEmptyState().exists()).toBe(true);
        expect(findAddButton().exists()).toBe(false);
      });
    });

    it('hands the table the page repository, which the row menus dissociate from', async () => {
      await createVirtualComponent();

      expect(findUpstreamTable().props('repository')).toMatchObject({
        name: 'my-repository',
        format: 'MAVEN',
      });
    });

    describe('Clear all cache on a remote upstream row', () => {
      let upstreamHandler;
      let clearCacheHandler;

      const findRemoteRow = () => findUpstreamTable().findAll('tbody tr').at(0);
      const findRemoteRowSize = () => findRemoteRow().find('[data-testid="upstream-size"]');

      beforeEach(async () => {
        upstreamHandler = upstreamRepositoryHandler();
        clearCacheHandler = jest.fn().mockResolvedValue(mockClearRepositoryCacheResponse());

        await createVirtualComponent({
          upstreamHandler,
          clearCacheHandler,
          mountFn: mountExtended,
          stubs: { RepositoryActions: true, RepositorySidebar: true, SetupDrawer: true },
        });
      });

      it('renders the size the upstream list read returned for the row', () => {
        expect(findRemoteRowSize().text()).toBe('1.46 MiB');
      });

      describe('once the clear is accepted', () => {
        beforeEach(async () => {
          await findRemoteRow()
            .find('[data-testid="clear-upstream-cache"] button')
            .trigger('click');
          await waitForPromises();
        });

        it('clears the cache of the upstream the row names', () => {
          expect(clearCacheHandler).toHaveBeenCalledWith({
            input: { name: 'maven-central-proxy' },
          });
        });

        it('issues no second upstream list read, so the page does not refetch the list', () => {
          expect(upstreamHandler).toHaveBeenCalledTimes(1);
        });

        it('keeps the size the row rendered before the clear, because nothing re-reads it', () => {
          expect(findRemoteRowSize().text()).toBe('1.46 MiB');
        });
      });
    });

    describe('when the upstream list resolves null', () => {
      beforeEach(async () => {
        await createVirtualComponent({ upstreamRepositories: null });
      });

      it('renders an alert naming the list, not the not-found state the repository read gets', () => {
        expect(findMainColumn().find('[data-testid="upstream-repositories-error"]').exists()).toBe(
          true,
        );
        expect(findUpstreamError().text()).toBe('Failed to load upstream repositories.');
        expect(findNotFound().exists()).toBe(false);
      });

      it('keeps the header and the sidebar, which the repository read already answered', () => {
        expect(findName().text()).toBe(REPOSITORY_NAME);
        expect(findSidebar().exists()).toBe(true);
      });

      it('renders neither the table nor the empty state, which would claim a list it never read', () => {
        expect(findUpstreamTable().exists()).toBe(false);
        expect(findUpstreamEmptyState().exists()).toBe(false);
      });

      it('hands the sidebar a null count, so it renders no figure for a list it could not read', () => {
        expect(findSidebarComponent().props('upstreamRepositoriesCount')).toBeNull();
      });

      it('leaves hideStats off and keeps the setup button, since an unread list is not an empty one', () => {
        expect(findSidebarComponent().props('hideStats')).toBe(false);
        expect(findSetupButton().exists()).toBe(true);
      });
    });

    describe('when the upstream list fails', () => {
      beforeEach(async () => {
        await createVirtualComponent({
          upstreamHandler: jest.fn().mockRejectedValue(new Error('Artifact Registry is down')),
        });
      });

      it('renders the service-unavailable alert in the main region', () => {
        expect(findMainColumn().find('[data-testid="upstream-repositories-error"]').exists()).toBe(
          true,
        );
        expect(findUpstreamError().text()).toBe('The Artifact Central service is unavailable.');
      });

      it('keeps the header and the sidebar rendered', () => {
        expect(findName().text()).toBe(REPOSITORY_NAME);
        expect(findSidebar().exists()).toBe(true);
      });

      it('hands the sidebar a null count, so it renders no figure for a list it could not read', () => {
        expect(findSidebarComponent().props('upstreamRepositoriesCount')).toBeNull();
      });

      it('renders no table and no not-found state, because the repository loaded', () => {
        expect(findUpstreamTable().exists()).toBe(false);
        expect(findNotFound().exists()).toBe(false);
      });

      it('leaves hideStats off and keeps the setup button, since a failed read is not an empty list', () => {
        expect(findSidebarComponent().props('hideStats')).toBe(false);
        expect(findSetupButton().exists()).toBe(true);
      });
    });
  });

  describe.each([REPOSITORY_KIND_HOSTED, REPOSITORY_KIND_REMOTE])('a %s repository', (kind) => {
    it('issues no upstream read', async () => {
      const upstreamHandler = upstreamRepositoryHandler(kind);

      await createResolvedComponent({ kind, upstreamHandler });

      expect(upstreamHandler).not.toHaveBeenCalled();
    });

    it('renders the artifact section and the pager, unchanged', async () => {
      await createResolvedComponent({ kind });

      expect(findArtifactsSection().exists()).toBe(true);
      expect(findPagination().exists()).toBe(true);
      expect(wrapper.findComponent(UpstreamRepositoriesTable).exists()).toBe(false);
      expect(wrapper.findComponent(UpstreamRepositoriesEmptyState).exists()).toBe(false);
    });

    it('passes the sidebar no upstream count, so its stats stay the artifact figures', async () => {
      await createResolvedComponent({ kind });

      expect(findSidebarComponent().props('upstreamRepositoriesCount')).toBeNull();
    });
  });

  describe('the repository statistics', () => {
    const findStatsBlock = () => wrapper.findByTestId('repository-stats');
    const findStat = (name) => wrapper.findByTestId(`repository-stat-${name}`);
    const findLiveRegionTexts = () =>
      wrapper.findAll('[aria-live]').wrappers.map((region) => region.text());

    const pendingHandler = () => jest.fn().mockReturnValue(new Promise(() => {}));

    const statisticsError = () =>
      jest.fn().mockResolvedValue({
        ...statisticsResponse(null),
        errors: [{ message: 'The Artifact Registry service is unavailable.' }],
      });

    const refetchStatistics = () =>
      mockApollo.defaultClient.refetchQueries({ include: [getRepositoryStatisticsQuery] });

    // Different names would normalize onto two cache entries that keep overwriting each other.
    it('reads its fixture from the same repository as the detail fixture', () => {
      expect(statisticsRepository.name).toBe(
        detailFixture.data.organization.artifactCentralRepository.name,
      );
    });

    const createRenderedComponent = (options = {}) =>
      createResolvedComponent({
        mountFn: mountExtended,
        stubs: { ArtifactsSection: true, RepositoryActions: true, SetupDrawer: true },
        ...options,
      });

    it('reads them once for a hosted repository, for the repository the route names', async () => {
      const statisticsHandler = statisticsRepositoryHandler();

      await createResolvedComponent({ statisticsHandler });

      expect(statisticsHandler).toHaveBeenCalledTimes(1);
      expect(lastQueryVariables(statisticsHandler)).toStrictEqual({
        organizationId: ORGANIZATION_GID,
        name: REPOSITORY_NAME,
      });
    });

    it.each([REPOSITORY_KIND_REMOTE, REPOSITORY_KIND_VIRTUAL])(
      'issues no read for a %s repository, which AR serves no statistics for, and hands the sidebar none',
      async (kind) => {
        const statisticsHandler = statisticsRepositoryHandler();

        await createResolvedComponent({ kind, statisticsHandler });

        expect(statisticsHandler).not.toHaveBeenCalled();
        expect(findSidebarComponent().props('hostedArtifactsCount')).toBeNull();
      },
    );

    it('issues no read while the repository read has yet to show the kind', async () => {
      const statisticsHandler = statisticsRepositoryHandler();

      await createResolvedComponent({ statisticsHandler, detailHandler: pendingHandler() });

      expect(statisticsHandler).not.toHaveBeenCalled();
    });

    it('issues no read for a repository that resolved null', async () => {
      const statisticsHandler = statisticsRepositoryHandler();

      await createResolvedComponent({
        statisticsHandler,
        detailHandler: jest.fn().mockResolvedValue(organizationResponse(null)),
      });

      expect(statisticsHandler).not.toHaveBeenCalled();
    });

    it.each`
      format      | statistics                   | expected
      ${'MAVEN'}  | ${serverStatistics}          | ${serverStatistics.packagesCount}
      ${'DOCKER'} | ${serverContainerStatistics} | ${serverContainerStatistics.imagesCount}
    `(
      'hands the sidebar the live count the read resolved for a hosted $format repository',
      async ({ format, statistics, expected }) => {
        await createResolvedComponent({
          format,
          statisticsHandler: statisticsRepositoryHandler(statistics),
        });

        expect(findSidebarComponent().props('hostedArtifactsCount')).toBe(expected);
      },
    );

    describe.each`
      format      | expected
      ${'MAVEN'}  | ${'7'}
      ${'NPM'}    | ${'7'}
      ${'DOCKER'} | ${'2'}
      ${'OCI'}    | ${'2'}
    `('when the read carries both counts for a $format repository', ({ format, expected }) => {
      beforeEach(async () => {
        await createResolvedComponent({
          format,
          statisticsHandler: statisticsRepositoryHandler({
            ...serverStatistics,
            packagesCount: '7',
            imagesCount: '2',
          }),
        });
      });

      it('picks the count of the format family', () => {
        expect(findSidebarComponent().props('hostedArtifactsCount')).toBe(expected);
      });
    });

    describe.each`
      format      | statistics
      ${'MAVEN'}  | ${{ ...serverStatistics, packagesCount: null, imagesCount: '2' }}
      ${'DOCKER'} | ${{ ...serverContainerStatistics, imagesCount: null, packagesCount: '7' }}
    `('when only the other family is set on a $format repository', ({ format, statistics }) => {
      beforeEach(async () => {
        await createResolvedComponent({
          format,
          statisticsHandler: statisticsRepositoryHandler(statistics),
        });
      });

      it('hands the sidebar no count', () => {
        expect(findSidebarComponent().props('hostedArtifactsCount')).toBeNull();
      });
    });

    describe('while the read is in flight', () => {
      beforeEach(async () => {
        await createResolvedComponent({ statisticsHandler: pendingHandler() });
      });

      it('renders the header and the table without waiting on it', () => {
        expect(findName().text()).toBe(REPOSITORY_NAME);
        expect(findArtifactsSection().props()).toMatchObject({
          artifacts: serverPackagePage.nodes,
          loading: false,
        });
      });

      it('shows the stats block once the first page has arrived, handing the sidebar no count yet', () => {
        expect(findSidebarComponent().props('hideStats')).toBe(false);
        expect(findSidebarComponent().props('hostedArtifactsCount')).toBeNull();
      });
    });

    it('renders the stats block without the figure until the read answers, then the figure, announcing neither', async () => {
      let answer;
      const statisticsHandler = jest.fn().mockReturnValue(
        new Promise((resolve) => {
          answer = resolve;
        }),
      );

      await createRenderedComponent({ statisticsHandler });

      const liveRegionTexts = findLiveRegionTexts();

      expect(findStatsBlock().exists()).toBe(true);
      expect(findStat('size').exists()).toBe(true);
      expect(findStat('artifacts').exists()).toBe(false);

      answer(statisticsResponse(serverStatistics));
      await waitForPromises();

      expect(findStat('artifacts').text()).toMatchInterpolatedText('1 Package');
      expect(findLiveRegionTexts()).toEqual(liveRegionTexts);
    });

    describe('when a refetch answers a new count', () => {
      let figureBefore;

      beforeEach(async () => {
        const statisticsHandler = jest
          .fn()
          .mockResolvedValueOnce(statisticsResponse({ ...serverStatistics, packagesCount: '2' }))
          .mockResolvedValueOnce(statisticsResponse({ ...serverStatistics, packagesCount: '1' }));
        await createRenderedComponent({ statisticsHandler });
        figureBefore = findStat('artifacts').text();

        await refetchStatistics();

        await waitForPromises();
      });

      it('re-renders the figure', () => {
        expect(figureBefore).toMatchInterpolatedText('2 Packages');

        expect(findStat('artifacts').text()).toMatchInterpolatedText('1 Package');
      });
    });

    describe.each`
      outcome               | statisticsHandler
      ${'a GraphQL error'}  | ${statisticsError}
      ${'a failed request'} | ${() => jest.fn().mockRejectedValue(new Error('Artifact Registry is down'))}
    `('when the read ends in $outcome', ({ statisticsHandler }) => {
      let handler;

      beforeEach(async () => {
        handler = statisticsHandler();
        await createRenderedComponent({ statisticsHandler: handler });
      });

      it('omits the figure alone, keeping the rest of the stats block', () => {
        expect(handler).toHaveBeenCalledTimes(1);
        expect(findStat('artifacts').exists()).toBe(false);
        expect(findStat('size').exists()).toBe(true);
      });

      it('shows a dismissible warning alert naming the packages count', () => {
        expect(findStatisticsAlert().props()).toMatchObject({
          variant: 'warning',
          dismissible: true,
        });
        expect(findStatisticsAlert().text()).toBe(
          'Failed to fetch packages count. Please reload the page to try again.',
        );
      });

      it('reports the failure to Sentry', () => {
        expect(Sentry.captureException).toHaveBeenCalledTimes(1);
        expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
      });

      it('keeps the page out of its error state', () => {
        expect(findNotFound().exists()).toBe(false);
        expect(findName().text()).toBe(REPOSITORY_NAME);
        expect(findSidebar().exists()).toBe(true);
      });
    });

    describe('when a re-read fails', () => {
      let statisticsHandler;
      let figureBefore;

      beforeEach(async () => {
        statisticsHandler = jest
          .fn()
          .mockResolvedValueOnce(statisticsResponse(serverStatistics))
          .mockRejectedValueOnce(new Error('Artifact Registry is down'));
        await createRenderedComponent({ statisticsHandler });
        figureBefore = findStat('artifacts').text();

        await refetchStatistics().catch(() => {});

        await waitForPromises();
      });

      it('clears the figure a previous read left', () => {
        expect(figureBefore).toMatchInterpolatedText('1 Package');

        expect(statisticsHandler).toHaveBeenCalledTimes(2);

        expect(findStat('artifacts').exists()).toBe(false);

        expect(findStatisticsAlert().exists()).toBe(true);
      });
    });

    describe('when an image repository read fails', () => {
      beforeEach(async () => {
        await createRenderedComponent({
          format: 'DOCKER',
          statisticsHandler: jest.fn().mockRejectedValue(new Error('Artifact Registry is down')),
        });
      });

      it('names the images count', () => {
        expect(findStatisticsAlert().text()).toBe(
          'Failed to fetch images count. Please reload the page to try again.',
        );
      });
    });

    describe('when the artifact read finds nothing', () => {
      beforeEach(async () => {
        await createResolvedComponent({
          connection: null,
          statisticsHandler: jest.fn().mockRejectedValue(new Error('Artifact Registry is down')),
        });
      });

      it('renders the not-found state without the statistics alert', () => {
        expect(findNotFound().exists()).toBe(true);
        expect(findStatisticsAlert().exists()).toBe(false);
      });
    });

    describe('when the read succeeds', () => {
      beforeEach(async () => {
        await createRenderedComponent();
      });

      it('shows no alert and reports nothing', () => {
        expect(findStatisticsAlert().exists()).toBe(false);
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });
    });

    describe.each([REPOSITORY_KIND_REMOTE, REPOSITORY_KIND_VIRTUAL])(
      'when the repository is %s',
      (kind) => {
        beforeEach(async () => {
          await createRenderedComponent({
            kind,
            statisticsHandler: jest.fn().mockRejectedValue(new Error('Artifact Registry is down')),
          });
        });

        it('shows no alert', () => {
          expect(findStatisticsAlert().exists()).toBe(false);
        });
      },
    );

    describe('when the alert is dismissed', () => {
      let statisticsHandler;

      beforeEach(async () => {
        statisticsHandler = jest
          .fn()
          .mockRejectedValueOnce(new Error('Artifact Registry is down'))
          .mockRejectedValueOnce(new Error('Artifact Registry is still down'));
        await createRenderedComponent({ statisticsHandler });

        findStatisticsAlert().vm.$emit('dismiss');
        await nextTick();
      });

      it('hides the alert', () => {
        expect(findStatisticsAlert().exists()).toBe(false);
      });

      describe('and a later read fails', () => {
        beforeEach(async () => {
          await refetchStatistics().catch(() => {});
          await waitForPromises();
        });

        it('shows the alert again and reports the new failure', () => {
          expect(statisticsHandler).toHaveBeenCalledTimes(2);
          expect(findStatisticsAlert().exists()).toBe(true);
          expect(Sentry.captureException).toHaveBeenCalledTimes(2);
        });
      });
    });

    describe('when a read succeeds after a failed one', () => {
      let statisticsHandler;
      let figureExistedBefore;

      beforeEach(async () => {
        statisticsHandler = jest
          .fn()
          .mockRejectedValueOnce(new Error('Artifact Registry is down'))
          .mockResolvedValueOnce(statisticsResponse(serverStatistics));
        await createRenderedComponent({ statisticsHandler });
        figureExistedBefore = findStat('artifacts').exists();

        await refetchStatistics();

        await waitForPromises();
      });

      it('renders the figure again', () => {
        expect(figureExistedBefore).toBe(false);
        expect(findStatisticsAlert().exists()).toBe(false);

        expect(statisticsHandler).toHaveBeenCalledTimes(2);

        expect(findStat('artifacts').text()).toMatchInterpolatedText('1 Package');
      });
    });
  });

  // The read resolves null both for a repository that does not exist and for one the viewer may
  // not see, so the view has one outcome to render and never tells the two apart.
  describe('when the repository resolves null', () => {
    beforeEach(async () => {
      await createResolvedComponent({
        detailHandler: jest.fn().mockResolvedValue(organizationResponse(null)),
      });
    });

    it('renders the not-found state', () => {
      expect(findNotFound().exists()).toBe(true);
    });

    it('renders neither the heading nor a page region, so the view never confirms the repository exists', () => {
      expect(findHeading().exists()).toBe(false);
      expect(findArtifactsSection().exists()).toBe(false);
      expect(findSidebar().exists()).toBe(false);
    });

    it('renders no error, because nothing failed', () => {
      expect(findAlert().exists()).toBe(false);
    });
  });

  describe('when the detail query fails', () => {
    beforeEach(async () => {
      await createResolvedComponent({
        detailHandler: jest.fn().mockRejectedValue(new Error('Artifact Registry is down')),
      });
    });

    it('renders the service-unavailable alert', () => {
      expect(findAlert().text()).toBe('The Artifact Central service is unavailable.');
    });

    it('renders no not-found state, because a failed read is not a missing repository', () => {
      expect(findNotFound().exists()).toBe(false);
    });

    it('renders neither the heading nor a page region', () => {
      expect(findHeading().exists()).toBe(false);
      expect(findArtifactsSection().exists()).toBe(false);
      expect(findSidebar().exists()).toBe(false);
    });
  });

  // The keyset pager holds its cursor in the route query, which re-runs this same document on
  // the mounted component, so a failed page followed by browser Back would otherwise leave
  // the alert over a page that loaded.
  describe('when a failed read is followed by a successful one', () => {
    it('renders the repository, so a recovered read is not hidden behind the old error', async () => {
      const detailHandler = jest
        .fn()
        .mockRejectedValueOnce(new Error('Artifact Registry is down'))
        .mockResolvedValue(organizationResponse(serverRepository('MAVEN')));

      await createResolvedComponent({ detailHandler, path: '/payment-core' });

      expect(findAlert().exists()).toBe(true);

      await router.push(`/${REPOSITORY_NAME}`);
      await waitForPromises();

      expect(findAlert().exists()).toBe(false);
      expect(findArtifactsSection().exists()).toBe(true);
      expect(findSidebar().exists()).toBe(true);
    });
  });

  describe('when a failed artifact read is followed by a successful one', () => {
    it('renders the artifacts, so a recovered read is not hidden behind the old error', async () => {
      const artifactHandler = artifactRepositoryHandler('MAVEN');
      artifactHandler.mockRejectedValueOnce(new Error('Artifact Registry is down'));

      await createResolvedComponent({ artifactHandler, path: '/payment-core' });

      expect(findArtifactsSection().props('hasError')).toBe(true);

      await router.push(`/${REPOSITORY_NAME}`);
      await waitForPromises();

      expect(findArtifactsSection().props()).toMatchObject({
        artifacts: serverPackagePage.nodes,
        loading: false,
        hasError: false,
      });
    });
  });

  describe('when a failed upstream read is followed by a successful one', () => {
    it('renders the table, so a recovered read is not hidden behind the old error', async () => {
      const upstreamHandler = upstreamRepositoryHandler();
      upstreamHandler.mockRejectedValueOnce(new Error('Artifact Registry is down'));

      await createResolvedComponent({
        kind: REPOSITORY_KIND_VIRTUAL,
        upstreamHandler,
        path: '/payment-core',
      });

      expect(wrapper.findByTestId('upstream-repositories-error').exists()).toBe(true);

      await router.push(`/${REPOSITORY_NAME}`);
      await waitForPromises();

      expect(wrapper.findByTestId('upstream-repositories-error').exists()).toBe(false);
      expect(wrapper.findComponent(UpstreamRepositoriesTable).exists()).toBe(true);
    });
  });

  describe('when an upstream read fails with a null list already in hand', () => {
    it('swaps the list-scoped message for the service one, so each read speaks for itself', async () => {
      const upstreamHandler = jest
        .fn()
        .mockResolvedValueOnce(
          organizationResponse({
            __typename: 'ArtifactCentralRepositoryDetails',
            id: REPOSITORY_ID,
            name: 'payment-core',
            kind: REPOSITORY_KIND_VIRTUAL,
            upstreamRepositories: null,
          }),
        )
        .mockRejectedValue(new Error('Artifact Registry is down'));

      await createResolvedComponent({
        kind: REPOSITORY_KIND_VIRTUAL,
        upstreamHandler,
        path: '/payment-core',
      });

      expect(wrapper.findByTestId('upstream-repositories-error').text()).toBe(
        'Failed to load upstream repositories.',
      );

      await router.push(`/${REPOSITORY_NAME}`);
      await waitForPromises();

      expect(wrapper.findByTestId('upstream-repositories-error').text()).toBe(
        'The Artifact Central service is unavailable.',
      );
      expect(findNotFound().exists()).toBe(false);
      expect(findSidebar().exists()).toBe(true);
    });
  });

  describe('when the page is visited again in the same session', () => {
    const mountAgainst = async (apolloProvider) => {
      const localRouter = createRouter(BASE_PATH);
      await localRouter.push({ path: `/${REPOSITORY_NAME}` });

      const mounted = shallowMountExtended(RepositoryDetail, {
        router: localRouter,
        apolloProvider,
        provide: { organizationGid: ORGANIZATION_GID, slug: SLUG, clientBaseUrl: CLIENT_BASE_URL },
        stubs: { BaseLayout, DetailLayout, PageHeading, RepositoryHeading },
      });
      await waitForPromises();

      return mounted;
    };

    it('re-reads the repository from the network rather than the cache', async () => {
      const detailHandler = jest.fn().mockResolvedValue(organizationResponse(serverRepository()));
      const apolloProvider = createMockApollo(
        [
          [getRepositoryDetailQuery, detailHandler],
          [getRepositoryPackagesQuery, artifactRepositoryHandler('MAVEN')],
          [getRepositoryStatisticsQuery, statisticsRepositoryHandler()],
        ],
        {},
        {
          typePolicies: { ...globalTypePolicies, ...artifactRegistryTypePolicies },
        },
      );

      const first = await mountAgainst(apolloProvider);
      expect(detailHandler).toHaveBeenCalledTimes(1);
      first.destroy();

      const second = await mountAgainst(apolloProvider);
      expect(detailHandler).toHaveBeenCalledTimes(2);
      second.destroy();
    });

    // The re-read runs in the background, so the cached page has to stay on screen while it
    // is in flight rather than dropping back to the skeleton it already passed.
    it('renders the cached page at once, without a skeleton, while the re-read is in flight', async () => {
      const detailHandler = jest
        .fn()
        .mockResolvedValueOnce(organizationResponse(serverRepository()))
        .mockReturnValueOnce(new Promise(() => {}));
      const apolloProvider = createMockApollo(
        [
          [getRepositoryDetailQuery, detailHandler],
          [getRepositoryPackagesQuery, artifactRepositoryHandler('MAVEN')],
          [getRepositoryStatisticsQuery, statisticsRepositoryHandler()],
        ],
        {},
        {
          typePolicies: { ...globalTypePolicies, ...artifactRegistryTypePolicies },
        },
      );

      const first = await mountAgainst(apolloProvider);
      first.destroy();

      const localRouter = createRouter(BASE_PATH);
      await localRouter.push({ path: `/${REPOSITORY_NAME}` });
      const second = shallowMountExtended(RepositoryDetail, {
        router: localRouter,
        apolloProvider,
        provide: { organizationGid: ORGANIZATION_GID, slug: SLUG, clientBaseUrl: CLIENT_BASE_URL },
        stubs: { BaseLayout, DetailLayout, PageHeading, RepositoryHeading },
      });
      await nextTick();

      expect(second.findComponent(GlSkeletonLoader).exists()).toBe(false);
      expect(second.findByTestId('repository-name').text()).toBe(REPOSITORY_NAME);
      second.destroy();
    });

    it('renders the cached figure at once while the statistics re-read is in flight', async () => {
      const statisticsHandler = jest
        .fn()
        .mockResolvedValueOnce(statisticsResponse(serverStatistics))
        .mockReturnValueOnce(new Promise(() => {}));
      const apolloProvider = createMockApollo(
        [
          [
            getRepositoryDetailQuery,
            jest.fn().mockResolvedValue(organizationResponse(serverRepository())),
          ],
          [getRepositoryPackagesQuery, artifactRepositoryHandler('MAVEN')],
          [getRepositoryStatisticsQuery, statisticsHandler],
        ],
        {},
        {
          typePolicies: { ...globalTypePolicies, ...artifactRegistryTypePolicies },
        },
      );

      const first = await mountAgainst(apolloProvider);
      first.destroy();

      const second = await mountAgainst(apolloProvider);

      expect(statisticsHandler).toHaveBeenCalledTimes(2);
      expect(second.findComponent(RepositorySidebar).props('hostedArtifactsCount')).toBe(
        serverStatistics.packagesCount,
      );
      second.destroy();
    });
  });

  describe('when cached removal permissions are being refreshed', () => {
    let answer;

    const repositoryWith = (deleteRepositoryUpstream) =>
      serverRepository('MAVEN', REPOSITORY_KIND_VIRTUAL, {
        userPermissions: mockRepositoryPermissions({ deleteRepositoryUpstream }),
      });
    const findRemoveItems = () => wrapper.findAllByTestId('remove-upstream-repository');

    beforeEach(async () => {
      const detailHandler = jest.fn().mockReturnValue(
        new Promise((resolve) => {
          answer = resolve;
        }),
      );
      const apolloProvider = createMockApollo(
        [
          [getRepositoryDetailQuery, detailHandler],
          [getRepositoryUpstreamRepositoriesQuery, upstreamRepositoryHandler()],
        ],
        {},
        { typePolicies: { ...globalTypePolicies, ...artifactRegistryTypePolicies } },
      );
      apolloProvider.clients.defaultClient.cache.writeQuery({
        query: getRepositoryDetailQuery,
        variables: { organizationId: ORGANIZATION_GID, name: REPOSITORY_NAME },
        data: organizationResponse(repositoryWith(true)).data,
      });
      router = createRouter(BASE_PATH);
      await router.push(`/${REPOSITORY_NAME}`);

      wrapper = mountExtended(RepositoryDetail, {
        router,
        apolloProvider,
        provide: { organizationGid: ORGANIZATION_GID, slug: SLUG, clientBaseUrl: CLIENT_BASE_URL },
        stubs: {
          BaseLayout,
          DetailLayout,
          PageHeading,
          RepositoryHeading,
          RepositoryActions: true,
          RepositorySidebar: true,
          SetupDrawer: true,
          GlDisclosureDropdown: true,
          GlDisclosureDropdownItem: true,
        },
      });
      await waitForPromises();
    });

    it('renders the upstream rows without removal items until the detail request finishes', () => {
      expect(wrapper.findAllByTestId('upstream-name')).toHaveLength(3);
      expect(wrapper.findAllByTestId('edit-upstream-repository')).toHaveLength(2);
      expect(findRemoveItems()).toHaveLength(0);
    });

    it.each([true, false])(
      'uses the fresh removal verdict %s once the detail request finishes',
      async (allowed) => {
        answer(organizationResponse(repositoryWith(allowed)));
        await waitForPromises();

        expect(wrapper.findAllByTestId('upstream-name')).toHaveLength(3);
        expect(findRemoveItems()).toHaveLength(allowed ? 3 : 0);
      },
    );
  });

  describe('when the cache already holds a denying verdict', () => {
    let detailHandler;
    let answer;
    let second;

    const repositoryWith = (userPermissions) => ({ ...serverRepository(), userPermissions });

    const findEditButton = () => second.findByTestId('edit-repository');
    const findSecondArtifactsSection = () => second.findComponent(ArtifactsSection);

    const mountAgainst = async (apolloProvider) => {
      const localRouter = createRouter(BASE_PATH);
      await localRouter.push({ path: `/${REPOSITORY_NAME}` });

      return shallowMountExtended(RepositoryDetail, {
        router: localRouter,
        apolloProvider,
        provide: { organizationGid: ORGANIZATION_GID, slug: SLUG, clientBaseUrl: CLIENT_BASE_URL },
        stubs: { BaseLayout, DetailLayout, PageHeading, RepositoryHeading },
      });
    };

    beforeEach(async () => {
      detailHandler = jest
        .fn()
        .mockResolvedValueOnce(
          organizationResponse(repositoryWith(mockDeniedRepositoryPermissions())),
        )
        .mockReturnValueOnce(
          new Promise((resolve) => {
            answer = resolve;
          }),
        );
      const apolloProvider = createMockApollo(
        [
          [getRepositoryDetailQuery, detailHandler],
          [getRepositoryPackagesQuery, artifactRepositoryHandler('MAVEN')],
          [getRepositoryStatisticsQuery, statisticsRepositoryHandler()],
        ],
        {},
        { typePolicies: { ...globalTypePolicies, ...artifactRegistryTypePolicies } },
      );

      const first = await mountAgainst(apolloProvider);
      await waitForPromises();
      first.destroy();

      second = await mountAgainst(apolloProvider);
      await nextTick();
    });

    afterEach(() => {
      second.destroy();
    });

    it('re-reads the repository from the network', () => {
      expect(detailHandler).toHaveBeenCalledTimes(2);
    });

    it('renders the cached page with no edit button while the re-read is in flight', () => {
      expect(second.findByTestId('repository-name').text()).toBe(REPOSITORY_NAME);
      expect(findEditButton().exists()).toBe(false);
    });

    it('hands the artifacts section no verdicts while the re-read is in flight', () => {
      expect(findSecondArtifactsSection().exists()).toBe(true);
      expect(findSecondArtifactsSection().props('permissions')).toBeNull();
    });

    it('hands the artifacts section the verdicts once the network answers', async () => {
      answer(organizationResponse(repositoryWith(mockRepositoryPermissions())));
      await waitForPromises();

      expect(findSecondArtifactsSection().props('permissions')).toMatchObject({
        deleteArtifact: true,
      });
    });

    it('renders the edit button once the network answer allows', async () => {
      answer(organizationResponse(repositoryWith(mockRepositoryPermissions())));
      await waitForPromises();

      expect(findEditButton().exists()).toBe(true);
    });

    describe('when the network answer denies again', () => {
      beforeEach(async () => {
        answer(organizationResponse(repositoryWith(mockDeniedRepositoryPermissions())));
        await waitForPromises();
      });

      it('renders no edit button', () => {
        expect(findEditButton().exists()).toBe(false);
      });
    });
  });
});
