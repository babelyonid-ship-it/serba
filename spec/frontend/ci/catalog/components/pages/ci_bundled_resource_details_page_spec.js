import Vue from 'vue';
import VueApollo from 'vue-apollo';
import VueRouter from 'vue-router';
import { GlEmptyState } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import { cacheConfig } from '~/ci/catalog/graphql/settings';
import getCiCatalogBundledResourceDetails from '~/ci/catalog/graphql/queries/get_ci_catalog_bundled_resource_details.query.graphql';
import getCiCatalogBundledResourceVersions from '~/ci/catalog/graphql/queries/get_ci_catalog_bundled_resource_versions.query.graphql';
import CiBundledResourceDetailsPage from '~/ci/catalog/components/pages/ci_bundled_resource_details_page.vue';
import CiResourceDetails from '~/ci/catalog/components/details/ci_resource_details.vue';
import CiResourceHeader from '~/ci/catalog/components/details/ci_resource_header.vue';
import { createRouter } from '~/ci/catalog/router/index';
import { createRoutes } from '~/ci/catalog/router/routes';
import {
  CI_BUNDLED_RESOURCE_DETAILS_PAGE_NAME,
  CI_RESOURCE_DETAILS_PAGE_NAME,
} from '~/ci/catalog/router/constants';

jest.mock('~/alert');

Vue.use(VueApollo);
Vue.use(VueRouter);

const fullPath = 'components/sast';
const resourceId = '1';
const latestVersion = {
  __typename: 'CiCatalogBundledResourceVersion',
  id: 'gid://gitlab/Ci::Catalog::BundledResources::Version/3',
  name: '2.0.0',
  releasedAt: '2026-11-02T00:00:00Z',
};
const previousVersion = {
  __typename: 'CiCatalogBundledResourceVersion',
  id: 'gid://gitlab/Ci::Catalog::BundledResources::Version/2',
  name: 'v1.1.0',
  releasedAt: '2026-10-01T00:00:00Z',
};
const component = {
  __typename: 'CiCatalogBundledComponent',
  id: 'gid://gitlab/Ci::Catalog::BundledResources::Component/1',
  name: 'sast',
  includePath: 'gitlab.com/components/sast/sast@2.0.0',
  description: 'Runs SAST',
  inputs: [],
};

const versionsResponse = (nodes) => ({
  data: {
    ciCatalogBundledResource: {
      __typename: 'CiCatalogBundledResource',
      id: resourceId,
      versions: { __typename: 'CiCatalogBundledResourceVersionConnection', nodes },
    },
  },
});

const detailsResponse = (versionNodes) => ({
  data: {
    ciCatalogBundledResource: {
      __typename: 'CiCatalogBundledResource',
      id: resourceId,
      name: 'SAST',
      description: 'Static application security testing',
      fullPath,
      latestVersionName: latestVersion.name,
      versions: {
        __typename: 'CiCatalogBundledResourceVersionConnection',
        nodes: versionNodes.map((version) => ({
          ...version,
          readmeHtml: `<h1>${version.name} readme</h1>`,
          components: {
            __typename: 'CiCatalogBundledComponentConnection',
            nodes: [component],
          },
        })),
      },
    },
  },
});

