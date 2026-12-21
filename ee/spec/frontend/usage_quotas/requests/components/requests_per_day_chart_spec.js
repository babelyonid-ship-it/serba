import { GlCard } from '@gitlab/ui';
import { GlStackedColumnChart } from '@gitlab/ui/src/charts';
import {
  GL_COLOR_DATA_BLUE_500,
  GL_COLOR_DATA_ORANGE_500,
} from '@gitlab/ui/src/tokens/build/js/tokens';
import { useFakeDate } from 'helpers/fake_date';
import { getInstanceSlots, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { getSlotText } from 'ee_jest/usage_quotas/usage_billing/components/__helpers__/get_slot_text';
import RequestsPerDayChart from 'ee/usage_quotas/requests/components/requests_per_day_chart.vue';

describe('RequestsPerDayChart', () => {
  useFakeDate(2026, 11, 2, 12);

  let wrapper;

  const days = [
    { date: '2026-11-19', requestCount: 2950000, wouldBlockCount: 0 },
    { date: '2026-11-22', requestCount: 3600000, wouldBlockCount: 241000 },
    { date: '2026-12-02', requestCount: 1600000, wouldBlockCount: 0 },
  ];

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(RequestsPerDayChart, {
      propsData: { days, ...props },
      stubs: { GlCard },
    });
  };

  const findChart = () => wrapper.findComponent(GlStackedColumnChart);
  const barData = (name) =>
    findChart()
      .props('bars')
      .find((bar) => bar.name === name).data;

  describe('when loaded', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows the title and what the bars stand for', () => {
      expect(wrapper.find('h3').text()).toBe('Requests per day');
      expect(wrapper.findByTestId('requests-per-day-subtitle').text()).toBe(
        "Requests within the limit, and those the limit would block once it's enforced.",
      );
    });

    it('shows all 14 days, also the ones without data', () => {
      expect(findChart().props('groupBy')).toHaveLength(14);
      expect(findChart().props('groupBy')[0]).toBe('2026-11-19');
      expect(findChart().props('groupBy')[13]).toBe('2026-12-02');
    });

    it('shows the requests within the limit and those that would be blocked', () => {
      expect(barData('Within the limit')).toContainEqual(['2026-11-22', 3359000]);
      expect(barData('Would be blocked')).toContainEqual(['2026-11-22', 241000]);
    });

    it('stacks both series into one bar per day', () => {
      const [withinLimit, wouldBlock] = findChart().props('bars');

      expect(withinLimit.stack).toBe(wouldBlock.stack);
    });

    it('leaves a day without data empty', () => {
      expect(barData('Within the limit')).toContainEqual(['2026-11-20', null]);
      expect(barData('Would be blocked')).toContainEqual(['2026-11-20', null]);
    });

    it('names the chart for screen readers', () => {
      expect(findChart().attributes('accessible-title')).toBe('Requests per day');
    });

    it('names the axes, with the days in UTC', () => {
      expect(findChart().props()).toMatchObject({
        xAxisTitle: 'Day (UTC)',
        yAxisTitle: 'Requests',
      });
    });

    it('labels the days on the axis and in the tooltip as short dates', () => {
      const slots = getInstanceSlots(findChart().vm);

      expect(findChart().props('option').xAxis.axisLabel.formatter('2026-11-22')).toBe('Nov 22');
      expect(getSlotText(slots['tooltip-title']({ params: { value: '2026-11-22' } }))).toBe(
        'Nov 22',
      );
    });

    it.each`
      value      | text
      ${3359000} | ${'3.4M'}
      ${0}       | ${'0'}
      ${null}    | ${'—'}
    `('shows $value as $text in the tooltip', ({ value, text }) => {
      const slots = getInstanceSlots(findChart().vm);

      expect(getSlotText(slots['tooltip-value']({ value: ['2026-11-22', value] }))).toBe(text);
    });

    it('uses the data visualization colors', () => {
      expect(findChart().props('customPalette')).toEqual([
        GL_COLOR_DATA_BLUE_500,
        GL_COLOR_DATA_ORANGE_500,
      ]);
    });
  });

  describe('when the usage fails to load', () => {
    beforeEach(() => {
      createComponent({ error: true, days: [] });
    });

    it('shows the title, and the error instead of the chart', () => {
      expect(wrapper.find('h3').text()).toBe('Requests per day');
      expect(wrapper.findByTestId('requests-per-day-error').text()).toBe(
        'Requests per day could not be loaded. Refresh the page to try again.',
      );
      expect(findChart().exists()).toBe(false);
    });
  });

  describe('while loading', () => {
    beforeEach(() => {
      createComponent({ loading: true, days: [] });
    });

    it('shows a spinner instead of the chart', () => {
      expect(wrapper.findByTestId('requests-per-day-loading').exists()).toBe(true);
      expect(wrapper.findByTestId('requests-per-day-chart').attributes('aria-busy')).toBe('true');
      expect(findChart().exists()).toBe(false);
    });
  });
});
