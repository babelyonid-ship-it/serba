<script>
import { GlBadge, GlIcon, GlLoadingIcon, GlTab, GlTabs } from '@gitlab/ui';
import { isEqual } from 'lodash-es';
import { createAlert } from '~/alert';
import { __, n__, s__ } from '~/locale';
import { InternalEvents } from '~/tracking';
import { convertToGraphQLId } from '~/graphql_shared/utils';
import { TYPENAME_GROUP } from '~/graphql_shared/constants';
import { ciCatalogResourcesItemsCount } from '../../graphql/settings';
import getCatalogResources from '../../graphql/queries/get_ci_catalog_resources.query.graphql';
import getCiCatalogBundledResources from '../../graphql/queries/get_ci_catalog_bundled_resources.query.graphql';
import getCatalogSourceCounts from '../../graphql/queries/get_ci_catalog_source_counts.query.graphql';
import getCatalogOrganizationTotal from '../../graphql/queries/get_ci_catalog_organization_total.query.graphql';
import {
  DEFAULT_BUNDLED_SORT_VALUE,
  DEFAULT_SORT_VALUE,
  MIN_ACCESS_LEVEL,
  SCOPE,
  SORT_OPTION_NAME,
  SORT_OPTION_RELEASED,
  TAB_NAME,
  VERIFICATION_LEVEL_GITLAB_MAINTAINED,
  VERIFICATION_LEVEL_GITLAB_MAINTAINED_ICON,
} from '../../constants';
import {
  TWO_SOURCE_TAB_NAMES,
  filtersKeyFromQuery,
  listFromQuery,
  mergeQuery,
  orgVerificationLevel,
  stringFromQuery,
  tabFromQuery,
  toListResource,
  verificationLevelFromText,
  verificationLevelToEnum,
} from '../../utils';
import CatalogHeader from '../list/catalog_header.vue';
import CatalogListSkeletonLoader from '../list/catalog_list_skeleton_loader.vue';
import CatalogSearch from '../list/catalog_search.vue';
import CiResourcesList from '../list/ci_resources_list.vue';
import EmptyState from '../list/empty_state.vue';

