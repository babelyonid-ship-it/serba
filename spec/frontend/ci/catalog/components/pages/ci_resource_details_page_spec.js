import Vue from 'vue';
import VueApollo from 'vue-apollo';
import VueRouter from 'vue-router';
import { GlEmptyState } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { cacheConfig } from '~/ci/catalog/graphql/settings';
import { cleanLeadingSeparator } from '~/lib/utils/url_utility';
import { createAlert } from '~/alert';

import getCiCatalogResourceComponents from '~/ci/catalog/graphql/queries/get_ci_catalog_resource_components.query.graphql';
import getCiCatalogResourceReadme from '~/ci/catalog/graphql/queries/get_ci_catalog_resource_readme.query.graphql';
import getCiCatalogResourceSharedData from '~/ci/catalog/graphql/queries/get_ci_catalog_resource_shared_data.query.graphql';
import getCiCatalogResourceVersions from '~/ci/catalog/graphql/queries/get_ci_catalog_resource_versions.query.graphql';

import CiResourceDetails from 'ee_else_ce/ci/catalog/components/details/ci_resource_details.vue';
import CiResourceDetailsPage from '~/ci/catalog/components/pages/ci_resource_details_page.vue';
import CiResourceHeader from '~/ci/catalog/components/details/ci_resource_header.vue';
import CiResourceHeaderSkeletonLoader from '~/ci/catalog/components/details/ci_resource_header_skeleton_loader.vue';

import { createRouter } from '~/ci/catalog/router/index';
import { CI_RESOURCE_DETAILS_PAGE_NAME } from '~/ci/catalog/router/constants';
import { catalogSharedDataMock, mockComponents, mockVersionsResponse } from '../../mock';

jest.mock('~/alert');

Vue.use(VueApollo);
Vue.use(VueRouter);

const defaultSharedData = { ...catalogSharedDataMock.data.ciCatalogResource };
const mockComponentNodes = mockComponents.data.ciCatalogResource.versions.nodes[0].components.nodes;
const readmeHtml = '<h1>Readme</h1>';

const versionResponse = (versionFields) => ({
  data: {
    ciCatalogResource: {
      __typename: 'CiCatalogResource',
      id: defaultSharedData.id,
      webPath: defaultSharedData.webPath,
      versions: {
        __typename: 'CiCatalogResourceVersionConnection',
        nodes: [
          {
            __typename: 'CiCatalogResourceVersion',
            id: 'gid://gitlab/Ci::Catalog::Resources::Version/2',
            ...versionFields,
          },
        ],
      },
    },
  },
});

const mockComponentsResponse = versionResponse({
  components: { ...mockComponents.data.ciCatalogResource.versions.nodes[0].components },
});
const mockReadmeResponse = versionResponse({ readmeHtml });
const baseRoute = '/';
const resourcesPageComponentStub = {
  name: 'page-component',
  template: '<div>Hello</div>',
};

