import { GlBadge, GlCollapsibleListbox, GlDaterangePicker, GlFormGroup, GlIcon } from '@gitlab/ui';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import DateRangeFilter from '~/explore/analytics_dashboards/components/date_range_filter.vue';
import {
  DEFAULT_DATE_RANGE_OPTIONS,
  DATE_RANGE_OPTIONS,
  TODAY,
  DEFAULT_SELECTED_DATE_RANGE_OPTION,
} from '~/explore/analytics_dashboards/components/constants';
import { dateRangeOptionToFilter } from '~/explore/analytics_dashboards/components/utils';
import {
  CHART_STYLER_INJECTION_KEY,
  CHART_STYLE_MODERN,
  createStyler,
} from '~/explore/analytics_dashboards/components/visualizations/chart_styles';

describe('DateRangeFilter', () => {
  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;

  const AVAILABLE_OPTIONS = DEFAULT_DATE_RANGE_OPTIONS.map((key) => DATE_RANGE_OPTIONS[key]);
  const dateRangeOption = AVAILABLE_OPTIONS.find((option) => !option.showDateRangePicker);
  const customRangeOption = AVAILABLE_OPTIONS.find((option) => option.showDateRangePicker);

  const createWrapper = (props = {}) => {
    wrapper = shallowMountExtended(DateRangeFilter, {
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
      stubs: { GlFormGroup },
      propsData: {
        ...props,
      },
    });
  };

  const createModernWrapper = (props = {}) => {
    wrapper = mountExtended(DateRangeFilter, {
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
      propsData: props,
      provide: { [CHART_STYLER_INJECTION_KEY]: createStyler(CHART_STYLE_MODERN) },
    });
  };

  const findDateRangePicker = () => wrapper.findComponent(GlDaterangePicker);
  const findCollapsibleListBox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findFormGroup = () => wrapper.findComponent(GlFormGroup);
  const findHelpIcon = () => findFormGroup().findComponent(GlIcon);
  const findDateRangeText = () => wrapper.findByTestId('date-range-text');
  const findDateRangeDetails = () => wrapper.findByTestId('date-range-details');
  const findLimitText = () => wrapper.findByTestId('date-range-limit-text');
  const findBadge = () => wrapper.findComponent(GlBadge);
  const findUtcIcon = () => wrapper.findByTestId('date-range-utc-icon');

  describe('default behaviour', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('renders a dropdown with the value set to the default selected option', () => {
      expect(findCollapsibleListBox().props().selected).toBe(
        DATE_RANGE_OPTIONS[DEFAULT_SELECTED_DATE_RANGE_OPTION].key,
      );
    });

    it('renders a dropdown item for each option', () => {
      AVAILABLE_OPTIONS.forEach((option, idx) => {
        expect(findCollapsibleListBox().props('items').at(idx).text).toBe(option.text);
      });
    });

    describe('when a dropdown item with a date range is clicked', () => {
      beforeEach(() => {
        findCollapsibleListBox().vm.$emit('select', dateRangeOption.key);
      });

      it('emits the selected date range', () => {
        expect(wrapper.emitted('change')).toStrictEqual([
          [dateRangeOptionToFilter(dateRangeOption)],
        ]);
      });
    });

    it('labels the dropdown "Date range"', () => {
      expect(findFormGroup().text()).toContain('Date range');
    });

    it('shows the selected range as text', () => {
      expect(findDateRangeText().text()).toBe(
        new Intl.DateTimeFormat('en-US', { dateStyle: 'medium', timeZone: 'UTC' }).formatRange(
          DATE_RANGE_OPTIONS[DEFAULT_SELECTED_DATE_RANGE_OPTION].startDate,
          DATE_RANGE_OPTIONS[DEFAULT_SELECTED_DATE_RANGE_OPTION].endDate,
        ),
      );
    });

    it('does not show the date range limit text', () => {
      expect(findLimitText().exists()).toBe(false);
    });

    it('shows an icon next to the label with a tooltip explaining dates are in UTC', () => {
      const helpIcon = findHelpIcon();
      const tooltip = getBinding(helpIcon.element, 'gl-tooltip');

      expect(helpIcon.props('name')).toBe('information-o');
      expect(helpIcon.attributes('title')).toBe(
        'Dates and times are displayed in the UTC timezone.',
      );
      expect(tooltip).toBeDefined();
    });

    it('does not have the class "gl-flex-col"', () => {
      expect(wrapper.classes()).not.toContain('gl-flex-col');
    });
  });

  describe('with a default option', () => {
    beforeEach(() => {
      createWrapper({ defaultOption: customRangeOption.key });
    });

    it('selects the provided default option', () => {
      expect(findCollapsibleListBox().props().selected).toBe(customRangeOption.key);
    });
  });

  describe('options', () => {
    it('overrides the default options', () => {
      const options = ['7d', 'today'];
      createWrapper({ options });

      const res = findCollapsibleListBox()
        .props('items')
        .map(({ value }) => value);

      expect(res).toEqual(options);
    });

    it('filters out invalid options', () => {
      createWrapper({ options: [...DEFAULT_DATE_RANGE_OPTIONS, '25d'] });

      expect(
        findCollapsibleListBox()
          .props('items')
          .map(({ value }) => value),
      ).not.toContain('25d');
    });
  });

  describe('date range picker', () => {
    describe('by default', () => {
      const { startDate, endDate } = DATE_RANGE_OPTIONS[DEFAULT_SELECTED_DATE_RANGE_OPTION];

      beforeEach(() => {
        createWrapper({ startDate, endDate });
      });

      describe('when a custom date range is selected', () => {
        beforeEach(async () => {
          await findCollapsibleListBox().vm.$emit('select', customRangeOption.key);
        });

        it('adds the class "gl-flex-col"', () => {
          expect(wrapper.classes()).toContain('gl-flex-col');
        });

        it('does not emit a new date range', () => {
          expect(wrapper.emitted('change')).toBeUndefined();
        });

        it('shows the date range picker with the provided date range', () => {
          expect(findDateRangePicker().props()).toMatchObject({
            toLabel: 'To',
            fromLabel: 'From',
            tooltip: '',
            defaultMinDate: null,
            defaultMaxDate: TODAY,
            maxDateRange: 0,
            value: {
              startDate,
              endDate,
            },
            defaultStartDate: startDate,
            defaultEndDate: endDate,
          });
        });
      });

      it('does not show the date range picker', () => {
        expect(findDateRangePicker().exists()).toBe(false);
      });

      describe('once a custom range is selected', () => {
        const customRange = {
          startDate: new Date(Date.UTC(2026, 0, 5)),
          endDate: new Date(Date.UTC(2026, 2, 31)),
        };

        beforeEach(async () => {
          await findCollapsibleListBox().vm.$emit('select', customRangeOption.key);
        });

        it('emits the range the picker sets', () => {
          findDateRangePicker().vm.$emit('input', customRange);

          expect(wrapper.emitted('change')).toStrictEqual([
            [{ ...customRange, dateRangeOption: 'custom' }],
          ]);
        });

        // The picker emits each bound as it is picked, and a panel would fill the missing one
        // with a default, querying a window nobody asked for.
        it.each([
          ['start', { ...customRange, startDate: null }],
          ['end', { ...customRange, endDate: null }],
        ])('does not emit a range that is still missing its %s', (_, halfFilledRange) => {
          findDateRangePicker().vm.$emit('input', halfFilledRange);

          expect(wrapper.emitted('change')).toBeUndefined();
        });
      });
    });

    describe('with a custom range selected', () => {
      const startDate = new Date(2026, 0, 1);
      const endDate = new Date(2026, 1, 1);

      beforeEach(async () => {
        createWrapper({ startDate, endDate });
        await findCollapsibleListBox().vm.$emit('select', customRangeOption.key);
      });

      it('does not repeat the custom range as text', () => {
        expect(findDateRangeText().exists()).toBe(false);
      });

      describe('when there is no limit', () => {
        it('does not render the line', () => {
          expect(findDateRangeDetails().exists()).toBe(false);
        });
      });
    });

    describe.each([
      { dateRangeLimit: 1, expectedText: 'Up to 1 day' },
      { dateRangeLimit: 12, expectedText: 'Up to 12 days' },
      { dateRangeLimit: 180, expectedText: 'Up to 180 days' },
    ])('when given a date range limit of $dateRangeLimit', ({ dateRangeLimit, expectedText }) => {
      beforeEach(() => {
        createWrapper({ dateRangeLimit });
      });

      it('does not show the limit text for a preset range', () => {
        expect(findLimitText().exists()).toBe(false);
      });

      describe('when a custom range is selected', () => {
        beforeEach(async () => {
          await findCollapsibleListBox().vm.$emit('select', customRangeOption.key);
        });

        it('applies the limit to the date range picker', () => {
          expect(findDateRangePicker().props('maxDateRange')).toBe(dateRangeLimit);
        });

        it('shows the limit as plain text', () => {
          expect(findLimitText().text()).toBe(expectedText);
          expect(findBadge().exists()).toBe(false);
        });

        it('keeps the tooltip to the UTC note', () => {
          expect(findHelpIcon().attributes('title')).toBe(
            'Dates and times are displayed in the UTC timezone.',
          );
        });
      });
    });

    describe('when given a date range history limit', () => {
      beforeEach(async () => {
        createWrapper({ dateRangeHistoryLimit: 730 });
        await findCollapsibleListBox().vm.$emit('select', customRangeOption.key);
      });

      it('does not allow a custom range to start more than that many days ago', () => {
        expect(findDateRangePicker().props('defaultMinDate')).toEqual(new Date(2018, 6, 7));
      });
    });
  });

  describe('in the modern theme', () => {
    const findToggle = () => wrapper.find('[data-testid="base-dropdown-toggle"] button');

    beforeEach(() => {
      createModernWrapper();
    });

    it('drops the form group label, leaving the toggle to name the filter', () => {
      expect(wrapper.findComponent(GlFormGroup).exists()).toBe(false);
      expect(wrapper.text().match(/Date range/g) ?? []).toHaveLength(1);
    });

    it('shows Date range and the selected option on the toggle', () => {
      expect(wrapper.findByTestId('dashboard-filter-toggle-label').text()).toBe('Date range');
      expect(wrapper.findByTestId('dashboard-filter-toggle-value').text()).toBe('Last 30 days');
      expect(findToggle().attributes('aria-label')).toBe('Date range: Last 30 days');
    });

    it('names the panel after the toggle', () => {
      const listbox = wrapper.find('[role="listbox"]');

      expect(listbox.attributes('aria-labelledby')).toBe(findToggle().attributes('id'));
    });

    describe('when another option is picked', () => {
      beforeEach(async () => {
        await findCollapsibleListBox().vm.$emit('select', dateRangeOption.key);
      });

      it('updates the toggle', () => {
        expect(findToggle().attributes('aria-label')).toBe(`Date range: ${dateRangeOption.text}`);
      });
    });

    it('moves the UTC note next to the dates of a preset range', () => {
      expect(findDateRangeText().exists()).toBe(true);
      expect(findUtcIcon().attributes('title')).toBe(
        'Dates and times are displayed in the UTC timezone.',
      );
      expect(getBinding(findUtcIcon().element, 'gl-tooltip')).toBeDefined();
      expect(findLimitText().exists()).toBe(false);
    });

    describe('with a custom range selected', () => {
      beforeEach(() => findCollapsibleListBox().vm.$emit('select', customRangeOption.key));

      it('does not render the line, UTC icon included, without a limit', () => {
        expect(findDateRangeDetails().exists()).toBe(false);
        expect(findUtcIcon().exists()).toBe(false);
      });

      it('keeps the From and To labels for screen readers only', () => {
        expect(findDateRangePicker().props('labelClass')).toBe('gl-sr-only');
      });
    });
  });

  describe('in the modern theme with a custom range and a limit', () => {
    beforeEach(async () => {
      createModernWrapper({ dateRangeLimit: 90 });
      await findCollapsibleListBox().vm.$emit('select', customRangeOption.key);
    });

    it('shows the limit text followed by the UTC icon, without dates or a badge', () => {
      expect(findLimitText().text()).toBe('Up to 90 days');
      expect(findUtcIcon().exists()).toBe(true);
      expect(findLimitText().element.nextElementSibling).toBe(findUtcIcon().element);
      expect(findDateRangeText().exists()).toBe(false);
      expect(findBadge().exists()).toBe(false);
    });
  });

  describe('in the classic theme', () => {
    it('keeps the UTC note off the dates', () => {
      createWrapper();

      expect(findUtcIcon().exists()).toBe(false);
    });

    describe('with a limit', () => {
      beforeEach(() => {
        createWrapper({ dateRangeLimit: 90 });
      });

      it('shows the dates but no limit or UTC icon for a preset range', () => {
        expect(findDateRangeText().exists()).toBe(true);
        expect(findLimitText().exists()).toBe(false);
        expect(findUtcIcon().exists()).toBe(false);
      });

      describe('and a custom range', () => {
        beforeEach(async () => {
          await findCollapsibleListBox().vm.$emit('select', customRangeOption.key);
        });

        it('shows only the limit text', () => {
          expect(findLimitText().text()).toBe('Up to 90 days');
          expect(findUtcIcon().exists()).toBe(false);
          expect(findDateRangeText().exists()).toBe(false);
          expect(findBadge().exists()).toBe(false);
        });
      });
    });
  });
});
