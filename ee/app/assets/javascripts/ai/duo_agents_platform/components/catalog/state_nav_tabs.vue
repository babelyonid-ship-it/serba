<script>
import { GlTabs, GlTab, GlToastMixin } from '@gitlab/ui';
import { fetchPolicies } from '~/lib/graphql';
import { InternalEvents } from '~/tracking';
import { convertToGraphQLId } from '~/graphql_shared/utils';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import { TOKEN_TYPE_ENABLEMENT } from '~/vue_shared/components/filtered_search_bar/constants';
import { TYPENAME_PROJECT, TYPENAME_GROUP } from '~/graphql_shared/constants';
import AiCatalogListWrapper from 'ee/ai/catalog/components/ai_catalog_list_wrapper.vue';
import {
  TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_MANAGED,
  TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_CATALOG,
  AI_CATALOG_APOLLO_PROJECT_LIST_QUERY,
  AI_CATALOG_APOLLO_PROJECT_TAB_LIST_QUERY,
  AI_CATALOG_APOLLO_GROUP_LIST_QUERY,
  DEFAULT_SORT,
} from 'ee/ai/catalog/constants';
import { initialPaginationParams, reactivePaginationMethods } from 'ee/ai/catalog/pagination_utils';
import { isSortDirectionless, sortingComputeds } from 'ee/ai/catalog/sorting_utils';
import { disableItemConsumer } from 'ee/ai/catalog/disable_item_utils';
import AiCatalogConfiguredItemsWrapper from './ai_catalog_configured_items_wrapper.vue';
import catalogItemConfigMixin from './catalog_item_config_mixin';

const TAB_QUERY_VALUES = ['enabled', 'managed', 'catalog'];

const tabIndexFromQuery = (tab) => {
  const index = TAB_QUERY_VALUES.indexOf(tab);
  return index === -1 ? 0 : index;
};

const tabQueryFromIndex = (index) => TAB_QUERY_VALUES[index];

export default {
  name: 'StateNavTabs',
  components: {
    GlTabs,
    GlTab,
    AiCatalogListWrapper,
    AiCatalogConfiguredItemsWrapper,
  },
  mixins: [catalogItemConfigMixin, glFeatureFlagsMixin(), InternalEvents.mixin(), GlToastMixin],
  inject: {
    groupPath: {
      default: null,
    },
    projectPath: {
      default: null,
    },
  },
  emits: ['error'],
  apollo: {
    managedItems: {
      query: AI_CATALOG_APOLLO_PROJECT_LIST_QUERY,
      skip() {
        return (
          !this.projectPath ||
          !this.effectiveGroupId ||
          this.selectedTabIndex !== this.$options.PROJECT_TAB_INDICES.MANAGED
        );
      },
      variables() {
        return {
          projectPath: this.projectPath,
          itemTypes: this.resolvedItemTypes,
          projectId: convertToGraphQLId(TYPENAME_PROJECT, this.projectId),
          groupId: convertToGraphQLId(TYPENAME_GROUP, this.effectiveGroupId),
          search: this.searchTerm,
          sort: this.sortGraphQLValue,
          ...this.paginationVariables,
        };
      },
      // fetchPolicy needed to refresh items after creating an item
      fetchPolicy: fetchPolicies.CACHE_AND_NETWORK,
      update(data) {
        return this.indexConfig.managedItemsUpdate(data);
      },
      result({ data }) {
        this.pageInfo = data?.project?.aiCatalogItems?.pageInfo || {};
      },
      error() {
        this.$emit('error', { errors: [this.indexConfig.errorMessage] });
      },
    },
    catalogItems: {
      query: AI_CATALOG_APOLLO_PROJECT_TAB_LIST_QUERY,
      skip() {
        return (
          !this.projectPath || this.selectedTabIndex !== this.$options.PROJECT_TAB_INDICES.CATALOG
        );
      },
      variables() {
        return {
          projectPath: this.projectPath,
          search: this.searchTerm,
          sort: this.sortGraphQLValue,
          ...this.paginationVariables,
          itemTypes: this.resolvedItemTypes,
        };
      },
      fetchPolicy: fetchPolicies.CACHE_AND_NETWORK,
      update: (data) => data?.project?.aiCatalogItems?.nodes || [],
      result({ data }) {
        this.pageInfo = data?.project?.aiCatalogItems?.pageInfo || {};
      },
      error() {
        this.$emit('error', { errors: [this.indexConfig.errorMessage] });
      },
    },
    groupItems: {
      query: AI_CATALOG_APOLLO_GROUP_LIST_QUERY,
      skip() {
        return !this.isGroupNamespace || !this.showGroupCatalogList;
      },
      variables() {
        return {
          groupPath: this.groupPath,
          groupId: convertToGraphQLId(TYPENAME_GROUP, this.effectiveGroupId),
          search: this.searchTerm,
          enabledBy: this.enabledBy.length ? this.enabledBy : null,
          sort: this.sortGraphQLValue,
          ...this.paginationVariables,
          itemTypes: this.resolvedItemTypes,
        };
      },
      fetchPolicy: fetchPolicies.CACHE_AND_NETWORK,
      update: (data) =>
        data?.group?.aiCatalogItems?.nodes.map((catalogItem) => {
          const { configurationForGroup, ...item } = catalogItem;
          return {
            ...item,
            itemConsumer: configurationForGroup,
          };
        }) || [],
      result({ data }) {
        this.pageInfo = data?.group?.aiCatalogItems?.pageInfo || {};
      },
      error() {
        this.$emit('error', { errors: [this.indexConfig.errorMessage] });
      },
    },
  },
  data() {
    return {
      managedItems: [],
      catalogItems: [],
      groupItems: [],
      pageInfo: {},
      paginationVariables: initialPaginationParams(),
      searchTerm: '',
      enabledBy: [],
      sort: DEFAULT_SORT,
    };
  },
  computed: {
    isLoading() {
      return this.$apollo.queries.managedItems.loading;
    },
    isCatalogLoading() {
      return this.$apollo.queries.catalogItems.loading;
    },
    isGroupItemsLoading() {
      return this.$apollo.queries.groupItems.loading;
    },
    selectedTabIndex() {
      return tabIndexFromQuery(this.$route.query.tab);
    },
    showGroupCatalogList() {
      return Boolean(this.glFeatures.aiCatalogGroupInheritedConsumers);
    },
    ...sortingComputeds,
  },
  watch: {
    selectedTabIndex() {
      this.resetPagination();
    },
  },
  methods: {
    ...reactivePaginationMethods,
    handleFilter({ search, [TOKEN_TYPE_ENABLEMENT]: enabledBy } = {}) {
      this.resetPagination();
      this.searchTerm = search || '';
      this.enabledBy = enabledBy || [];
    },
    handleSort(sortValue) {
      // FilteredSearchBar emits the fully-resolved sort string, or the bare
      // 'CATALOG_PRIORITY' for the directionless default.
      this.sort = isSortDirectionless(sortValue) ? DEFAULT_SORT : sortValue;
      this.resetPagination();
    },
    async disableItem(item) {
      const { error, successMessage } = await disableItemConsumer({
        apollo: this.$apollo,
        item,
        refetchQuery: AI_CATALOG_APOLLO_GROUP_LIST_QUERY,
        namespaceType: this.namespaceTypeLabel,
      });

      if (error) {
        this.$emit('error', error);
        return;
      }

      this.$toast.show(successMessage);
    },
    onTabInput(nextIndex) {
      if (nextIndex === this.selectedTabIndex) return;
      const nextQuery = { ...this.$route.query };
      if (nextIndex === this.$options.PROJECT_TAB_INDICES.ENABLED) {
        delete nextQuery.tab;
      } else {
        nextQuery.tab = tabQueryFromIndex(nextIndex);
      }
      this.$router.push({ query: nextQuery });
    },
    onClickManagedTab() {
      this.resetPagination();
      if (this.selectedTabIndex !== this.$options.PROJECT_TAB_INDICES.MANAGED) {
        this.trackEvent(TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_MANAGED, {
          label: this.itemRegistry.trackLabel,
        });
      }
    },
    onClickCatalogTab() {
      this.resetPagination();
      if (this.selectedTabIndex !== this.$options.PROJECT_TAB_INDICES.CATALOG) {
        this.trackEvent(TRACK_EVENT_VIEW_AI_CATALOG_PROJECT_CATALOG, {
          label: this.itemRegistry.trackLabel,
        });
      }
    },
  },
  PROJECT_TAB_INDICES: {
    ENABLED: 0,
    MANAGED: 1,
    CATALOG: 2,
  },
};
</script>