describe('CiResourceDetailsPage', () => {
  let wrapper;
  let sharedDataResponse;
  let versionsResponse;
  let componentsResponse;
  let readmeResponse;
  let router;

  const defaultProps = {};

  const findDetailsComponent = () => wrapper.findComponent(CiResourceDetails);
  const findHeaderComponent = () => wrapper.findComponent(CiResourceHeader);
  const findEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findHeaderSkeletonLoader = () => wrapper.findComponent(CiResourceHeaderSkeletonLoader);

  const createComponent = () => {
    const handlers = [
      [getCiCatalogResourceVersions, versionsResponse],
      [getCiCatalogResourceSharedData, sharedDataResponse],
      [getCiCatalogResourceComponents, componentsResponse],
      [getCiCatalogResourceReadme, readmeResponse],
    ];

    const mockApollo = createMockApollo(handlers, undefined, cacheConfig);

    wrapper = shallowMount(CiResourceDetailsPage, {
      router,
      apolloProvider: mockApollo,
      propsData: {
        ...defaultProps,
      },
    });
  };

  beforeEach(async () => {
    sharedDataResponse = jest.fn();
    versionsResponse = jest.fn();
    componentsResponse = jest.fn().mockResolvedValue(mockComponentsResponse);
    readmeResponse = jest.fn().mockResolvedValue(mockReadmeResponse);

    router = createRouter(baseRoute, resourcesPageComponentStub);

    await router.push({
      name: CI_RESOURCE_DETAILS_PAGE_NAME,
      params: { id: defaultSharedData.webPath },
    });
  });

  describe('when the app is loading', () => {
    beforeEach(() => {
      versionsResponse.mockResolvedValue(mockVersionsResponse);
      sharedDataResponse.mockResolvedValue(catalogSharedDataMock);
      createComponent();
    });

    it('does not render the header skeleton', () => {
      expect(findHeaderSkeletonLoader().exists()).toBe(false);
    });

    it('passes all loading state to the header component as true', () => {
      expect(findHeaderComponent().props()).toMatchObject({
        isLoadingData: true,
      });
    });
  });

  describe('and there are no resources', () => {
    beforeEach(async () => {
      const mockError = new Error('error');
      sharedDataResponse.mockRejectedValue(mockError);

      createComponent();
      await waitForPromises();
    });

    it('renders the empty state linking back to the catalog', () => {
      expect(findDetailsComponent().exists()).toBe(false);
      expect(findEmptyState().exists()).toBe(true);
      expect(findEmptyState().props('primaryButtonLink')).toBe('/explore/catalog');
    });

    it('does not query the components or readme', () => {
      expect(componentsResponse).not.toHaveBeenCalled();
      expect(readmeResponse).not.toHaveBeenCalled();
    });
  });

  describe('when data has loaded', () => {
    beforeEach(async () => {
      versionsResponse.mockResolvedValue(mockVersionsResponse);
      sharedDataResponse.mockResolvedValue(catalogSharedDataMock);
      createComponent();

      await waitForPromises();
    });

    it('does not render the header skeleton loader', () => {
      expect(findHeaderSkeletonLoader().exists()).toBe(false);
    });

    describe('Catalog header', () => {
      it('exists', () => {
        expect(findHeaderComponent().exists()).toBe(true);
      });

      it('passes expected props', () => {
        expect(findHeaderComponent().props()).toMatchObject({
          isLoadingData: false,
          resource: defaultSharedData,
          versions: [
            {
              value: 'gid://gitlab/Ci::Catalog::Resources::Version/2',
              text: '1.1.0',
              releasedAt: '2026-02-15',
            },
            {
              value: 'gid://gitlab/Ci::Catalog::Resources::Version/1',
              text: '1.0.0',
              releasedAt: '2024-02-15',
            },
          ],
          initialVersionId: 'gid://gitlab/Ci::Catalog::Resources::Version/2',
          latestVersionName: '1.1.0',
        });
      });
    });

    describe('Catalog details', () => {
      it('exists', () => {
        expect(findDetailsComponent().exists()).toBe(true);
      });

      it('passes expected props', () => {
        expect(findDetailsComponent().props()).toMatchObject({
          resourcePath: cleanLeadingSeparator(defaultSharedData.webPath),
          components: mockComponentNodes,
          isLoadingComponents: false,
          readmeHtml,
          isLoadingReadme: false,
        });
      });

      it('queries the components and readme of the selected version', () => {
        const variables = {
          fullPath: cleanLeadingSeparator(defaultSharedData.webPath),
          version: '1.1.0',
        };

        expect(componentsResponse).toHaveBeenCalledWith(variables);
        expect(readmeResponse).toHaveBeenCalledWith(variables);
      });
    });
  });

  describe('when the components query fails', () => {
    beforeEach(async () => {
      versionsResponse.mockResolvedValue(mockVersionsResponse);
      sharedDataResponse.mockResolvedValue(catalogSharedDataMock);
      componentsResponse.mockRejectedValue(new Error('error'));
      createComponent();
      await waitForPromises();
    });

    it('shows an alert', () => {
      expect(createAlert).toHaveBeenCalledWith({
        message: "There was an error fetching this resource's components",
      });
    });

    it('passes no components to the details component', () => {
      expect(findDetailsComponent().props()).toMatchObject({
        components: [],
        isLoadingComponents: false,
      });
    });
  });

  describe('when the readme query fails', () => {
    beforeEach(async () => {
      versionsResponse.mockResolvedValue(mockVersionsResponse);
      sharedDataResponse.mockResolvedValue(catalogSharedDataMock);
      readmeResponse.mockRejectedValue(new Error('error'));
      createComponent();
      await waitForPromises();
    });

    it('shows an alert', () => {
      expect(createAlert).toHaveBeenCalledWith({
        message: "There was a problem loading this project's readme content.",
      });
    });
  });

  describe('version selection', () => {
    beforeEach(async () => {
      versionsResponse.mockResolvedValue(mockVersionsResponse);
      sharedDataResponse.mockResolvedValue(catalogSharedDataMock);
      createComponent();
      await waitForPromises();
    });

    it('queries the components and readme of the version the header emits', async () => {
      await findHeaderComponent().vm.$emit('version-selected', '1.0.0');
      await waitForPromises();

      expect(componentsResponse).toHaveBeenLastCalledWith(
        expect.objectContaining({ version: '1.0.0' }),
      );
      expect(readmeResponse).toHaveBeenLastCalledWith(
        expect.objectContaining({ version: '1.0.0' }),
      );
    });
  });

  describe('version from URL', () => {
    describe('when URL version is in the list', () => {
      beforeEach(async () => {
        await router.push({
          name: CI_RESOURCE_DETAILS_PAGE_NAME,
          params: { id: defaultSharedData.webPath },
          query: { version: '1.0.0' },
        });

        versionsResponse.mockResolvedValue(mockVersionsResponse);
        sharedDataResponse.mockResolvedValue(catalogSharedDataMock);
        createComponent();
        await waitForPromises();
      });

      it('selects version from URL query parameter', () => {
        expect(findHeaderComponent().props('initialVersionId')).toBe(
          'gid://gitlab/Ci::Catalog::Resources::Version/1',
        );
        expect(componentsResponse).toHaveBeenLastCalledWith(
          expect.objectContaining({ version: '1.0.0' }),
        );
      });
    });

    describe('when URL version is not in the list', () => {
      beforeEach(async () => {
        await router.push({
          name: CI_RESOURCE_DETAILS_PAGE_NAME,
          params: { id: defaultSharedData.webPath },
          query: { version: '0.5.0' },
        });

        versionsResponse.mockResolvedValue(mockVersionsResponse);
        sharedDataResponse.mockResolvedValue(catalogSharedDataMock);
        createComponent();
        await waitForPromises();
      });

      it('creates an empty version entry', () => {
        const headerProps = findHeaderComponent().props();

        expect(headerProps.initialVersionId).toBe('0');
        expect(headerProps.versions).toEqual([
          {
            value: 'gid://gitlab/Ci::Catalog::Resources::Version/2',
            text: '1.1.0',
            releasedAt: '2026-02-15',
          },
          {
            value: 'gid://gitlab/Ci::Catalog::Resources::Version/1',
            text: '1.0.0',
            releasedAt: '2024-02-15',
          },
          {
            text: '0.5.0',
            value: '0',
          },
        ]);
        expect(componentsResponse).toHaveBeenLastCalledWith(
          expect.objectContaining({ version: '0.5.0' }),
        );
      });
    });
  });

  describe('version search', () => {
    beforeEach(async () => {
      versionsResponse.mockResolvedValue(mockVersionsResponse);
      sharedDataResponse.mockResolvedValue(catalogSharedDataMock);
      createComponent();
      await waitForPromises();
    });

    describe('when header emits version-search', () => {
      it('re-queries versions', async () => {
        const initialCallCount = versionsResponse.mock.calls.length;

        findHeaderComponent().vm.$emit('version-search', '1.0');
        await waitForPromises();

        expect(versionsResponse).toHaveBeenCalledTimes(initialCallCount + 1);
        expect(versionsResponse).toHaveBeenLastCalledWith(
          expect.objectContaining({ search: '1.0' }),
        );
      });
    });

    it('sets `isSearchingVersions` while searching', async () => {
      expect(findHeaderComponent().props('isSearchingVersions')).toBe(false);
      findHeaderComponent().vm.$emit('version-search', '2.0');

      await jest.runOnlyPendingTimers();
      expect(findHeaderComponent().props('isSearchingVersions')).toBe(true);

      await waitForPromises();
      expect(findHeaderComponent().props('isSearchingVersions')).toBe(false);
    });

    describe('when search results arrive', () => {
      it('does not reset selectedVersion', async () => {
        expect(componentsResponse).toHaveBeenLastCalledWith(
          expect.objectContaining({ version: '1.1.0' }),
        );

        const searchResults = {
          data: {
            ciCatalogResource: {
              id: 'gid://gitlab/CiCatalogResource/1',
              webPath: '/path/to/project',
              versions: {
                nodes: [
                  {
                    id: 'gid://gitlab/Ci::Catalog::Resources::Version/1',
                    name: '1.0.0',
                    releasedAt: '2024-02-15T00:00:00Z',
                  },
                ],
              },
            },
          },
        };

        versionsResponse.mockResolvedValue(searchResults);
        findHeaderComponent().vm.$emit('version-search', '1.0');
        await waitForPromises();

        expect(componentsResponse).toHaveBeenLastCalledWith(
          expect.objectContaining({ version: '1.1.0' }),
        );
        expect(findHeaderComponent().props('initialVersionId')).toBe(
          'gid://gitlab/Ci::Catalog::Resources::Version/2',
        );
      });
    });
  });
});
