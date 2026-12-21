<script>
import { GlButton, GlDrawer, GlIcon } from '@gitlab/ui';
import { __, s__ } from '~/locale';
import { DRAWER_Z_INDEX } from '~/lib/utils/constants';
import { DEFAULT_GROUP_BY, groupingStrategyFor } from '~/work_items/board/grouping';
import {
  DISPLAY_SETTINGS_PAGE_GROUP_BY,
  DISPLAY_SETTINGS_PAGE_ROOT,
  GROUP_BY_NONE,
  VIEW_MODE_LIST,
  VIEW_MODE_BOARD,
} from '../../constants';
import WorkItemDisplaySettingsSort from './work_item_display_settings_sort.vue';
import WorkItemDisplaySettingsMetadata from './work_item_display_settings_metadata.vue';
import WorkItemDisplaySettingsUserPreferences from './work_item_display_settings_user_preferences.vue';
import WorkItemDisplaySettingsGroupBy from './work_item_display_settings_group_by.vue';
import WorkItemDisplaySettingsEmptyGroups from './work_item_display_settings_empty_groups.vue';

export default {
  name: 'WorkItemDisplaySettingsDrawer',
  components: {
    GlButton,
    GlDrawer,
    GlIcon,
    WorkItemDisplaySettingsSort,
    WorkItemDisplaySettingsMetadata,
    WorkItemDisplaySettingsUserPreferences,
    WorkItemDisplaySettingsGroupBy,
    WorkItemDisplaySettingsEmptyGroups,
  },
  i18n: {
    groupBy: s__('WorkItems|Group by'),
  },
  props: {
    open: {
      type: Boolean,
      required: true,
    },
    fullPath: {
      type: String,
      required: true,
    },
    workItemTypeId: {
      type: String,
      required: true,
    },
    viewMode: {
      type: String,
      required: false,
      default: VIEW_MODE_LIST,
    },
    sortOptions: {
      type: Array,
      required: false,
      default: () => [],
    },
    sortKey: {
      type: String,
      required: false,
      default: '',
    },
    namespacePreferences: {
      type: Object,
      required: false,
      default: () => ({}),
    },
    commonPreferences: {
      type: Object,
      required: false,
      default: () => ({}),
    },
    isBoardEnabled: {
      type: Boolean,
      required: false,
      default: false,
    },
    isServiceDeskList: {
      type: Boolean,
      required: false,
      default: false,
    },
    isSavedView: {
      type: Boolean,
      required: false,
      default: false,
    },
    isSignedIn: {
      type: Boolean,
      required: true,
    },
    page: {
      type: String,
      required: false,
      default: DISPLAY_SETTINGS_PAGE_ROOT,
    },
    canGroupList: {
      type: Boolean,
      required: false,
      default: false,
    },
    listGroupBy: {
      type: String,
      required: false,
      default: GROUP_BY_NONE,
    },
  },
  emits: [
    'close',
    'sort',
    'update-settings',
    'update-common-settings',
    'page-change',
    'group-by-change',
  ],
  computed: {
    hasSortOptions() {
      return this.viewMode !== VIEW_MODE_BOARD && this.sortOptions.length > 0;
    },
    isGroupByPage() {
      return this.page === DISPLAY_SETTINGS_PAGE_GROUP_BY;
    },
    isBoardMode() {
      return this.isBoardEnabled && this.viewMode === VIEW_MODE_BOARD;
    },
    isListGrouped() {
      return this.canGroupList && this.listGroupBy !== GROUP_BY_NONE;
    },
    showGroupBy() {
      return this.isBoardMode || this.canGroupList;
    },
    showEmptyGroupsSetting() {
      return this.isBoardMode || this.isListGrouped;
    },
    groupByLabel() {
      if (this.canGroupList) {
        return this.isListGrouped
          ? (groupingStrategyFor(this.listGroupBy)?.label ?? '')
          : __('None');
      }
      return groupingStrategyFor(DEFAULT_GROUP_BY.property)?.label ?? '';
    },
  },
  methods: {
    onClose() {
      this.$emit('close');
    },
    onSort(newSortKey) {
      this.$emit('sort', newSortKey);
    },
    onSettingsUpdate(input) {
      this.$emit('update-settings', input);
    },
    openGroupByPage() {
      this.$emit('page-change', DISPLAY_SETTINGS_PAGE_GROUP_BY);
    },
    backToRoot() {
      this.$emit('page-change', DISPLAY_SETTINGS_PAGE_ROOT);
    },
  },
  DRAWER_Z_INDEX,
};
</script>

