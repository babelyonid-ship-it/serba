<script>
import { defineAsyncComponent } from 'vue';
import { GlButton, GlEmptyState, GlIcon, GlLoadingIcon, GlSprintf, GlToastMixin } from '@gitlab/ui';
import { s__ } from '~/locale';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { getParameterByName, removeParams, updateHistory } from '~/lib/utils/url_utility';
import IssuableBulkEditSidebar from '~/issuable/list/components/issuable_bulk_edit_sidebar.vue';
import { DETAIL_VIEW_QUERY_PARAM_NAME } from '~/work_items/constants';
import BoardColumnCount from '~/work_items/board/components/board_column_count.vue';
import { DEFAULT_GROUP_BY, groupingStrategyFor, getGroupId } from '~/work_items/board/grouping';
import {
  MAX_VISIBLE_GROUPS,
  SHOW_ALL_GROUPS,
  isGroupVisible,
} from '~/work_items/board/grouping/visibility';
import { applyGroupSort } from '~/work_items/board/grouping/ordering';
import { findDetailPanelWorkItem } from '../utils';
import WorkItemListGroup from './components/work_item_list_group.vue';

export default {
  name: 'GroupedListView',
  components: {
    BoardColumnCount,
    GlButton,
    GlEmptyState,
    GlIcon,
    GlLoadingIcon,
    GlSprintf,
    IssuableBulkEditSidebar,
    WorkItemBulkEditSidebar: defineAsyncComponent(
      () => import('~/work_items/list/components/work_item_bulk_edit_sidebar.vue'),
    ),
    WorkItemListGroup,
  },
  mixins: [GlToastMixin],
  inject: ['isGroup'],
  props: {
    rootPageFullPath: {
      type: String,
      required: true,
    },
    queryVariables: {
      type: Object,
      required: true,
    },
    groupBy: {
      type: Object,
      required: false,
      default: () => DEFAULT_GROUP_BY,
    },
    groupOrder: {
      type: Array,
      required: false,
      default: () => [],
    },
    groupSort: {
      type: String,
      required: false,
      default: undefined,
    },
    visibleGroups: {
      type: Array,
      required: false,
      default: SHOW_ALL_GROUPS,
    },
    visibleGroupsLoaded: {
      type: Boolean,
      required: false,
      default: false,
    },
    showEmptyGroups: {
      type: Boolean,
      required: false,
      default: true,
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
    hasWorkItems: {
      type: Boolean,
      required: false,
      default: true,
    },
    hasWorkItemsLoading: {
      type: Boolean,
      required: false,
      default: false,
    },
    showBulkEditSidebar: {
      type: Boolean,
      required: false,
      default: false,
    },
    checkedIssuableIds: {
      type: Array,
      required: false,
      default: () => [],
    },
    updatedWorkItem: {
      type: Object,
      required: false,
      default: null,
    },
    realtimeUpdatedWorkItems: {
      type: Array,
      required: false,
      default: null,
    },
  },
  emits: [
    'set-error',
    'set-active-item',
    'open-display-settings',
    'toggle-bulk-edit-sidebar',
    'set-checked-issuable-ids',
    'refetch-data',
    'work-items-changed',
  ],
  data() {
    return {
      groupByValues: [],
      groupCounts: {},
      groupWorkItems: {},
      bulkEditInProgress: false,
    };
  },
  computed: {
    strategy() {
      return groupingStrategyFor(this.groupBy.property);
    },
    isLoading() {
      return this.$apollo.queries.groupByValues.loading;
    },
    noGroupsSelected() {
      return Array.isArray(this.visibleGroups) && this.visibleGroups.length === 0;
    },
    orderedGroupValues() {
      const values = this.groupByValues.filter((value) =>
        isGroupVisible(this.visibleGroups, this.groupBy, value),
      );
      return applyGroupSort({
        groupSort: this.groupSort,
        groupOrder: this.groupOrder,
        groupBy: this.groupBy,
        values,
      }).slice(0, MAX_VISIBLE_GROUPS);
    },
    countsPending() {
      if (this.showEmptyGroups || this.noGroupsSelected) {
        return false;
      }
      return this.orderedGroupValues.some((value) => !(value.id in this.groupCounts));
    },
    displayedGroupValues() {
      if (this.showEmptyGroups) {
        return this.orderedGroupValues;
      }
      return this.orderedGroupValues.filter((value) => this.groupCounts[value.id] !== 0);
    },
    hasNoResults() {
      return (
        !this.showEmptyGroups &&
        this.orderedGroupValues.length > 0 &&
        this.orderedGroupValues.every((value) => this.groupCounts[value.id] === 0)
      );
    },
    loadedWorkItems() {
      return this.displayedGroupValues.flatMap((value) => this.groupWorkItems[value.id] ?? []);
    },
    checkedIssuables() {
      return this.loadedWorkItems.filter((workItem) =>
        this.checkedIssuableIds.includes(workItem.id),
      );
    },
    allGroupsHidden() {
      return (
        this.noGroupsSelected ||
        (this.groupByValues.length > 0 && this.orderedGroupValues.length === 0)
      );
    },
  },
  watch: {
    updatedWorkItem(workItem) {
      this.reloadIfMovedGroup([workItem]);
    },
    realtimeUpdatedWorkItems(workItems) {
      this.reloadIfMovedGroup(workItems ?? []);
    },
    loadedWorkItems: {
      immediate: true,
      handler(workItems) {
        this.$emit('work-items-changed', {
          count: workItems.length,
          ids: workItems.map(({ id }) => id),
        });
      },
    },
  },
  apollo: {
    groupByValues() {
      return {
        query: this.strategy?.valuesQuery,
        skip() {
          return !this.strategy || !this.visibleGroupsLoaded;
        },
        variables() {
          return { fullPath: this.rootPageFullPath };
        },
        update: (data) => this.strategy?.extractValues(data) ?? [],
        error: (error) => {
          this.$emit(
            'set-error',
            s__('WorkItem|Something went wrong when fetching work items. Please try again.'),
          );
          Sentry.captureException(error);
        },
      };
    },
  },
  methods: {
    groupId(value) {
      return getGroupId({ groupBy: this.groupBy, value });
    },
    onGroupCount({ valueId, count }) {
      this.groupCounts = { ...this.groupCounts, [valueId]: count };
    },
    onItemsLoaded(value, workItems) {
      this.groupWorkItems = { ...this.groupWorkItems, [value.id]: workItems };
      this.checkDetailPanelParams(workItems);
    },
    movedGroup(workItem) {
      if (!workItem?.id || !this.strategy?.itemValueId) {
        return false;
      }
      const shownIn = this.displayedGroupValues.find((value) =>
        (this.groupWorkItems[value.id] ?? []).some(({ id }) => id === workItem.id),
      );
      return Boolean(shownIn) && shownIn.id !== this.strategy.itemValueId(workItem);
    },
    reloadIfMovedGroup(workItems) {
      if (workItems.some((workItem) => this.movedGroup(workItem))) {
        this.$emit('refetch-data', 'all');
      }
    },
    onCheckedInput({ workItem, checked }) {
      const ids = this.checkedIssuableIds.filter((id) => id !== workItem.id);
      this.$emit('set-checked-issuable-ids', checked ? [...ids, workItem.id] : ids);
    },
    onBulkEditSuccess(event) {
      this.$emit('toggle-bulk-edit-sidebar', false);
      this.$emit('refetch-data', 'all');
      if (event?.toastMessage) {
        this.$toast.show(event.toastMessage);
      }
    },
    checkDetailPanelParams(workItems) {
      const queryParam = getParameterByName(DETAIL_VIEW_QUERY_PARAM_NAME);
      if (!queryParam) {
        return;
      }

      const { item } = findDetailPanelWorkItem(queryParam, workItems, this.activeItem);
      if (item) {
        this.$emit('set-active-item', item);
      }
    },
    handleSelectItem(item) {
      this.$emit('set-active-item', item);
      if (!item) {
        updateHistory({ url: removeParams([DETAIL_VIEW_QUERY_PARAM_NAME]) });
      }
    },
  },
};
</script>

<template>
  <div>
    <issuable-bulk-edit-sidebar :expanded="showBulkEditSidebar">
      <template #bulk-edit-actions>
        <gl-button
          :disabled="!checkedIssuables.length || bulkEditInProgress"
          form="work-item-list-bulk-edit"
          :loading="bulkEditInProgress"
          type="submit"
          variant="confirm"
        >
          {{ __('Update selected') }}
        </gl-button>
        <gl-button class="gl-float-right" @click="$emit('toggle-bulk-edit-sidebar', false)">
          {{ __('Cancel') }}
        </gl-button>
      </template>
      <template #sidebar-items>
        <div class="work-item-bulk-edit-sidebar-wrapper gl-overflow-y-auto">
          <work-item-bulk-edit-sidebar
            v-if="showBulkEditSidebar"
            :checked-items="checkedIssuables"
            :full-path="rootPageFullPath"
            :is-group="isGroup"
            @finish="bulkEditInProgress = false"
            @start="bulkEditInProgress = true"
            @success="onBulkEditSuccess"
          />
        </div>
      </template>
    </issuable-bulk-edit-sidebar>
    <template v-if="!noGroupsSelected">
      <board-column-count
        v-for="value in orderedGroupValues"
        :key="`count-${value.id}`"
        :value="value"
        :strategy="strategy"
        :root-page-full-path="rootPageFullPath"
        :base-query-variables="queryVariables"
        @change="onGroupCount"
      />
    </template>
    <gl-loading-icon
      v-if="
        !visibleGroupsLoaded ||
        (isLoading && groupByValues.length === 0) ||
        (hasWorkItemsLoading && !hasWorkItems) ||
        (hasWorkItems && countsPending)
      "
      size="lg"
      class="gl-mt-5"
    />
    <slot v-else-if="!hasWorkItems || hasNoResults" name="empty-state" />
    <gl-empty-state v-else-if="allGroupsHidden" data-testid="all-groups-hidden-prompt">
      <template #title>
        <div
          class="board-empty-state-icon gl-mx-auto gl-mb-5 gl-flex gl-h-11 gl-w-11 gl-items-center gl-justify-center gl-rounded-full"
        >
          <gl-icon name="eye-slash" :size="24" />
        </div>
        <h2 class="h4 gl-my-0 gl-text-size-h-display gl-leading-36">
          {{ s__('WorkItemBoard|All groups are hidden') }}
        </h2>
      </template>
      <template #description>
        <gl-sprintf
          :message="
            s__('WorkItemBoard|Show groups using the %{boldStart}Display%{boldEnd} options.')
          "
        >
          <template #bold="{ content }">
            <strong>{{ content }}</strong>
          </template>
        </gl-sprintf>
      </template>
      <template #actions>
        <gl-button icon="preferences" @click="$emit('open-display-settings')">
          {{ __('Display') }}
        </gl-button>
      </template>
    </gl-empty-state>
    <template v-else>
      <work-item-list-group
        v-for="value in displayedGroupValues"
        :key="groupId(value)"
        :value="value"
        :strategy="strategy"
        :root-page-full-path="rootPageFullPath"
        :base-query-variables="queryVariables"
        :count="groupCounts[value.id]"
        :hidden-metadata-keys="hiddenMetadataKeys"
        :active-item="activeItem"
        :detail-panel-enabled="detailPanelEnabled"
        :show-checkbox="showBulkEditSidebar"
        :checked-issuable-ids="checkedIssuableIds"
        @select-item="handleSelectItem"
        @items-loaded="onItemsLoaded(value, $event)"
        @checked-input="onCheckedInput"
      />
    </template>
  </div>
</template>
