<script>
import { GlCollapsibleListbox, GlDaterangePicker, GlIcon, GlTooltipDirective } from '@gitlab/ui';
import { getCurrentUtcDate, nDaysBefore } from '~/lib/utils/datetime_utility';
import { createDateTimeFormat, n__ } from '~/locale';
import { dateRangeOptionToFilter, getDateRangeOption } from './utils';
import DashboardFilterToggle from './dashboard_filter_toggle.vue';
import dashboardFilterThemeMixin from './dashboard_filter_theme_mixin';
import {
  TODAY,
  DATE_RANGE_OPTIONS,
  DATE_RANGE_OPTION_KEYS,
  DEFAULT_DATE_RANGE_OPTIONS,
  DEFAULT_SELECTED_DATE_RANGE_OPTION,
} from './constants';

export default {
  name: 'AnalyticsDashboardsDateRangeFilter',
  components: {
    DashboardFilterToggle,
    GlCollapsibleListbox,
    GlDaterangePicker,
    GlIcon,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  mixins: [dashboardFilterThemeMixin],
  props: {
    defaultOption: {
      type: String,
      required: false,
      default: DEFAULT_SELECTED_DATE_RANGE_OPTION,
    },
    startDate: {
      type: Date,
      required: false,
      default: null,
    },
    endDate: {
      type: Date,
      required: false,
      default: null,
    },
    dateRangeLimit: {
      type: Number,
      required: false,
      default: 0,
    },
    // How many days back a custom range can start. 0 means no limit.
    dateRangeHistoryLimit: {
      type: Number,
      required: false,
      default: 0,
    },
    options: {
      type: Array,
      required: false,
      default: () => DEFAULT_DATE_RANGE_OPTIONS,
    },
  },
  emits: ['change'],
  data() {
    return {
      selectedItem: this.options.includes(this.defaultOption)
        ? getDateRangeOption(this.defaultOption)
        : getDateRangeOption(DEFAULT_SELECTED_DATE_RANGE_OPTION),
    };
  },
  computed: {
    dateRange: {
      get() {
        return { startDate: this.startDate, endDate: this.endDate };
      },
      // GlDaterangePicker emits each bound as the user picks it, so a custom range arrives
      // half filled. A panel would fill the missing bound with a default and query a window
      // nobody asked for, so hold the change until both are set.
      set({ startDate, endDate }) {
        if (!startDate || !endDate) return;

        this.$emit(
          'change',
          dateRangeOptionToFilter({
            ...this.selectedItem,
            startDate,
            endDate,
          }),
        );
      },
    },
    minDate() {
      if (!this.dateRangeHistoryLimit) return null;

      // The picker works in local days, so start from the UTC calendar day at local midnight.
      return nDaysBefore(getCurrentUtcDate(), this.dateRangeHistoryLimit);
    },
    showDateRangeLimit() {
      return Boolean(this.selectedItem.showDateRangePicker && this.dateRangeLimit);
    },
    dateRangeLimitText() {
      return n__('Analytics|Up to %d day', 'Analytics|Up to %d days', this.dateRangeLimit);
    },
    // A custom range already shows its dates in the picker inputs.
    dateRangeText() {
      const { startDate, endDate, showDateRangePicker } = this.selectedItem;
      if (showDateRangePicker || !startDate || !endDate) return '';

      return createDateTimeFormat({ dateStyle: 'medium', timeZone: 'UTC' }).formatRange(
        startDate,
        endDate,
      );
    },
    dropdownItems() {
      return this.options
        .filter((opt) => DATE_RANGE_OPTION_KEYS.includes(opt))
        .map((key) => {
          const item = getDateRangeOption(key);
          return { text: item.text, value: key };
        });
    },
  },
  methods: {
    selectItem(key) {
      const item = getDateRangeOption(key);
      this.selectedItem = item;

      const { startDate, endDate, showDateRangePicker = false } = item;
      if (!showDateRangePicker && startDate && endDate) {
        this.dateRange = { startDate, endDate };
      }
    },
  },
  DATE_RANGE_OPTIONS,
  TODAY,
};
</script>

<template>
  <div
    data-testid="dashboard-filters-date-range"
    class="gl-flex gl-w-full gl-flex-wrap gl-gap-3 @sm/panel:gl-w-auto @sm/panel:gl-flex-row"
    :class="{
      'gl-flex-col': selectedItem.showDateRangePicker,
      '@sm/panel:gl-items-start': softChrome || selectedItem.showDateRangePicker,
      'gl-items-end': !softChrome && !selectedItem.showDateRangePicker,
    }"
  >
    <component :is="filterWrapper" class="gl-mb-0 @sm/panel:gl-shrink-0">
      <template #label>
        {{ s__('AnalyticsDashboards|Date range') }}
        <gl-icon
          v-gl-tooltip
          :title="s__('Analytics|Dates and times are displayed in the UTC timezone.')"
          name="information-o"
          variant="subtle"
        />
      </template>
      <gl-collapsible-listbox
        class="gl-w-full @sm/panel:gl-w-auto"
        :items="dropdownItems"
        :selected="selectedItem.key"
        @select="selectItem($event)"
      >
        <template v-if="softChrome" #toggle="{ accessibilityAttributes }">
          <dashboard-filter-toggle
            :label="s__('AnalyticsDashboards|Date range')"
            :value="selectedItem.text"
            :accessibility-attributes="accessibilityAttributes"
          />
        </template>
      </gl-collapsible-listbox>
    </component>
    <!-- Zero bases here and on the picker make each row wrap only once its items reach their minimum width. -->
    <div
      v-if="selectedItem.showDateRangePicker || dateRangeText"
      class="gl-flex gl-flex-col gl-gap-3 @sm/panel:gl-grow @sm/panel:gl-basis-0 @sm/panel:gl-flex-row @sm/panel:gl-flex-wrap"
      :class="{
        '@sm/panel:gl-items-start': softChrome,
        '@sm/panel:gl-items-end': !softChrome,
      }"
    >
      <gl-daterange-picker
        v-if="selectedItem.showDateRangePicker"
        v-model="dateRange"
        class="@sm/panel:gl-grow @sm/panel:gl-basis-0"
        :default-start-date="dateRange.startDate"
        :default-end-date="dateRange.endDate"
        :default-min-date="minDate"
        :default-max-date="$options.TODAY"
        :max-date-range="dateRangeLimit"
        :to-label="__('To')"
        :from-label="__('From')"
        :label-class="softChrome ? 'gl-sr-only' : ''"
        start-picker-class="gl-flex-col @sm:gl-gap-y-0 @sm/panel:gl-min-w-18"
        end-picker-class="gl-flex-col @sm:gl-gap-y-0 @sm/panel:gl-min-w-18"
        same-day-selection
      />
      <div
        v-if="dateRangeText || showDateRangeLimit"
        class="gl-flex gl-min-h-7 gl-items-center gl-gap-3 @sm/panel:gl-whitespace-nowrap"
        data-testid="date-range-details"
      >
        <span v-if="dateRangeText" data-testid="date-range-text">{{ dateRangeText }}</span>
        <span
          v-if="showDateRangeLimit"
          class="gl-whitespace-nowrap gl-text-subtle"
          data-testid="date-range-limit-text"
          >{{ dateRangeLimitText }}</span
        >
        <gl-icon
          v-if="softChrome"
          v-gl-tooltip
          :title="s__('Analytics|Dates and times are displayed in the UTC timezone.')"
          name="information-o"
          variant="subtle"
          data-testid="date-range-utc-icon"
        />
      </div>
    </div>
  </div>
</template>