<template>
  <gl-drawer
    :open="open"
    header-sticky
    :z-index="$options.DRAWER_Z_INDEX"
    class="work-item-display-settings-drawer gl-duration-fast"
    data-testid="display-settings-drawer"
    @close="onClose"
  >
    <template #title>
      <div v-if="isGroupByPage" class="gl-flex gl-items-center gl-gap-3">
        <gl-button
          category="tertiary"
          icon="chevron-lg-left"
          size="small"
          :aria-label="__('Go back')"
          data-testid="group-by-back-button"
          @click="backToRoot"
        />
        <h2 class="gl-heading-scale-500 gl-my-0">{{ $options.i18n.groupBy }}</h2>
      </div>
      <h2 v-else class="gl-heading-scale-500 gl-my-0">
        {{ s__('WorkItems|Display options') }}
      </h2>
    </template>
    <template #default>
      <work-item-display-settings-group-by
        v-if="isGroupByPage"
        :full-path="fullPath"
        :namespace-preferences="namespacePreferences"
        :can-select-none="canGroupList"
        :selected-group-by="canGroupList ? listGroupBy : undefined"
        @update-settings="onSettingsUpdate"
        @group-by-change="$emit('group-by-change', $event)"
      />
      <div v-else class="gl-flex gl-h-full gl-flex-col !gl-p-0">
        <button
          v-if="showGroupBy"
          type="button"
          data-testid="group-by-row"
          class="gl-flex gl-w-full gl-items-center gl-justify-between gl-border-none gl-bg-transparent gl-px-5 gl-pb-4 gl-pt-5"
          @click="openGroupByPage"
        >
          <span>{{ $options.i18n.groupBy }}</span>
          <span class="gl-flex gl-items-center gl-gap-2 gl-text-subtle">
            {{ groupByLabel }}
            <gl-icon name="chevron-right" />
          </span>
        </button>
        <work-item-display-settings-empty-groups
          v-if="showEmptyGroupsSetting"
          class="gl-pb-3"
          :namespace-preferences="namespacePreferences"
          @update-settings="onSettingsUpdate"
        />
        <work-item-display-settings-sort
          v-if="hasSortOptions"
          :sort-options="sortOptions"
          :sort-key="sortKey"
          :class="showGroupBy ? 'gl-pt-2' : 'gl-pt-5'"
          class="gl-px-5 gl-pb-4"
          @sort="onSort"
        />
        <div class="gl-border-t gl-p-2 gl-pt-5">
          <work-item-display-settings-metadata
            :is-signed-in="isSignedIn"
            :namespace-preferences="namespacePreferences"
            :is-service-desk-list="isServiceDeskList"
            :view-mode="viewMode"
            @update-settings="onSettingsUpdate"
          />
          <work-item-display-settings-user-preferences
            class="!gl-border-t gl-mt-auto gl-pb-5 gl-pt-5"
            :common-preferences="commonPreferences"
            :full-path="fullPath"
            :is-saved-view="isSavedView"
            :is-signed-in="isSignedIn"
            :work-item-type-id="workItemTypeId"
            @update-common-settings="$emit('update-common-settings', $event)"
          />
        </div>
      </div>
    </template>
  </gl-drawer>
</template>
