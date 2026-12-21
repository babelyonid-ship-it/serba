import Vue from 'vue';
import VueApollo from 'vue-apollo';
import VueRouter from 'vue-router';
import { GlBadge, GlTab, GlTabs } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import setWindowLocation from 'helpers/set_window_location_helper';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import { createAlert } from '~/alert';
import CatalogSearch from '~/ci/catalog/components/list/catalog_search.vue';
import CatalogListSkeletonLoader from '~/ci/catalog/components/list/catalog_list_skeleton_loader.vue';
import CiResourcesList from '~/ci/catalog/components/list/ci_resources_list.vue';
import EmptyState from '~/ci/catalog/components/list/empty_state.vue';
import CiTwoSourceResourcesPage from '~/ci/catalog/components/pages/ci_two_source_resources_page.vue';
import { createRouter } from '~/ci/catalog/router';
import { cacheConfig, resolvers } from '~/ci/catalog/graphql/settings';
import typeDefs from '~/ci/catalog/graphql/typedefs.graphql';
import getCatalogResources from '~/ci/catalog/graphql/queries/get_ci_catalog_resources.query.graphql';
import getCiCatalogBundledResources from '~/ci/catalog/graphql/queries/get_ci_catalog_bundled_resources.query.graphql';
import getCatalogSourceCounts from '~/ci/catalog/graphql/queries/get_ci_catalog_source_counts.query.graphql';
import getCatalogOrganizationTotal from '~/ci/catalog/graphql/queries/get_ci_catalog_organization_total.query.graphql';
import {
  DEFAULT_BUNDLED_SORT_VALUE,
  DEFAULT_SORT_VALUE,
  MIN_ACCESS_LEVEL,
  SCOPE,
  TAB_NAME,
  VERIFICATION_LEVEL_GITLAB_MAINTAINED,
  VERIFICATION_LEVEL_GITLAB_PARTNER_MAINTAINED_BADGE_TEXT,
} from '~/ci/catalog/constants';
import { catalogResponseBody, emptyCatalogResponseBody } from '../../mock';

Vue.use(VueApollo);
Vue.use(VueRouter);
jest.mock('~/alert');

const pageInfo = {
  __typename: 'PageInfo',
  startCursor: 'start',
  endCursor: 'end',
  hasNextPage: true,
  hasPreviousPage: false,
};

const bundledNode = {
  __typename: 'CiCatalogBundledResource',
  id: 'gid://gitlab/Ci::Catalog::BundledResource/1',
  name: 'SAST',
  description: 'Static application security testing',
  fullPath: 'components/sast',
  serverFqdn: 'gitlab.com',
  latestReleasedAt: '2026-02-01T00:00:00Z',
  latestVersionName: '5.2.0',
  versions: {
    __typename: 'CiCatalogBundledResourceVersionConnection',
    nodes: [
      {
        __typename: 'CiCatalogBundledResourceVersion',
        id: 'gid://gitlab/Ci::Catalog::BundledResources::Version/1',
        components: {
          __typename: 'CiCatalogBundledComponentConnection',
          nodes: [
            {
              __typename: 'CiCatalogBundledComponent',
              id: 'gid://gitlab/Ci::Catalog::BundledResources::Component/1',
              name: 'sast',
            },
          ],
        },
      },
    ],
  },
};

const bundledResponse = (nodes = [bundledNode]) => ({
  data: {
    ciCatalogBundledResources: {
      __typename: 'CiCatalogBundledResourceConnection',
      pageInfo,
      nodes,
    },
  },
});

const totalResponse = (count = 3) => ({
  data: { organizationTotal: { __typename: 'CiCatalogResourceConnection', count } },
});

const countsResponse = ({
  organization = 3,
  gitlabMaintained = 5,
  namespaces = 2,
  analytics = 1,
} = {}) => ({
  data: {
    organization: { __typename: 'CiCatalogResourceConnection', count: organization },
    gitlabMaintained: { __typename: 'CiCatalogBundledResourceConnection', count: gitlabMaintained },
    namespaces: { __typename: 'CiCatalogResourceConnection', count: namespaces },
    analytics: { __typename: 'CiCatalogResourceConnection', count: analytics },
  },
});

