import { mountExtended } from 'helpers/vue_test_utils_helper';
import {
  CHART_STYLE_MODERN,
  createStyler,
} from '~/explore/analytics_dashboards/components/visualizations/chart_styles';
import StyledTooltipContent from '~/glql/components/presenters/chart/styled_tooltip_content.vue';

describe('StyledTooltipContent', () => {
  let wrapper;

  const params = {
    seriesData: [
      { seriesName: 'Shown', seriesIndex: 0, stack: 'metrics', value: 3 },
      { seriesName: 'Pending', seriesIndex: 1, stack: 'metrics', value: '-' },
      { seriesName: 'Accepted', seriesIndex: 2, stack: 'metrics', value: 10 },
    ],
  };

  const createComponent = (props = {}) => {
    wrapper = mountExtended(StyledTooltipContent, {
      propsData: {
        params,
        styler: createStyler(CHART_STYLE_MODERN),
        formatValue: (label, value) => `${value} pts`,
        ...props,
      },
    });
  };

  const findTotal = () => wrapper.findByTestId('styled-tooltip-total');

  describe('with a series that has no value', () => {
    beforeEach(() => {
      createComponent();
    });

    it('lists the largest value first and the series without a value last', () => {
      expect(wrapper.text()).toMatch(/Accepted\s+10 pts\s+Shown\s+3 pts\s+Pending\s+No data/);
    });

    it('does not pass the gap to the value formatter', () => {
      expect(wrapper.text()).not.toContain('null pts');
    });
  });

  describe('with a total formatter', () => {
    beforeEach(() => {
      createComponent({ formatTotal: (total) => `${total} in all` });
    });

    it('adds the total of the series that have a value', () => {
      expect(findTotal().text()).toMatch(/Total\s+13 in all/);
    });
  });

  describe('without a total formatter', () => {
    beforeEach(() => {
      createComponent({ formatTotal: null });
    });

    it('adds no total', () => {
      expect(findTotal().exists()).toBe(false);
    });
  });
});
