import { mountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import { setLanguage } from 'jest/__helpers__/locale_helper';
import {
  TABLE_METRICS,
  TREND_STYLE_DESC,
  VSD_COMPARISON_TABLE_TRACKING_PROPERTY,
} from 'ee/explore/analytics_dashboards/metrics/constants';
import ComparisonTable from 'ee/explore/analytics_dashboards/metrics/components/comparison_table.vue';
import TrendLine from '~/explore/analytics_dashboards/components/visualizations/data_table/trend_line.vue';
import { buildMetricLink } from '~/explore/analytics_dashboards/metrics/utils';
import { mockComparativeTableData } from '../mock_data';

describe('Comparison table', () => {
  let wrapper;

  const now = new Date();
  const mockMetric = { identifier: 'lead_time', value: 'Lead time' };
  const requestPath = 'groups/test';
  const isProject = false;
  const filterLabels = ['test::one', 'test::two'];

  const createWrapper = (props = {}) => {
    wrapper = mountExtended(ComparisonTable, {
      attachTo: document.body,
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
      propsData: {
        tableData: mockComparativeTableData,
        requestPath,
        isProject,
        now,
        filterLabels,
        ...props,
      },
    });
  };

  const findMetricTableCell = (identifier) =>
    wrapper.findComponentByTestId(`${identifier}-metric-cell`);
  const findMetricNameWrapper = (identifier) =>
    findMetricTableCell(identifier).element.parentElement;
  const findMetricComparisonSkeletons = () => wrapper.findAllByTestId('metric-comparison-skeleton');
  const findTrendLine = () => wrapper.findComponent(TrendLine);
  const findTrendLineSkeleton = () => wrapper.findByTestId('metric-chart-skeleton');
  const findCellErrors = () => wrapper.findAllByTestId('metric-cell-error');
  const findRetryButton = () => wrapper.findByTestId('metric-retry-button');
  const findTrendIndicator = () => wrapper.findByTestId('metric-trend-indicator');
  const findValueLimitInfoIcon = () => wrapper.findByTestId('metric-max-value-info-icon');
  const findUnavailableInfoIcon = () => wrapper.findByTestId('metric-unavailable-info-icon');

  describe('metric table cell', () => {
    describe.each(Object.keys(TABLE_METRICS))('%s metric', (identifier) => {
      beforeEach(() => {
        createWrapper();
      });

      it('renders table cell', () => {
        expect(findMetricTableCell(identifier).exists()).toBe(true);
        expect(findMetricTableCell(identifier).props()).toMatchObject({
          identifier,
          link: buildMetricLink({ identifier, isProject, namespace: requestPath, filterLabels }),
          trackingProperty: VSD_COMPARISON_TABLE_TRACKING_PROPERTY,
        });
      });
    });
  });

  it('shows loading skeletons for each metric comparison cell', () => {
    createWrapper({ tableData: [{ metric: mockMetric }] });
    expect(findMetricComparisonSkeletons()).toHaveLength(3);
  });

  describe('when the metric failed to load', () => {
    beforeEach(() => {
      createWrapper({
        tableData: [{ metric: mockMetric }],
        failedMetrics: [mockMetric.identifier],
      });
    });

    it('renders an error instead of a skeleton for each metric comparison cell', () => {
      expect(findMetricComparisonSkeletons()).toHaveLength(0);
      expect(findCellErrors()).toHaveLength(3);
    });

    it('keeps the sparkline loading, as only the metric values failed', () => {
      expect(findTrendLineSkeleton().exists()).toBe(true);
    });

    it('keeps the metric name and Retry on one line', () => {
      expect(findMetricNameWrapper(mockMetric.identifier).className).toContain(
        'gl-whitespace-nowrap',
      );
    });

    it('lets the name of a metric that did not fail wrap', () => {
      createWrapper({ tableData: [{ metric: mockMetric }] });

      expect(findMetricNameWrapper(mockMetric.identifier).className).not.toContain(
        'gl-whitespace-nowrap',
      );
    });

    it('renders one Retry button, next to the metric name', () => {
      expect(wrapper.findAllByTestId('metric-retry-button')).toHaveLength(1);
      expect(findRetryButton().attributes('aria-label')).toBe('Retry loading Lead time');
    });

    describe('when Retry is clicked', () => {
      beforeEach(() => {
        findRetryButton().trigger('click');
      });

      it('emits `retry`', () => {
        expect(wrapper.emitted('retry')).toHaveLength(1);
      });

      it('moves focus to the metric name, since the Retry button goes away', () => {
        expect(document.activeElement).toBe(findMetricNameWrapper(mockMetric.identifier));
      });
    });

    it('still renders a sparkline that loaded', () => {
      createWrapper({
        tableData: [{ metric: mockMetric, chart: { data: [['', 1]] } }],
        failedMetrics: [mockMetric.identifier],
      });

      expect(findTrendLine().exists()).toBe(true);
    });

    it('does not replace values that did load', () => {
      createWrapper({
        tableData: [{ metric: mockMetric, thisMonth: { value: 8000, change: 0.6 } }],
        failedMetrics: [mockMetric.identifier],
      });

      expect(wrapper.findByText('8,000').exists()).toBe(true);
      expect(findCellErrors()).toHaveLength(2);
    });

    it('only affects the failed metric', () => {
      createWrapper({
        tableData: [{ metric: mockMetric }],
        failedMetrics: ['deployment_frequency'],
      });

      expect(findCellErrors()).toHaveLength(0);
      expect(findRetryButton().exists()).toBe(false);
      expect(findMetricComparisonSkeletons()).toHaveLength(3);
    });
  });

  describe('date range table cell', () => {
    const valueLimit = {
      max: 10001,
      mask: '10000+',
      description: 'The maximum value has been exceeded',
    };

    const mockTimePeriods = [
      {
        change: 0.25,
        value: valueLimit.mask,
        valueLimitMessage: valueLimit.description,
      },
      {
        change: 0.6,
        value: 8000,
      },
      {
        change: 0,
        value: 6000,
      },
    ];

    describe('When value has exceeded maximum value', () => {
      const [timePeriodWithMaximum] = mockTimePeriods;

      beforeEach(() => {
        createWrapper({
          tableData: [
            {
              metric: mockMetric,
              thisMonth: timePeriodWithMaximum,
              valueLimit,
            },
          ],
        });
      });

      it('displays correct value', () => {
        const { value } = timePeriodWithMaximum;

        expect(wrapper.findByText(value).exists()).toBe(true);
      });

      it(`should render value limit info icon with tooltip`, () => {
        const tooltip = getBinding(findValueLimitInfoIcon().element, 'gl-tooltip');

        expect(findValueLimitInfoIcon().exists()).toBe(true);
        expect(tooltip).toBeDefined();
        expect(findValueLimitInfoIcon().attributes('title')).toBe(
          timePeriodWithMaximum.valueLimitMessage,
        );
      });

      it('should not render trend indicator', () => {
        expect(findTrendIndicator().exists()).toBe(false);
      });
    });

    describe('when the value is unavailable', () => {
      const unavailableMessage = 'Too many merge requests to calculate this metric.';

      beforeEach(() => {
        createWrapper({
          tableData: [
            {
              metric: mockMetric,
              thisMonth: { value: '-', change: -1, unavailableMessage },
            },
          ],
        });
      });

      it('renders the unavailable info icon with the message', () => {
        expect(getBinding(findUnavailableInfoIcon().element, 'gl-tooltip')).toBeDefined();
        expect(findUnavailableInfoIcon().attributes('title')).toBe(unavailableMessage);
      });

      it('does not render the trend indicator', () => {
        expect(findTrendIndicator().exists()).toBe(false);
      });
    });

    describe.each`
      description                                               | timePeriodIndex | shouldRenderTrendIndicator | formattedValue | language
      ${'When value has changed from previous month'}           | ${1}            | ${true}                    | ${'8,000'}     | ${'en-US'}
      ${'When value has not changed or exceeded maximum value'} | ${2}            | ${false}                   | ${'6.000'}     | ${'de-DE'}
    `(
      '$description',
      ({ timePeriodIndex, shouldRenderTrendIndicator, formattedValue, language }) => {
        const findMetricDataRow = () => wrapper.find('tbody tr');

        beforeEach(() => {
          setLanguage(language);

          createWrapper({
            tableData: [
              {
                metric: mockMetric,
                thisMonth: mockTimePeriods[timePeriodIndex],
                valueLimit,
              },
            ],
          });
        });

        it('displays correct value', () => {
          expect(findMetricDataRow().html()).toContain(formattedValue);
        });

        it(`${
          shouldRenderTrendIndicator ? 'should render' : 'should not render'
        } trend indicator`, () => {
          expect(findTrendIndicator().exists()).toBe(shouldRenderTrendIndicator);
        });

        it(`should not render value limit info icon`, () => {
          expect(findValueLimitInfoIcon().exists()).toBe(false);
        });
      },
    );
  });

  describe('sparkline chart', () => {
    beforeEach(() => {
      // Needed due to a deprecation in the GlSparkline API:
      // https://gitlab.com/gitlab-org/gitlab-ui/-/issues/2119 [CLOSED]
      // eslint-disable-next-line no-console
      console.warn = jest.fn();
    });

    describe('when there is no data', () => {
      beforeEach(() => {
        createWrapper({ tableData: [{ metric: mockMetric }] });
      });

      it('renders the skeleton', () => {
        expect(findTrendLine().exists()).toBe(false);
        expect(findTrendLineSkeleton().exists()).toBe(true);
      });
    });

    describe('when the chart failed to load', () => {
      beforeEach(() => {
        createWrapper({
          tableData: [{ metric: mockMetric }],
          failedChartMetrics: [mockMetric.identifier],
        });
      });

      it('renders no sparkline and no skeleton', () => {
        expect(findTrendLineSkeleton().exists()).toBe(false);
        expect(findTrendLine().exists()).toBe(false);
      });

      it('renders the Retry button next to the metric name', () => {
        expect(findRetryButton().exists()).toBe(true);
      });
    });

    describe('when there is data', () => {
      beforeEach(() => {
        createWrapper({
          tableData: [
            {
              metric: mockMetric,
              chart: {
                data: [['', 1]],
              },
            },
          ],
        });
      });

      it('renders the line', () => {
        expect(findTrendLineSkeleton().exists()).toBe(false);
        expect(findTrendLine().exists()).toBe(true);
      });
    });

    it('applies the metric trend style', () => {
      createWrapper({
        tableData: [
          {
            metric: mockMetric,
            trendStyle: TREND_STYLE_DESC,
            chart: {
              data: [['', 1]],
            },
          },
        ],
      });
      expect(findTrendLine().props('trendStyle')).toEqual(TREND_STYLE_DESC);
    });
  });
});
