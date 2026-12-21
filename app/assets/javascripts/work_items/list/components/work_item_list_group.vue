<script>
import { GlButton, GlIcon } from '@gitlab/ui';
import IssueCardStatistics from 'ee_else_ce/work_items/list/components/issue_card_statistics.vue';
import IssueCardTimeInfo from 'ee_else_ce/work_items/list/components/issue_card_time_info.vue';
import getWorkItemsRestQuery from 'ee_else_ce/work_items/list/graphql/get_work_items_rest.query.graphql';
import { __, s__, sprintf, formatNumber } from '~/locale';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import ResourceListsLoadingStateList from '~/vue_shared/components/resource_lists/loading_state_list.vue';
import IssuableItem from '~/issuable/list/components/issuable_item.vue';
import { hasDecorationIcon, decorationIconStyle } from '~/work_items/board/grouping';
import { boardColumnQueryVariables } from '~/work_items/board/utils';
import {
  BOARD_COLUMN_COUNT_LIMIT,
  DEFAULT_PAGE_SIZE_BOARD_COLUMN_SUBSEQUENT,
  METADATA_KEYS,
  STATE_CLOSED,
} from '~/work_items/constants';
import HealthStatus from './health_status.vue';

export default {
  name: 'WorkItemListGroup',
  components: {
    GlButton,
    GlIcon,
    HealthStatus,
    IssuableItem,
    IssueCardStatistics,
    IssueCardTimeInfo,
    ResourceListsLoadingStateList,
  },
  props: {
    value: {
      type: Object,
      required: true,
    },
    strategy: {
      type: Object,
      required: true,
    },
    rootPageFullPath: {
      type: String,
      required: true,
    },
    baseQueryVariables: {
      type: Object,
      required: true,
    },
    count: {
      type: Number,
      required: false,
      default: null,
    },
    hiddenMetadataKeys: {
      type: Array,
      required: false,
      default: () => [],
    },
    activeItem: {
      type: Object,
      required: false,
      default: null,
    },
    detailPanelEnabled: {
      type: Boolean,
      required: false,
      default: true,
    },
    showCheckbox: {
      type: Boolean,
      required: false,
      default: false,
    },
    checkedIssuableIds: {
      type: Array,
      required: false,
      default: () => [],
    },
  },
  emits: ['select-item', 'items-loaded', 'checked-input'],
  data() {
    return {
      workItemsConnection: { nodes: [], pageInfo: {} },
      error: false,
      loadMoreError: false,
      fetchNextPageInProgress: false,
    };
  },
  computed: {
    queryVariables() {
      return boardColumnQueryVariables({
        rootPageFullPath: this.rootPageFullPath,
        baseQueryVariables: this.baseQueryVariables,
        groupFilter: this.strategy.groupFilter(this.value),
      });
    },
    workItems() {
      return this.workItemsConnection?.nodes ?? [];
    },
    isLoading() {
      return this.$apollo.queries.workItemsConnection.loading && this.workItems.length === 0;
    },
    hasNextPage() {
      return Boolean(this.workItemsConnection?.pageInfo?.hasNextPage);
    },
    showEmptyState() {
      return !this.isLoading && !this.error && this.workItems.length === 0;
    },
    decoration() {
      return this.strategy.headerDecoration(this.value);
    },
    showDecorationIcon() {
      return hasDecorationIcon(this.decoration);
    },
    decorationIconStyle() {
      return decorationIconStyle(this.decoration);
    },
    countLabel() {
      if (this.count === null) {
        return null;
      }
      if (this.count <= BOARD_COLUMN_COUNT_LIMIT) {
        return formatNumber(this.count);
      }
      return sprintf(s__('WorkItemBoard|%{limit}+'), {
        limit: formatNumber(BOARD_COLUMN_COUNT_LIMIT),
      });
    },
    loadMoreLabel() {
      return sprintf(
        s__('WorkItemBoard|Load more %{listName} list items'),
        { listName: this.value.name },
        false,
      );
    },
  },
  apollo: {
    workItemsConnection() {
      return {
        query: getWorkItemsRestQuery,
        variables() {
          return this.queryVariables;
        },
        update(data) {
          return data?.restWorkItems ?? { nodes: [], pageInfo: {} };
        },
        result({ data, error }) {
          if (error) {
            return;
          }
          this.error = false;
          this.$emit('items-loaded', data?.restWorkItems?.nodes ?? []);
        },
        error(error) {
          if (this.fetchNextPageInProgress) {
            return;
          }
          this.error = true;
          Sentry.captureException(error);
        },
      };
    },
  },
  methods: {
    fetchNextPage() {
      if (!this.hasNextPage || this.fetchNextPageInProgress) {
        return;
      }

      this.fetchNextPageInProgress = true;
      this.loadMoreError = false;

      this.$apollo.queries.workItemsConnection
        .fetchMore({
          variables: {
            ...this.queryVariables,
            firstPageSize: DEFAULT_PAGE_SIZE_BOARD_COLUMN_SUBSEQUENT,
            afterCursor: this.workItemsConnection.pageInfo.endCursor,
          },
          updateQuery: (previousResult, { fetchMoreResult }) => {
            const newConnection = fetchMoreResult?.restWorkItems;
            if (!newConnection) {
              return previousResult;
            }
            return {
              ...fetchMoreResult,
              restWorkItems: {
                ...newConnection,
                nodes: [...(previousResult?.restWorkItems?.nodes ?? []), ...newConnection.nodes],
              },
            };
          },
        })
        .catch((error) => {
          this.loadMoreError = true;
          Sentry.captureException(error);
        })
        .finally(() => {
          this.fetchNextPageInProgress = false;
        });
    },
    isActive(workItem) {
      return getIdFromGraphQLId(workItem.id) === getIdFromGraphQLId(this.activeItem?.id);
    },
    getState(workItem) {
      return workItem.state === STATE_CLOSED ? __('Closed') : undefined;
    },
  },
  METADATA_KEYS,
};
</script>