<template>
  <gl-tabs
    v-if="isProjectNamespace"
    :value="selectedTabIndex"
    content-class="gl-py-0"
    @input="onTabInput"
  >
    <gl-tab :title="__('Enabled')">
      <ai-catalog-configured-items-wrapper
        :item-types="resolvedItemTypes"
        :empty-state="emptyState"
        :item-type-config="itemTypeConfigEnabled"
        :disabled-item-type-messages="disabledItemTypeMessages"
        @empty-state-click="onTabInput($options.PROJECT_TAB_INDICES.CATALOG)"
        @error="$emit('error', $event)"
      />
    </gl-tab>
    <gl-tab :title="s__('AICatalog|Managed')" lazy @click="onClickManagedTab">
      <ai-catalog-list-wrapper
        :is-loading="isLoading"
        :items="managedItems"
        :page-info="pageInfo"
        :empty-state="emptyState"
        :disabled-item-type-messages="disabledItemTypeMessages"
        :search-term="searchTerm"
        :initial-sort-by="initialSortBy"
        :data-testid="`managed-${testIdSlug}-list`"
        @empty-state-click="onTabInput($options.PROJECT_TAB_INDICES.CATALOG)"
        @next-page="handleNextPage"
        @prev-page="handlePrevPage"
        @filter="handleFilter"
        @sort="handleSort"
      />
    </gl-tab>
    <gl-tab :title="s__('AICatalog|AI Catalog')" lazy @click="onClickCatalogTab">
      <ai-catalog-list-wrapper
        :is-loading="isCatalogLoading"
        :items="catalogItems"
        :page-info="pageInfo"
        :search-term="searchTerm"
        :initial-sort-by="initialSortBy"
        :data-testid="`catalog-${testIdSlug}-list`"
        @next-page="handleNextPage"
        @prev-page="handlePrevPage"
        @filter="handleFilter"
        @sort="handleSort"
      />
    </gl-tab>
  </gl-tabs>
  <ai-catalog-list-wrapper
    v-else-if="showGroupCatalogList"
    :is-loading="isGroupItemsLoading"
    :items="groupItems"
    :page-info="pageInfo"
    :search-term="searchTerm"
    :enabled-by="enabledBy"
    :initial-sort-by="initialSortBy"
    :item-type-config="itemTypeConfigEnabled"
    :disabled-item-type-messages="disabledItemTypeMessages"
    :disable-fn="disableItem"
    :data-testid="`catalog-group-${testIdSlug}-list`"
    @next-page="handleNextPage"
    @prev-page="handlePrevPage"
    @filter="handleFilter"
    @sort="handleSort"
  />
  <ai-catalog-configured-items-wrapper
    v-else
    :empty-state="emptyState"
    :item-types="resolvedItemTypes"
    :item-type-config="itemTypeConfigEnabled"
    @error="$emit('error', $event)"
  />
</template>
