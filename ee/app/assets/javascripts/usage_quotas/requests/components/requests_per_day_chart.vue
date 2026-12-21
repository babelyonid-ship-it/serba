<script>
import { GlCard, GlIcon, GlLoadingIcon } from '@gitlab/ui';
import { GlStackedColumnChart } from '@gitlab/ui/src/charts';
import {
  GL_COLOR_DATA_BLUE_500,
  GL_COLOR_DATA_ORANGE_500,
} from '@gitlab/ui/src/tokens/build/js/tokens';
import { getDatesInRange, newDate } from '~/lib/utils/datetime/date_calculation_utility';
import { toISODateFormat } from '~/lib/utils/datetime/date_format_utility';
import { localeDateFormat } from '~/lib/utils/datetime/locale_dateformat';
import { formatNumber, s__ } from '~/locale';
import { getPeriod } from '../utils';

export default {
  name: 'RequestsPerDayChart',
  components: { GlCard, GlIcon, GlLoadingIcon, GlStackedColumnChart },
  props: {
    loading: {
      type: Boolean,
      required: false,
      default: false,
    },
    error: {
      type: Boolean,
      required: false,
      default: false,
    },
    // One per UTC day: { date, requestCount, wouldBlockCount }.
    days: {
      type: Array,
      required: false,
      default: () => [],
    },
  },
  computed: {
    dates() {
      const { start, end } = getPeriod();
      return getDatesInRange(newDate(start), newDate(end), toISODateFormat);
    },
    daysByDate() {
      return Object.fromEntries(this.days.map((day) => [day.date, day]));
    },
    bars() {
      return [
        {
          name: s__('UsageQuota|Within the limit'),
          stack: 'requests',
          data: this.dailyValues(this.withinLimit),
        },
        {
          name: s__('UsageQuota|Would be blocked'),
          stack: 'requests',
          data: this.dailyValues(this.wouldBlock),
        },
      ];
    },
    chartOptions() {
      return {
        xAxis: {
          type: 'category',
          axisTick: { show: false },
          axisLabel: {
            formatter: this.formatDay,
          },
        },
        yAxis: [{ type: 'value', axisLabel: { formatter: this.formatCount } }],
      };
    },
  },
  methods: {
    dailyValues(valueOf) {
      return this.dates.map((date) => {
        const day = this.daysByDate[date];
        return [date, day ? valueOf(day) : null];
      });
    },
    withinLimit(day) {
      return day.requestCount - day.wouldBlockCount;
    },
    wouldBlock(day) {
      return day.wouldBlockCount;
    },
    formatDay(date) {
      return localeDateFormat.asDateWithoutYear.format(newDate(date));
    },
    formatCount(value) {
      return formatNumber(value, { notation: 'compact', maximumFractionDigits: 1 });
    },
  },
  palette: [GL_COLOR_DATA_BLUE_500, GL_COLOR_DATA_ORANGE_500],
  CHART_HEIGHT: 300,
};
</script>

<template>
  <gl-card class="gl-mt-5" :aria-busy="loading" data-testid="requests-per-day-chart">
    <template #header>
      <h3 class="gl-heading-4 !gl-mb-0">{{ s__('UsageQuota|Requests per day') }}</h3>
      <p class="gl-mb-0 gl-mt-1 gl-text-sm gl-text-subtle" data-testid="requests-per-day-subtitle">
        {{
          s__(
            "UsageQuota|Requests within the limit, and those the limit would block once it's enforced.",
          )
        }}
      </p>
    </template>

    <div
      v-if="loading"
      class="gl-flex gl-items-center gl-justify-center"
      :style="{ height: `${$options.CHART_HEIGHT}px` }"
    >
      <gl-loading-icon size="lg" data-testid="requests-per-day-loading" />
    </div>

    <div v-else-if="error" class="gl-flex gl-gap-2" data-testid="requests-per-day-error">
      <gl-icon name="error" variant="danger" class="gl-flex-none" />
      <span class="gl-text-subtle">
        {{ s__('UsageQuota|Requests per day could not be loaded. Refresh the page to try again.') }}
      </span>
    </div>

    <gl-stacked-column-chart
      v-else
      :accessible-title="s__('UsageQuota|Requests per day')"
      :bars="bars"
      :group-by="dates"
      :option="chartOptions"
      :custom-palette="$options.palette"
      :include-legend-avg-max="false"
      :height="$options.CHART_HEIGHT"
      x-axis-type="category"
      :x-axis-title="s__('UsageQuota|Day (UTC)')"
      :y-axis-title="s__('UsageQuota|Requests')"
      width="auto"
    >
      <template #tooltip-title="{ params }">{{ params ? formatDay(params.value) : '' }}</template>

      <template #tooltip-value="{ value }">
        <template v-if="value[1] != null">{{ formatCount(value[1]) }}</template>
        <template v-else>—</template>
      </template>
    </gl-stacked-column-chart>
  </gl-card>
</template>