<template>
  <section class="gl-mb-5" data-testid="work-item-list-group">
    <div
      class="work-item-list-group-header gl-mb-2 gl-flex gl-items-center gl-gap-3 gl-rounded-lg gl-bg-strong gl-px-3 gl-py-3"
      data-testid="work-item-list-group-header"
    >
      <gl-icon
        v-if="showDecorationIcon"
        :name="decoration.name"
        :size="12"
        :style="decorationIconStyle"
        class="gl-shrink-0"
      />
      <div class="gl-flex gl-min-w-0 gl-items-baseline gl-gap-3">
        <h3 class="gl-m-0 gl-min-w-0 gl-truncate gl-text-base gl-font-bold">{{ value.name }}</h3>
        <span
          v-if="countLabel !== null"
          class="gl-shrink-0 gl-text-sm gl-font-bold gl-leading-1 gl-text-subtle"
          data-testid="work-item-list-group-count"
        >
          {{ countLabel }}
        </span>
      </div>
    </div>
    <ul class="content-list issuable-list issues-list" data-testid="work-item-list-group-items">
      <issuable-item
        v-for="workItem in workItems"
        :key="workItem.id"
        :data-qa-issuable-title="workItem.title"
        :issuable="workItem"
        label-filter-param="label_name"
        issuable-symbol="#"
        :full-path="rootPageFullPath"
        :show-checkbox="showCheckbox"
        :checked="checkedIssuableIds.includes(workItem.id)"
        show-work-item-type-icon
        :prevent-redirect="detailPanelEnabled"
        :is-active="isActive(workItem)"
        :hidden-metadata-keys="hiddenMetadataKeys"
        data-testid="issuable-container"
        @select-issuable="$emit('select-item', $event)"
        @checked-input="$emit('checked-input', { workItem, checked: $event })"
      >
        <template #timeframe>
          <issue-card-time-info
            :issue="workItem"
            :is-work-item-list="true"
            :hidden-metadata-keys="hiddenMetadataKeys"
          />
        </template>
        <template #status>
          {{ getState(workItem) }}
        </template>
        <template #statistics>
          <issue-card-statistics :issue="workItem" />
        </template>
        <template #health-status>
          <health-status
            v-if="!hiddenMetadataKeys.includes($options.METADATA_KEYS.HEALTH)"
            :issue="workItem"
          />
        </template>
      </issuable-item>
    </ul>
    <resource-lists-loading-state-list
      v-if="isLoading || fetchNextPageInProgress"
      :left-lines-count="3"
      :list-length="3"
    />
    <p
      v-if="error"
      class="gl-mb-0 gl-py-3 gl-text-center gl-text-sm gl-text-subtle"
      data-testid="group-error"
    >
      {{ s__('WorkItem|Something went wrong when fetching work items. Please try again.') }}
    </p>
    <p
      v-else-if="showEmptyState"
      class="gl-mb-0 gl-py-3 gl-text-center gl-text-sm gl-text-subtle"
      data-testid="group-empty-state"
    >
      {{ s__('WorkItemBoard|No items') }}
    </p>
    <div v-if="hasNextPage && !fetchNextPageInProgress" class="gl-flex gl-justify-center gl-py-2">
      <gl-button :aria-label="loadMoreLabel" data-testid="load-more-button" @click="fetchNextPage">
        {{ s__('WorkItem|Load more') }}
      </gl-button>
    </div>
    <p
      v-if="loadMoreError"
      role="alert"
      class="gl-mb-0 gl-py-2 gl-text-center gl-text-sm gl-text-subtle"
      data-testid="load-more-error"
    >
      {{ s__('WorkItemBoard|An error occurred while fetching more work items.') }}
    </p>
  </section>
</template>
