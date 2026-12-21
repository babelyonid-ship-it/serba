import { GlButton } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import MetricRetryButton from 'ee/explore/analytics_dashboards/metrics/components/metric_retry_button.vue';

describe('MetricRetryButton', () => {
  let wrapper;

  const findButton = () => wrapper.findComponent(GlButton);

  beforeEach(() => {
    wrapper = shallowMountExtended(MetricRetryButton, {
      propsData: { metricLabel: 'Lead time' },
    });
  });

  it('renders a link-style button', () => {
    expect(findButton().props('variant')).toBe('link');
    expect(findButton().text()).toBe('Retry');
  });

  it('names the metric in its accessible label', () => {
    expect(findButton().attributes('aria-label')).toBe('Retry loading Lead time');
  });

  it('does not HTML-escape the metric name in its accessible label', () => {
    wrapper = shallowMountExtended(MetricRetryButton, {
      propsData: { metricLabel: "Taux d'échec & délai" },
    });

    expect(findButton().attributes('aria-label')).toBe("Retry loading Taux d'échec & délai");
  });

  describe('when clicked', () => {
    beforeEach(() => {
      findButton().vm.$emit('click');
    });

    it('emits `retry`', () => {
      expect(wrapper.emitted('retry')).toHaveLength(1);
    });
  });
});
