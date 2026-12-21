import { dashboardThemeArgTypes, withDashboardTheme } from '../stories_decorators';
import DateRangeFilter from './date_range_filter.vue';
import { DEFAULT_SELECTED_DATE_RANGE_OPTION } from './constants';
import { getDateRange } from './utils';

export default {
  component: DateRangeFilter,
  title: 'explore/analytics_dashboards/components/date_range_filter',
  decorators: [withDashboardTheme()],
  argTypes: {
    ...dashboardThemeArgTypes,
  },
};

// Holds the range like the dashboard page does, so picking an option or dates updates the filter.
const Template = (args, { argTypes }) => ({
  components: { DateRangeFilter },
  props: Object.keys(argTypes),
  data() {
    const option = getDateRange(this.defaultOption);

    return {
      range: {
        startDate: this.startDate ?? option.startDate,
        endDate: this.endDate ?? option.endDate,
      },
    };
  },
  watch: {
    startDate(startDate) {
      this.range = { ...this.range, startDate };
    },
    endDate(endDate) {
      this.range = { ...this.range, endDate };
    },
  },
  template: `
    <div style="height:200px;" class="gl-py-3">
      <date-range-filter
        :default-option="defaultOption"
        :start-date="range.startDate"
        :end-date="range.endDate"
        :options="options"
        :date-range-limit="dateRangeLimit"
        :date-range-history-limit="dateRangeHistoryLimit"
        @change="range = $event"
      />
    </div>
  `,
});

const defaultArgs = {
  defaultOption: DEFAULT_SELECTED_DATE_RANGE_OPTION,
};

export const Default = Template.bind({});
Default.args = defaultArgs;

export const WithDateRangeLimit = Template.bind({});
WithDateRangeLimit.args = {
  ...defaultArgs,
  dateRangeLimit: 30,
};

export const CustomRangeWithDateRangeLimit = Template.bind({});
CustomRangeWithDateRangeLimit.args = {
  defaultOption: 'custom',
  startDate: new Date(2026, 0, 1),
  endDate: new Date(2026, 1, 1),
  dateRangeLimit: 180,
};

export const Modern = Template.bind({});
Modern.args = {
  ...defaultArgs,
  theme: 'modern',
};

export const ModernCustomRangeWithDateRangeLimit = Template.bind({});
ModernCustomRangeWithDateRangeLimit.args = {
  ...CustomRangeWithDateRangeLimit.args,
  theme: 'modern',
};