describe('CiTwoSourceResourcesPage', () => {
  let wrapper;
  let router;
  let orgHandler;
  let bundledHandler;
  let countsHandler;
  let totalHandler;

  const createComponent = () => {
    const mockApollo = createMockApollo(
      [
        [getCatalogResources, orgHandler],
        [getCiCatalogBundledResources, bundledHandler],
        [getCatalogSourceCounts, countsHandler],
        [getCatalogOrganizationTotal, totalHandler],
      ],
      resolvers,
      { cacheConfig, typeDefs },
    );

    router = createRouter('/explore/catalog', CiTwoSourceResourcesPage);

    wrapper = mountExtended(CiTwoSourceResourcesPage, {
      apolloProvider: mockApollo,
      router,
      stubs: {
        CatalogHeader: true,
        CatalogSearch: true,
        CiResourcesList: true,
        EmptyState: true,
      },
    });

    return waitForPromises();
  };

  const findTabs = () => wrapper.findComponent(GlTabs);
  const findBadges = () => wrapper.findAllComponents(GlBadge);
  const findTabItems = () => wrapper.findAllComponents(GlTab);
  const findCallout = () => wrapper.findByTestId('gitlab-maintained-callout');
  const findSearch = () => wrapper.findComponent(CatalogSearch);
  const findList = () => wrapper.findComponent(CiResourcesList);
  const findEmptyState = () => wrapper.findComponent(EmptyState);
  const findSkeletonLoader = () => wrapper.findComponent(CatalogListSkeletonLoader);
  const selectTab = async (index) => {
    findTabs().vm.$emit('input', index);
    await waitForPromises();
  };

  beforeEach(() => {
    setWindowLocation('https://gitlab.test/explore/catalog');
    orgHandler = jest.fn().mockResolvedValue(catalogResponseBody);
    bundledHandler = jest.fn().mockResolvedValue(bundledResponse());
    countsHandler = jest.fn().mockResolvedValue(countsResponse());
    totalHandler = jest.fn().mockResolvedValue(totalResponse());
  });

  describe('while the counts are loading', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows the skeleton loader and does not query a list yet', () => {
      expect(findSkeletonLoader().exists()).toBe(true);
      expect(findTabs().exists()).toBe(false);
      expect(findList().exists()).toBe(false);
      expect(orgHandler).not.toHaveBeenCalled();
      expect(bundledHandler).not.toHaveBeenCalled();
    });
  });

  describe('default tab', () => {
    describe('when the organization has components', () => {
      it('selects the organization tab', async () => {
        await createComponent();

        expect(findTabs().props('value')).toBe(0);
        expect(orgHandler).toHaveBeenCalledTimes(1);
        expect(bundledHandler).not.toHaveBeenCalled();
      });
    });

    describe('when the organization has no components', () => {
      it('selects the GitLab-maintained tab', async () => {
        totalHandler.mockResolvedValue(totalResponse(0));

        await createComponent();

        expect(findTabs().props('value')).toBe(1);
        expect(bundledHandler).toHaveBeenCalledTimes(1);
        expect(orgHandler).not.toHaveBeenCalled();
      });
    });

    describe('when the search matches nothing but the organization has components', () => {
      it('uses the organization tab', async () => {
        setWindowLocation('https://gitlab.test/explore/catalog?search=sast');
        countsHandler.mockResolvedValue(countsResponse({ organization: 0 }));

        await createComponent();

        expect(findTabs().props('value')).toBe(0);
      });
    });

    it('uses the tab from the URL over the default', async () => {
      setWindowLocation('https://gitlab.test/explore/catalog?tab=organization');
      totalHandler.mockResolvedValue(totalResponse(0));

      await createComponent();

      expect(findTabs().props('value')).toBe(0);
      expect(orgHandler).toHaveBeenCalledTimes(1);
      expect(totalHandler).not.toHaveBeenCalled();
    });

    describe('when the search changes', () => {
      it('does not request the total again', async () => {
        totalHandler.mockResolvedValue(totalResponse(0));

        await createComponent();
        findSearch().vm.$emit('update-filters', { searchTerm: 'sast' });
        await waitForPromises();

        expect(countsHandler).toHaveBeenCalledTimes(2);
        expect(totalHandler).toHaveBeenCalledTimes(1);
        expect(findTabs().props('value')).toBe(1);
      });
    });

    describe('when the total fails', () => {
      it('falls back to the organization tab', async () => {
        totalHandler.mockRejectedValue(new Error('total failed'));

        await createComponent();

        expect(findTabs().props('value')).toBe(0);
      });
    });

    describe('when the counts fail', () => {
      it('hides the count badges', async () => {
        countsHandler.mockRejectedValue(new Error('counts failed'));

        await createComponent();

        expect(findBadges()).toHaveLength(0);
        expect(createAlert).toHaveBeenCalledWith({ message: 'counts failed' });
      });
    });
  });

  describe('tab counts', () => {
    it('shows the count of each source in its tab', async () => {
      await createComponent();

      expect(findBadges().wrappers.map((badge) => badge.text())).toEqual(['3', '5', '2', '1']);
    });

    it('labels each count for screen readers', async () => {
      await createComponent();

      expect(findBadges().wrappers.map((badge) => badge.attributes('aria-hidden'))).toEqual([
        'true',
        'true',
        'true',
        'true',
      ]);
      expect(wrapper.findAll('[role="tab"] .gl-sr-only').wrappers.map((s) => s.text())).toEqual([
        '3 components',
        '5 components',
        '2 components',
        '1 component',
      ]);
    });

    it('renders the list inside the active tab panel', async () => {
      await createComponent();

      expect(findTabItems().at(0).findComponent(CiResourcesList).exists()).toBe(true);
      expect(findTabItems().at(1).findComponent(CiResourcesList).exists()).toBe(false);
    });

    it('requests the counts with the search term from the URL', async () => {
      setWindowLocation('https://gitlab.test/explore/catalog?search=sast');

      await createComponent();

      expect(countsHandler).toHaveBeenCalledWith({
        searchTerm: 'sast',
        verificationLevel: null,
        organizationVerificationLevel: null,
        topics: [],
        groupIds: [],
      });
    });

    describe('when the search changes', () => {
      it('refetches the counts', async () => {
        await createComponent();

        findSearch().vm.$emit('update-filters', { searchTerm: 'sast' });
        await waitForPromises();

        expect(countsHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({ searchTerm: 'sast' }),
        );
        expect(findBadges()).toHaveLength(4);
      });
    });
  });

  describe('organization tab', () => {
    beforeEach(async () => {
      await createComponent();
    });

    describe('with a GitLab-maintained verification level in the URL', () => {
      beforeEach(async () => {
        window.gon = { dot_com: true };
        setWindowLocation(
          'https://gitlab.test/explore/catalog?verification_level=GitLab-maintained',
        );
        orgHandler.mockClear();

        await createComponent();
      });

      afterEach(() => {
        window.gon = {};
      });

      it('ignores the level', () => {
        expect(orgHandler).toHaveBeenCalledWith(
          expect.objectContaining({
            verificationLevel: null,
            excludeVerificationLevel: VERIFICATION_LEVEL_GITLAB_MAINTAINED,
          }),
        );
        expect(findSearch().props('initialVerificationLevel')).toBeNull();
      });
    });

    it('queries the catalog without GitLab-maintained resources', () => {
      expect(orgHandler).toHaveBeenCalledWith({
        scope: SCOPE.all,
        minAccessLevel: null,
        searchTerm: null,
        sortValue: DEFAULT_SORT_VALUE,
        verificationLevel: null,
        excludeVerificationLevel: VERIFICATION_LEVEL_GITLAB_MAINTAINED,
        topics: [],
        groupIds: [],
        first: 20,
      });
    });

    it('renders the list with the organization tab and no callout', () => {
      expect(findList().props()).toMatchObject({
        currentTab: TAB_NAME.organization,
        resources: catalogResponseBody.data.ciCatalogResources.nodes,
      });
      expect(findCallout().exists()).toBe(false);
    });

    it('renders the filtered search with the default sorts', () => {
      expect(findSearch().props()).toMatchObject({
        initialSorting: DEFAULT_SORT_VALUE,
        initialSearchTerm: null,
      });
      expect(findSearch().props('availableTokens')).toHaveLength(3);
    });

    it('removes the GitLab-maintained option from the verification level filter', () => {
      expect(findSearch().props('excludedVerificationLevels')).toEqual([
        VERIFICATION_LEVEL_GITLAB_MAINTAINED,
      ]);
    });

    it('sends the selected sort to the server', async () => {
      findSearch().vm.$emit('update-sorting', 'STAR_COUNT_ASC');
      await waitForPromises();

      expect(orgHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({ sortValue: 'STAR_COUNT_ASC' }),
      );
    });

    it('fetches the next page from the server', async () => {
      findList().vm.$emit('on-next-page');
      await waitForPromises();

      expect(orgHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({
          after: catalogResponseBody.data.ciCatalogResources.pageInfo.endCursor,
        }),
      );
    });
  });

  describe('GitLab-maintained tab', () => {
    beforeEach(async () => {
      setWindowLocation('https://gitlab.test/explore/catalog?tab=gitlab_maintained&search=sast');
      await createComponent();
    });

    it('queries the bundled resources with the search and default sort', () => {
      expect(bundledHandler).toHaveBeenCalledWith({
        searchTerm: 'sast',
        sortValue: DEFAULT_BUNDLED_SORT_VALUE,
        first: 20,
      });
    });

    it('renders the trusted components callout', () => {
      expect(findCallout().text()).toContain('Components created and maintained by GitLab');
    });

    it('renders a search with only name and release date sorts', () => {
      expect(findSearch().props('availableTokens')).toEqual([]);
      expect(
        findSearch()
          .props('sortOptions')
          .map(({ value }) => value),
      ).toEqual(['LATEST_RELEASED_AT', 'NAME']);
      expect(findSearch().props('initialSearchTerm')).toBe('sast');
      expect(findSearch().props('excludedVerificationLevels')).toEqual([]);
    });

    it('renders bundled resources in the list shape', () => {
      const [resource] = findList().props('resources');

      expect(findList().props('currentTab')).toBe(TAB_NAME.gitlabMaintained);
      expect(resource).toMatchObject({
        id: bundledNode.id,
        name: 'SAST',
        fullPath: 'components/sast',
        versions: {
          nodes: [
            {
              name: '5.2.0',
              path: null,
              releasedAt: bundledNode.latestReleasedAt,
              components: { nodes: [expect.objectContaining({ name: 'sast' })] },
            },
          ],
        },
      });
    });

    it('marks every bundled resource as GitLab-maintained', async () => {
      bundledHandler.mockResolvedValue(
        bundledResponse([bundledNode, { ...bundledNode, id: `${bundledNode.id}2`, name: 'DAST' }]),
      );
      await createComponent();

      const levels = findList()
        .props('resources')
        .map(({ verificationLevel }) => verificationLevel);

      expect(levels).toEqual([
        VERIFICATION_LEVEL_GITLAB_MAINTAINED,
        VERIFICATION_LEVEL_GITLAB_MAINTAINED,
      ]);
    });

    it('sends the selected sort to the server', async () => {
      findSearch().vm.$emit('update-sorting', 'NAME_ASC');
      await waitForPromises();

      expect(bundledHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({ sortValue: 'NAME_ASC' }),
      );
    });

    it('fetches the next page from the server', async () => {
      findList().vm.$emit('on-next-page');
      await waitForPromises();

      expect(bundledHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({ after: pageInfo.endCursor }),
      );
    });

    describe('when switching to the organization tab', () => {
      it('keeps the search', async () => {
        await selectTab(0);

        expect(orgHandler).toHaveBeenCalledWith(expect.objectContaining({ searchTerm: 'sast' }));
        expect(findSearch().props('initialSearchTerm')).toBe('sast');
      });
    });
  });

  describe('verification level search on Your organization', () => {
    beforeEach(() => {
      window.gon = { dot_com: true };
    });

    afterEach(() => {
      window.gon = {};
    });

    describe('with a visible level in the URL', () => {
      beforeEach(async () => {
        setWindowLocation(
          `https://gitlab.test/explore/catalog?tab=organization&verification_level=${VERIFICATION_LEVEL_GITLAB_PARTNER_MAINTAINED_BADGE_TEXT}`,
        );
        await createComponent();
        findSearch().vm.$emit('update-filters', { searchTerm: 'sast' });
        await waitForPromises();
      });

      it('clears the level the search no longer has', () => {
        expect(window.location.search).not.toContain('verification_level');
      });
    });

    describe('with the hidden GitLab-maintained level in the URL', () => {
      beforeEach(async () => {
        setWindowLocation(
          'https://gitlab.test/explore/catalog?tab=organization&verification_level=GitLab-maintained',
        );
        await createComponent();
        findSearch().vm.$emit('update-filters', {
          searchTerm: 'sast',
          verificationLevel: VERIFICATION_LEVEL_GITLAB_PARTNER_MAINTAINED_BADGE_TEXT,
        });
        await waitForPromises();
      });

      it('replaces it with the level the search sets', () => {
        expect(new URLSearchParams(window.location.search).get('verification_level')).toBe(
          VERIFICATION_LEVEL_GITLAB_PARTNER_MAINTAINED_BADGE_TEXT,
        );
      });
    });
  });

  describe('Your groups tab', () => {
    beforeEach(async () => {
      await createComponent();
      await selectTab(2);
    });

    it('lists every component of the groups the user belongs to, GitLab-maintained ones included', () => {
      expect(orgHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({
          scope: SCOPE.namespaces,
          minAccessLevel: null,
          excludeVerificationLevel: null,
        }),
      );
      expect(findList().props('currentTab')).toBe(TAB_NAME.namespaces);
      expect(window.location.search).toBe('?tab=namespaces');
    });

    it('shows the organization filters with the GitLab-maintained option', () => {
      expect(findCallout().exists()).toBe(false);
      expect(findSearch().props('initialVerificationLevel')).toBeNull();
      expect(findSearch().props('excludedVerificationLevels')).toEqual([]);
    });

    describe('with a GitLab-maintained verification level in the URL', () => {
      beforeEach(async () => {
        window.gon = { dot_com: true };
        setWindowLocation(
          'https://gitlab.test/explore/catalog?tab=namespaces&verification_level=GitLab-maintained',
        );
        orgHandler.mockClear();
        countsHandler.mockClear();

        await createComponent();
      });

      afterEach(() => {
        window.gon = {};
      });

      it('filters the list to GitLab-maintained components', () => {
        expect(orgHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({
            scope: SCOPE.namespaces,
            verificationLevel: VERIFICATION_LEVEL_GITLAB_MAINTAINED,
            excludeVerificationLevel: null,
          }),
        );
        expect(findSearch().props('initialVerificationLevel')).toBe('GitLab-maintained');
      });

      it('applies the level to every count except Your organization', () => {
        expect(countsHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({
            verificationLevel: VERIFICATION_LEVEL_GITLAB_MAINTAINED,
            organizationVerificationLevel: null,
          }),
        );
      });

      describe('when switching to Your organization', () => {
        beforeEach(async () => {
          await selectTab(0);
        });

        it('ignores the level and keeps it in the URL', () => {
          expect(orgHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({
              scope: SCOPE.all,
              verificationLevel: null,
              excludeVerificationLevel: VERIFICATION_LEVEL_GITLAB_MAINTAINED,
            }),
          );
          expect(findSearch().props('initialVerificationLevel')).toBeNull();
          expect(window.location.search).toContain('verification_level=GitLab-maintained');
        });

        describe('and searching there', () => {
          beforeEach(async () => {
            findSearch().vm.$emit('update-filters', { searchTerm: 'sast' });
            await waitForPromises();
          });

          it('keeps the hidden level in the URL', () => {
            expect(window.location.search).toContain('verification_level=GitLab-maintained');
            expect(window.location.search).toContain('search=sast');
          });
        });

        describe('when switching back to Your groups', () => {
          beforeEach(async () => {
            await selectTab(2);
          });

          it('shows the level again', () => {
            expect(findSearch().props('initialVerificationLevel')).toBe('GitLab-maintained');
            expect(findSearch().props('excludedVerificationLevels')).toEqual([]);
            expect(window.location.search).toContain('verification_level=GitLab-maintained');
          });
        });
      });

      describe('and a search on Your groups drops the level', () => {
        beforeEach(async () => {
          findSearch().vm.$emit('update-filters', { searchTerm: 'sast' });
          await waitForPromises();
        });

        it('clears it from the URL', () => {
          expect(window.location.search).not.toContain('verification_level');
        });
      });
    });
  });

  describe('Analytics tab', () => {
    describe('with a GitLab-maintained verification level in the URL', () => {
      beforeEach(async () => {
        window.gon = { dot_com: true };
        setWindowLocation(
          'https://gitlab.test/explore/catalog?tab=analytics&verification_level=GitLab-maintained',
        );
        orgHandler.mockClear();

        await createComponent();
      });

      afterEach(() => {
        window.gon = {};
      });

      it('filters the analytics list to GitLab-maintained components', () => {
        expect(orgHandler).toHaveBeenLastCalledWith(
          expect.objectContaining({
            minAccessLevel: MIN_ACCESS_LEVEL,
            verificationLevel: VERIFICATION_LEVEL_GITLAB_MAINTAINED,
          }),
        );
        expect(findSearch().props('excludedVerificationLevels')).toEqual([]);
      });
    });

    const { bindInternalEventDocument } = useMockInternalEventsTracking();

    it('lists every component the user maintains, GitLab-maintained ones included, in the analytics view', async () => {
      await createComponent();
      await selectTab(3);

      expect(orgHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({
          scope: SCOPE.namespaces,
          minAccessLevel: MIN_ACCESS_LEVEL,
          excludeVerificationLevel: null,
        }),
      );
      expect(findList().props('currentTab')).toBe(TAB_NAME.analytics);
    });

    it('tracks the switch to the tab', async () => {
      await createComponent();
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      await selectTab(3);

      expect(trackEventSpy).toHaveBeenCalledWith(
        'click_analytics_tab_on_ci_catalog',
        {},
        undefined,
      );
    });

    it('opens from the URL without tracking a switch', async () => {
      setWindowLocation('https://gitlab.test/explore/catalog?tab=analytics');
      await createComponent();
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

      expect(findTabs().props('value')).toBe(3);
      expect(trackEventSpy).not.toHaveBeenCalled();
    });
  });

  describe('tab in the URL', () => {
    it('adds the selected tab to the URL', async () => {
      await createComponent();

      await selectTab(1);

      expect(window.location.search).toBe('?tab=gitlab_maintained');
      expect(bundledHandler).toHaveBeenCalledTimes(1);
    });

    it('keeps the search in the URL after a tab change', async () => {
      await createComponent();
      findSearch().vm.$emit('update-filters', { searchTerm: 'sast' });
      await waitForPromises();

      await selectTab(1);

      expect(router.currentRoute.query).toEqual({ search: 'sast', tab: 'gitlab_maintained' });
    });

    it('restores the search from the route', async () => {
      await createComponent();
      findSearch().vm.$emit('update-filters', { searchTerm: 'sast' });
      await waitForPromises();

      await router.push({ query: {} });
      await waitForPromises();

      expect(findSearch().props('initialSearchTerm')).toBeNull();
    });

    it('keeps the same search bar after a submit so focus stays', async () => {
      await createComponent();
      const search = findSearch().vm;

      search.$emit('update-filters', { searchTerm: 'sast' });
      await waitForPromises();

      expect(findSearch().vm).toBe(search);
    });

    it('resets the search bar after an outside route change', async () => {
      await createComponent();
      findSearch().vm.$emit('update-filters', { searchTerm: 'sast' });
      await waitForPromises();
      const search = findSearch().vm;

      await router.push({ query: { search: 'dast' } });
      await waitForPromises();

      expect(findSearch().vm).not.toBe(search);
      expect(findSearch().props('initialSearchTerm')).toBe('dast');
    });

    it('accepts repeated filter keys in the URL', async () => {
      setWindowLocation('https://gitlab.test/explore/catalog?topics=a&topics=b&search=x&search=y');

      await createComponent();

      expect(orgHandler).toHaveBeenCalledWith(
        expect.objectContaining({ searchTerm: 'x', topics: ['a', 'b'] }),
      );
    });

    it('follows the tab from the route', async () => {
      setWindowLocation('https://gitlab.test/explore/catalog?tab=organization');
      await createComponent();
      await selectTab(1);

      await router.push({ query: { tab: 'organization' } });
      await waitForPromises();

      expect(findTabs().props('value')).toBe(0);
    });
  });

  describe('empty states', () => {
    it('shows the organization empty state', async () => {
      orgHandler.mockResolvedValue(emptyCatalogResponseBody);

      await createComponent();

      expect(findEmptyState().props()).toMatchObject({
        currentTab: TAB_NAME.organization,
        searchTerm: null,
      });
    });

    it('shows the GitLab-maintained empty state', async () => {
      bundledHandler.mockResolvedValue(bundledResponse([]));
      totalHandler.mockResolvedValue(totalResponse(0));
      countsHandler.mockResolvedValue(countsResponse({ gitlabMaintained: 0 }));

      await createComponent();

      expect(findEmptyState().props()).toMatchObject({
        currentTab: TAB_NAME.gitlabMaintained,
        searchTerm: null,
      });
    });
  });
});
