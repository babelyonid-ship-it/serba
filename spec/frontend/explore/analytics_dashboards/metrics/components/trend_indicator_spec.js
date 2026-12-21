import { shallowMount } from '@vue/test-utils';
import {
  TREND_STYLE_DESC,
  TREND_STYLE_NONE,
} from '~/explore/analytics_dashboards/metrics/constants';
import TrendIndicator from '~/explore/analytics_dashboards/metrics/components/trend_indicator.vue';

describe('Analytics trend indicator', () => {
  let wrapper;

  function createComponent(propsData = {}) {
    wrapper = shallowMount(TrendIndicator, { propsData });
  }

  it('renders a positive change with green text', () => {
    createComponent({ change: 100 });
    expect(wrapper.classes('gl-text-success')).toBe(true);
  });

  it('renders a negative change with red text', () => {
    createComponent({ change: -100 });
    expect(wrapper.classes('gl-text-danger')).toBe(true);
  });

  describe('when trendStyle = DESC', () => {
    it('renders a positive change with red text', () => {
      createComponent({ change: 100, trendStyle: TREND_STYLE_DESC });
      expect(wrapper.classes('gl-text-danger')).toBe(true);
    });

    it('renders a negative change with green text', () => {
      createComponent({ change: -100, trendStyle: TREND_STYLE_DESC });
      expect(wrapper.classes('gl-text-success')).toBe(true);
    });
  });

  describe('when trendStyle = NONE', () => {
    beforeEach(() => {
      createComponent({ change: 100, trendStyle: TREND_STYLE_NONE });
    });

    it('renders the change with default color', () => {
      expect(wrapper.classes('gl-text-color-default')).toBe(true);
    });
  });
});
