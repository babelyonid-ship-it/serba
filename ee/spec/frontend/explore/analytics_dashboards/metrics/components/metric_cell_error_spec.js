import { mountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import MetricCellError from 'ee/explore/analytics_dashboards/metrics/components/metric_cell_error.vue';

describe('MetricCellError', () => {
  let wrapper;

  const message = "Couldn't load this metric. Retry.";

  const findIcon = () => wrapper.find('svg');

  beforeEach(() => {
    // Mounted, not shallow: the <svg>'s role, name and focusability come from GlIcon itself
    wrapper = mountExtended(MetricCellError, {
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
    });
  });

  it('renders a warning icon', () => {
    expect(findIcon().attributes('data-testid')).toBe('metric-cell-error');
    expect(findIcon().find('use').attributes('href')).toContain('#warning');
  });

  it('explains the failure in a tooltip', () => {
    expect(getBinding(findIcon().element, 'gl-tooltip').value).toBe(message);
  });

  it('is a focusable, named image for keyboard and screen reader users', () => {
    expect(findIcon().attributes()).toMatchObject({
      role: 'img',
      'aria-label': message,
      tabindex: '0',
    });
    expect(findIcon().attributes('aria-hidden')).not.toBe('true');
  });
});