describe('CiBundledResourceDetailsPage', () => {
  let wrapper;
  let router;
  let detailsHandler;
  let versionsHandler;

  const findHeader = () => wrapper.findComponent(CiResourceHeader);
  const findDetails = () => wrapper.findComponent(CiResourceDetails);
  const findEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findHelpText = () => wrapper.findByTestId('gitlab-maintained-help-text');

  const createComponent = async ({ query = {} } = {}) => {
    await router.push({ path: `/-/gitlab-maintained/${fullPath}`, query });

    wrapper = shallowMountExtended(CiBundledResourceDetailsPage, {
      router,
      provide: { bundledServerFqdn: 'staging.gitlab.com' },
      apolloProvider: createMockApollo(
        [
          [getCiCatalogBundledResourceDetails, detailsHandler],
          [getCiCatalogBundledResourceVersions, versionsHandler],
        ],
        undefined,
        cacheConfig,
      ),
    });
  };

  beforeEach(() => {
    window.gon = { features: { ciCatalogBundledComponents: true } };
    router = createRouter('/', { name: 'page-component', template: '<div>Hello</div>' });

    detailsHandler = jest.fn().mockResolvedValue(detailsResponse([latestVersion]));
    versionsHandler = jest
      .fn()
      .mockResolvedValue(versionsResponse([latestVersion, previousVersion]));
  });

  describe('route', () => {
    const routeNames = () => createRoutes({}).map(({ name }) => name);

    it('is registered before the project-backed route, which matches any path', () => {
      const route = createRoutes({}).find(
        ({ name }) => name === CI_BUNDLED_RESOURCE_DETAILS_PAGE_NAME,
      );

      expect(route).toMatchObject({
        path: '/-/gitlab-maintained/:id+',
        component: CiBundledResourceDetailsPage,
      });
      expect(routeNames().indexOf(CI_BUNDLED_RESOURCE_DETAILS_PAGE_NAME)).toBeLessThan(
        routeNames().indexOf(CI_RESOURCE_DETAILS_PAGE_NAME),
      );
    });

    describe('when the ci_catalog_bundled_components flag is disabled', () => {
      beforeEach(() => {
        window.gon = { features: { ciCatalogBundledComponents: false } };
      });

      it('is not registered', () => {
        expect(routeNames()).not.toContain(CI_BUNDLED_RESOURCE_DETAILS_PAGE_NAME);
        expect(routeNames()).toContain(CI_RESOURCE_DETAILS_PAGE_NAME);
      });
    });
  });

  describe('while loading', () => {
    beforeEach(async () => {
      detailsHandler.mockReturnValue(new Promise(() => {}));
      await createComponent();
    });

    it('passes the loading state to the header', () => {
      expect(findHeader().props('isLoadingData')).toBe(true);
    });

    it('does not render the details or the not-found state', () => {
      expect(findDetails().exists()).toBe(false);
      expect(findEmptyState().exists()).toBe(false);
    });
  });

  describe('when the resource has loaded', () => {
    beforeEach(async () => {
      await createComponent();
      await waitForPromises();
    });

    it('queries the latest version with the instance FQDN and the path from the URL', () => {
      expect(detailsHandler).toHaveBeenCalledWith({
        serverFqdn: 'staging.gitlab.com',
        fullPath,
        version: null,
      });
      expect(versionsHandler).toHaveBeenCalledWith({
        serverFqdn: 'staging.gitlab.com',
        fullPath,
        search: '',
      });
    });

    it('passes the resource to the header without source-project links', () => {
      expect(findHeader().props()).toMatchObject({
        isLoadingData: false,
        isBundled: true,
        resource: {
          id: resourceId,
          name: 'SAST',
          description: 'Static application security testing',
          webPath: fullPath,
          verificationLevel: 'GITLAB_MAINTAINED',
          versions: { nodes: [expect.objectContaining({ id: latestVersion.id })] },
        },
        versions: [
          { value: latestVersion.id, text: '2.0.0', releasedAt: '2026-11-02' },
          { value: previousVersion.id, text: 'v1.1.0', releasedAt: '2026-10-01' },
        ],
        initialVersionId: latestVersion.id,
        latestVersionName: '2.0.0',
      });
    });

    it('passes the readme and components to the details without usage counts', () => {
      expect(findDetails().props()).toMatchObject({
        components: [component],
        readmeHtml: '<h1>2.0.0 readme</h1>',
        showUsageCount: false,
      });
    });

    it('renders the GitLab-maintained help text', () => {
      expect(findHelpText().text()).toBe(
        "Components created and maintained by GitLab, available to everyone in your organization. These are your organization's trusted components.",
      );
    });

    it('does not render the not-found state', () => {
      expect(findEmptyState().exists()).toBe(false);
    });
  });

  describe('when the header selects a version', () => {
    beforeEach(async () => {
      await createComponent();
      await waitForPromises();

      detailsHandler.mockResolvedValue(detailsResponse([previousVersion]));
      findHeader().vm.$emit('version-selected', 'v1.1.0');
      await waitForPromises();
    });

    it('queries that version', () => {
      expect(detailsHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({ version: 'v1.1.0' }),
      );
    });

    it('selects the returned version in the header', () => {
      expect(findHeader().props('initialVersionId')).toBe(previousVersion.id);
    });

    it('passes the readme of that version to the details', () => {
      expect(findDetails().props('readmeHtml')).toBe('<h1>v1.1.0 readme</h1>');
    });
  });

  describe('when the URL has a version', () => {
    beforeEach(async () => {
      detailsHandler.mockResolvedValue(detailsResponse([previousVersion]));
      await createComponent({ query: { version: '1.1.0' } });
      await waitForPromises();
    });

    it('queries that version', () => {
      expect(detailsHandler).toHaveBeenCalledWith(expect.objectContaining({ version: '1.1.0' }));
    });

    it('selects the version the server matched', () => {
      expect(findHeader().props('initialVersionId')).toBe(previousVersion.id);
    });
  });

  describe('when the selected version is not in the version list', () => {
    beforeEach(async () => {
      versionsHandler.mockResolvedValue(versionsResponse([latestVersion]));
      detailsHandler.mockResolvedValue(detailsResponse([previousVersion]));
      await createComponent({ query: { version: 'v1.1.0' } });
      await waitForPromises();
    });

    it('adds it to the versions passed to the header', () => {
      expect(findHeader().props('versions')).toEqual([
        { value: latestVersion.id, text: '2.0.0', releasedAt: '2026-11-02' },
        { value: previousVersion.id, text: 'v1.1.0', releasedAt: '2026-10-01' },
      ]);
    });
  });

  describe('when the header searches versions', () => {
    beforeEach(async () => {
      await createComponent();
      await waitForPromises();

      versionsHandler.mockResolvedValue(versionsResponse([previousVersion]));
      findHeader().vm.$emit('version-search', '1.1');
      await waitForPromises();
    });

    it('queries the versions with the search term', () => {
      expect(versionsHandler).toHaveBeenLastCalledWith(expect.objectContaining({ search: '1.1' }));
    });

    it('passes only the matching versions to the header', () => {
      expect(findHeader().props('versions')).toEqual([
        { value: previousVersion.id, text: 'v1.1.0', releasedAt: '2026-10-01' },
      ]);
    });
  });

  describe('not found', () => {
    it.each`
      scenario                 | response
      ${'an unknown resource'} | ${{ data: { ciCatalogBundledResource: null } }}
      ${'an unknown version'}  | ${detailsResponse([])}
    `('renders the not-found state for $scenario', async ({ response }) => {
      detailsHandler.mockResolvedValue(response);
      await createComponent({ query: { version: '9.9.9' } });
      await waitForPromises();

      expect(findEmptyState().props()).toMatchObject({
        title: 'No component available',
        primaryButtonLink: '/explore/catalog?tab=gitlab_maintained',
      });
      expect(findHeader().exists()).toBe(false);
      expect(findDetails().exists()).toBe(false);
      expect(createAlert).not.toHaveBeenCalled();
    });

    describe('with a failing query', () => {
      beforeEach(async () => {
        detailsHandler.mockRejectedValue(new Error('error'));
        await createComponent();
        await waitForPromises();
      });

      it('renders the not-found state and an alert', () => {
        expect(findEmptyState().exists()).toBe(true);
        expect(createAlert).toHaveBeenCalledWith({ message: 'error' });
      });
    });
  });
});