export default {
  name: 'CiTwoSourceResourcesPage',
  components: {
    CatalogHeader,
    CatalogListSkeletonLoader,
    CatalogSearch,
    CiResourcesList,
    EmptyState,
    GlBadge,
    GlIcon,
    GlLoadingIcon,
    GlTab,
    GlTabs,
  },
  mixins: [InternalEvents.mixin()],
  data() {
    return {
      counts: null,
      defaultTab: null,
      orgResources: { nodes: [], pageInfo: {} },
      bundledResources: { nodes: [], pageInfo: {} },
      orgSortValue: DEFAULT_SORT_VALUE,
      bundledSortValue: DEFAULT_BUNDLED_SORT_VALUE,
      pushedFiltersKey: null,
      searchRevision: 0,
    };
  },
  apollo: {
    counts: {
      query: getCatalogSourceCounts,
      variables() {
        return {
          searchTerm: this.searchTerm,
          verificationLevel: verificationLevelToEnum(this.routeVerificationLevel),
          organizationVerificationLevel: verificationLevelToEnum(
            this.organizationVerificationLevel,
          ),
          topics: this.topics,
          groupIds: this.groupGraphQLIds,
        };
      },
      update({ organization, gitlabMaintained, namespaces, analytics }) {
        return {
          organization: organization.count,
          gitlabMaintained: gitlabMaintained.count,
          namespaces: namespaces.count,
          analytics: analytics.count,
        };
      },
      error(e) {
        this.counts = {
          organization: null,
          gitlabMaintained: null,
          namespaces: null,
          analytics: null,
        };
        createAlert({
          message:
            e.message ||
            s__('CiCatalog|There was an error fetching the CI/CD Catalog project count.'),
        });
      },
    },
    defaultTab: {
      query: getCatalogOrganizationTotal,
      skip() {
        return Boolean(this.routeTab);
      },
      update({ organizationTotal }) {
        return organizationTotal.count === 0 ? TAB_NAME.gitlabMaintained : TAB_NAME.organization;
      },
      error() {
        this.defaultTab = TAB_NAME.organization;
      },
    },
    orgResources: {
      query: getCatalogResources,
      skip() {
        return !this.activeTab || this.isGitlabMaintainedTab;
      },
      variables() {
        return {
          scope: this.isOrganizationTab ? SCOPE.all : SCOPE.namespaces,
          minAccessLevel: this.isAnalyticsTab ? MIN_ACCESS_LEVEL : null,
          searchTerm: this.searchTerm,
          sortValue: this.orgSortValue,
          verificationLevel: verificationLevelToEnum(this.verificationLevel),
          excludeVerificationLevel: this.isOrganizationTab
            ? VERIFICATION_LEVEL_GITLAB_MAINTAINED
            : null,
          topics: this.topics,
          groupIds: this.groupGraphQLIds,
          first: ciCatalogResourcesItemsCount,
        };
      },
      update({ ciCatalogResources }) {
        return { nodes: ciCatalogResources.nodes, pageInfo: ciCatalogResources.pageInfo };
      },
      error(e) {
        createAlert({ message: e.message || this.$options.i18n.fetchError });
      },
    },
    bundledResources: {
      query: getCiCatalogBundledResources,
      skip() {
        return this.activeTab !== TAB_NAME.gitlabMaintained;
      },
      variables() {
        return {
          searchTerm: this.searchTerm,
          sortValue: this.bundledSortValue,
          first: ciCatalogResourcesItemsCount,
        };
      },
      update({ ciCatalogBundledResources }) {
        return {
          nodes: ciCatalogBundledResources.nodes.map((node) => toListResource(node)),
          pageInfo: ciCatalogBundledResources.pageInfo,
        };
      },
      error(e) {
        createAlert({ message: e.message || this.$options.i18n.fetchError });
      },
    },
  },
  computed: {
    routeTab() {
      return tabFromQuery(this.$route.query);
    },
    searchTerm() {
      return stringFromQuery(this.$route.query.search);
    },
    routeVerificationLevel() {
      return verificationLevelFromText(stringFromQuery(this.$route.query.verification_level));
    },
    organizationVerificationLevel() {
      return orgVerificationLevel(this.routeVerificationLevel);
    },
    verificationLevel() {
      return this.isOrganizationTab
        ? this.organizationVerificationLevel
        : this.routeVerificationLevel;
    },
    excludedVerificationLevels() {
      return this.isOrganizationTab ? [VERIFICATION_LEVEL_GITLAB_MAINTAINED] : [];
    },
    topics() {
      return listFromQuery(this.$route.query.topics);
    },
    groups() {
      return listFromQuery(this.$route.query.groups);
    },
    filtersKey() {
      return filtersKeyFromQuery(this.$route.query);
    },
    activeTab() {
      return this.routeTab || this.defaultTab;
    },
    activeTabIndex() {
      return Math.max(TWO_SOURCE_TAB_NAMES.indexOf(this.activeTab), 0);
    },
    isGitlabMaintainedTab() {
      return this.activeTab === TAB_NAME.gitlabMaintained;
    },
    isOrganizationTab() {
      return this.activeTab === TAB_NAME.organization;
    },
    isAnalyticsTab() {
      return this.activeTab === TAB_NAME.analytics;
    },
    tabs() {
      return [
        {
          name: TAB_NAME.organization,
          text: s__('CiCatalog|Your organization'),
          count: this.counts?.organization ?? null,
          countSrText: this.countSrText(this.counts?.organization),
          testId: 'resources-organization-tab',
        },
        {
          name: TAB_NAME.gitlabMaintained,
          text: s__('CiCatalog|GitLab-maintained'),
          count: this.counts?.gitlabMaintained ?? null,
          countSrText: this.countSrText(this.counts?.gitlabMaintained),
          icon: VERIFICATION_LEVEL_GITLAB_MAINTAINED_ICON,
          testId: 'resources-gitlab-maintained-tab',
        },
        {
          name: TAB_NAME.namespaces,
          text: s__('CiCatalog|Your groups'),
          count: this.counts?.namespaces ?? null,
          countSrText: this.countSrText(this.counts?.namespaces),
          testId: 'resources-group-tab',
        },
        {
          name: TAB_NAME.analytics,
          text: s__('CiCatalog|Analytics'),
          count: this.counts?.analytics ?? null,
          countSrText: this.countSrText(this.counts?.analytics),
          testId: 'resources-analytics-tab',
        },
      ];
    },
    activeQuery() {
      return this.isGitlabMaintainedTab
        ? this.$apollo.queries.bundledResources
        : this.$apollo.queries.orgResources;
    },
    activeConnection() {
      return this.isGitlabMaintainedTab ? this.bundledResources : this.orgResources;
    },
    resources() {
      return this.activeConnection.nodes;
    },
    pageInfo() {
      return this.activeConnection.pageInfo;
    },
    hasResources() {
      return this.resources.length > 0;
    },
    isLoading() {
      return !this.activeTab || this.activeQuery.loading;
    },
    isLoadingCounts() {
      return this.$apollo.queries.counts.loading;
    },
    groupGraphQLIds() {
      return this.groups.map((id) => convertToGraphQLId(TYPENAME_GROUP, id));
    },
  },
  watch: {
    filtersKey(key) {
      if (key === this.pushedFiltersKey) {
        this.pushedFiltersKey = null;
        return;
      }

      this.searchRevision += 1;
    },
  },
  methods: {
    countSrText(count) {
      if (count == null) return null;

      return n__('CiCatalog|%d component', 'CiCatalog|%d components', count);
    },
    updateQuery(params) {
      const query = mergeQuery(this.$route.query, params);
      if (isEqual(query, this.$route.query)) return;

      const key = filtersKeyFromQuery(query);
      this.pushedFiltersKey = key === this.filtersKey ? null : key;
      this.$router.push({ query });
    },
    onTabInput(index) {
      if (index === this.activeTabIndex) return;

      const tab = TWO_SOURCE_TAB_NAMES[index];
      if (tab === TAB_NAME.analytics) this.trackEvent('click_analytics_tab_on_ci_catalog');

      this.updateQuery({ tab });
    },
    async fetchPage(variables) {
      try {
        await this.activeQuery.fetchMore({ variables });
      } catch (e) {
        this.activeQuery.stop();
        createAlert({ message: e?.message || this.$options.i18n.fetchError, variant: 'danger' });
      }
    },
    handlePrevPage() {
      return this.fetchPage({
        before: this.pageInfo.startCursor,
        last: ciCatalogResourcesItemsCount,
        first: null,
      });
    },
    handleNextPage() {
      return this.fetchPage({ after: this.pageInfo.endCursor });
    },
    onUpdateOrgFilters({ searchTerm = null, verificationLevel = null, topics = [], groups = [] }) {
      this.updateQuery({
        search: searchTerm,
        verification_level:
          verificationLevel || (this.verificationLevel ? null : this.routeVerificationLevel),
        topics: topics.length ? topics.join(',') : null,
        groups: groups.length ? groups.join(',') : null,
      });
    },
    onUpdateBundledFilters({ searchTerm = null }) {
      this.updateQuery({ search: searchTerm });
    },
    onUpdateOrgSorting(sortValue) {
      this.orgSortValue = sortValue;
    },
    onUpdateBundledSorting(sortValue) {
      this.bundledSortValue = sortValue;
    },
  },
  i18n: {
    fetchError: s__('CiCatalog|There was an error fetching CI/CD Catalog projects.'),
  },
  bundledTokens: [],
  bundledSortOptions: [
    { value: SORT_OPTION_RELEASED, text: __('Released date') },
    { value: SORT_OPTION_NAME, text: __('Name') },
  ],
};
</script>
<template>
  <div>
    <catalog-header />
    <catalog-list-skeleton-loader v-if="!activeTab" class="gl-mt-3 gl-w-full" />
    <gl-tabs v-else :value="activeTabIndex" content-class="gl-py-0" @input="onTabInput">
      <gl-tab v-for="tab in tabs" :key="tab.name" :data-testid="tab.testId" lazy>
        <template #title>
          <gl-icon v-if="tab.icon" :name="tab.icon" class="gl-mr-2" variant="info" />
          <span>{{ tab.text }}</span>
          <gl-loading-icon v-if="isLoadingCounts" class="gl-ml-3" />
          <template v-else-if="tab.count != null">
            <gl-badge class="gl-tab-counter-badge" variant="neutral" aria-hidden="true">
              {{ tab.count }}
            </gl-badge>
            <span class="gl-sr-only">{{ tab.countSrText }}</span>
          </template>
        </template>
        <template v-if="tab.name === activeTab">
          <template v-if="isGitlabMaintainedTab">
            <p class="gl-my-4 gl-text-subtle" data-testid="gitlab-maintained-callout">
              {{
                s__(
                  "CiCatalog|Components created and maintained by GitLab, available to everyone in your organization. These are your organization's trusted components.",
                )
              }}
            </p>
            <catalog-search
              :key="`gitlab-maintained-search-${searchRevision}`"
              :initial-search-term="searchTerm"
              :initial-sorting="bundledSortValue"
              :available-tokens="$options.bundledTokens"
              :sort-options="$options.bundledSortOptions"
              :placeholder="s__('CiCatalog|Search components')"
              @update-sorting="onUpdateBundledSorting"
              @update-filters="onUpdateBundledFilters"
            />
          </template>
          <catalog-search
            v-else
            :key="`organization-search-${searchRevision}`"
            :initial-search-term="searchTerm"
            :initial-verification-level="verificationLevel"
            :initial-topics="topics"
            :initial-groups="groups"
            :initial-sorting="orgSortValue"
            :excluded-verification-levels="excludedVerificationLevels"
            @update-sorting="onUpdateOrgSorting"
            @update-filters="onUpdateOrgFilters"
          />
          <catalog-list-skeleton-loader v-if="isLoading" class="gl-mt-3 gl-w-full" />
          <empty-state
            v-else-if="!hasResources"
            :search-term="searchTerm"
            :current-tab="activeTab"
          />
          <ci-resources-list
            v-else
            :page-info="pageInfo"
            :resources="resources"
            :current-tab="activeTab"
            @on-prev-page="handlePrevPage"
            @on-next-page="handleNextPage"
          />
        </template>
      </gl-tab>
    </gl-tabs>
  </div>
</template>
