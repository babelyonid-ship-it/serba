import {
  formatTooltipValue,
  tooltipRows,
  tooltipTotal,
  withSeriesColors,
} from '~/explore/analytics_dashboards/components/visualizations/styled_chart_tooltip';
import { createStyler } from '~/explore/analytics_dashboards/components/visualizations/chart_styles';

describe('styled chart tooltip', () => {
  const modern = createStyler('modern');

  const entry = (seriesName, seriesIndex, value) => ({
    seriesName,
    seriesIndex,
    value,
    color: 'gradient',
    borderColor: 'surface',
  });

  describe('withSeriesColors', () => {
    it('colors each entry by its series and unwraps line tuples', () => {
      const { seriesData } = withSeriesColors(
        { seriesData: [entry('Chat', 1, ['Mon', 3])] },
        modern,
      );

      expect(seriesData).toEqual([
        expect.objectContaining({
          value: 3,
          color: modern.color(1),
          borderColor: modern.color(1),
        }),
      ]);
    });

    it('passes empty params through', () => {
      expect(withSeriesColors(null, modern)).toBeNull();
    });
  });

  describe('tooltipRows', () => {
    it('lists a stack largest first, with gaps last and no value', () => {
      const rows = tooltipRows(
        {
          seriesData: [
            { ...entry('Chat', 0, 4), stack: 'total' },
            { ...entry('Review', 1, '-'), stack: 'total' },
            { ...entry('Other', 2, 5), stack: 'total' },
          ],
        },
        modern,
      );

      expect([...rows.keys()]).toEqual(['Other', 'Chat', 'Review']);
      expect(rows.get('Review')).toEqual({ color: modern.color(1), value: null });
    });

    it('keeps number-like series names in stack order, with gaps last', () => {
      const rows = tooltipRows(
        {
          seriesData: [
            { ...entry('main', 0, 2), stack: 'total' },
            { ...entry('7', 1, '-'), stack: 'total' },
            { ...entry('2024', 2, 9), stack: 'total' },
          ],
        },
        modern,
      );

      expect([...rows.keys()]).toEqual(['2024', 'main', '7']);
    });

    it('treats a gap in a line tuple as a gap', () => {
      const rows = tooltipRows({ seriesData: [entry('Chat', 0, ['Mon', '-'])] }, modern);

      expect(rows).toEqual(new Map([['Chat', { color: modern.color(0), value: null }]]));
    });
  });

  describe('tooltipTotal', () => {
    it.each`
      values                      | total
      ${[4, 5, 0]}                | ${9}
      ${[4, '-', 0]}              | ${4}
      ${[['Mon', 2], ['Mon', 3]]} | ${5}
      ${[4, '-']}                 | ${null}
      ${[4]}                      | ${null}
    `('is $total for $values', ({ values, total }) => {
      const seriesData = values.map((value, index) => entry(`S${index}`, index, value));

      expect(tooltipTotal({ seriesData })).toBe(total);
    });
  });

  describe('formatTooltipValue', () => {
    it.each`
      value   | text
      ${1234} | ${'1,234'}
      ${0}    | ${'0'}
      ${null} | ${'No data'}
    `('shows $value as $text', ({ value, text }) => {
      expect(formatTooltipValue(value)).toBe(text);
    });
  });
});
