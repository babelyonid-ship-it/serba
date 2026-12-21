import timezoneMock from 'timezone-mock';
import {
  endOfLocalDay,
  parseFilterDate,
  toCommitDateRange,
} from '~/projects/commits/utils/date_filters';

describe('commit list date filters', () => {
  describe('parseFilterDate', () => {
    it('returns local midnight for a valid date', () => {
      expect(parseFilterDate('2025-06-01').toISOString()).toBe('2025-06-01T00:00:00.000Z');
    });

    it.each`
      description              | value
      ${'null'}                | ${null}
      ${'undefined'}           | ${undefined}
      ${'an empty string'}     | ${''}
      ${'a rolled-over day'}   | ${'2025-02-30'}
      ${'a rolled-over month'} | ${'2025-13-45'}
      ${'a missing day'}       | ${'2025-06'}
      ${'a missing month'}     | ${'2025--01'}
      ${'a year below 1000'}   | ${'0001-01-01'}
      ${'a non-date'}          | ${'1'}
    `('returns null for $description', ({ value }) => {
      expect(parseFilterDate(value)).toBeNull();
    });
  });

  describe('toCommitDateRange', () => {
    it.each`
      description                       | after           | before          | expected
      ${'after is later than before'}   | ${'2025-06-30'} | ${'2025-06-01'} | ${true}
      ${'after is earlier than before'} | ${'2025-06-01'} | ${'2025-06-30'} | ${false}
      ${'both are the same day'}        | ${'2025-06-01'} | ${'2025-06-01'} | ${false}
      ${'after is missing'}             | ${null}         | ${'2025-06-01'} | ${false}
      ${'before is missing'}            | ${'2025-06-30'} | ${null}         | ${false}
      ${'after is malformed'}           | ${'2025-02-30'} | ${'2025-01-01'} | ${false}
    `('marks the range reversed: $expected ($description)', ({ after, before, expected }) => {
      expect(toCommitDateRange(after, before).isReversed).toBe(expected);
    });

    it('sends missing and malformed dates to the API unchanged', () => {
      expect(toCommitDateRange(null, '1')).toEqual({
        committedAfter: null,
        committedBefore: '1',
        isReversed: false,
      });
    });
  });

  describe('local day bounds', () => {
    afterEach(() => {
      timezoneMock.unregister();
    });

    it.each`
      timezone                | day             | start                         | end
      ${'UTC'}                | ${'2025-06-30'} | ${'2025-06-30T00:00:00.000Z'} | ${'2025-06-30T23:59:59.000Z'}
      ${'US/Pacific'}         | ${'2025-06-30'} | ${'2025-06-30T07:00:00.000Z'} | ${'2025-07-01T06:59:59.000Z'}
      ${'US/Pacific'}         | ${'2025-03-09'} | ${'2025-03-09T08:00:00.000Z'} | ${'2025-03-10T06:59:59.000Z'}
      ${'US/Pacific'}         | ${'2025-11-02'} | ${'2025-11-02T07:00:00.000Z'} | ${'2025-11-03T07:59:59.000Z'}
      ${'Australia/Adelaide'} | ${'2025-06-30'} | ${'2025-06-29T14:30:00.000Z'} | ${'2025-06-30T14:29:59.000Z'}
    `('covers the whole of $day in $timezone', ({ timezone, day, start, end }) => {
      timezoneMock.register(timezone);

      expect(toCommitDateRange(day, day)).toMatchObject({
        committedAfter: start,
        committedBefore: end,
      });
    });

    describe('when daylight saving time starts at midnight', () => {
      beforeEach(() => {
        timezoneMock.register('Brazil/East');
      });

      // Browsers move the missing midnight to 01:00. timezone-mock does not, so start there.
      it('ends on the chosen day', () => {
        expect(endOfLocalDay(new Date(2018, 10, 4, 1)).toISOString()).toBe(
          '2018-11-05T01:59:59.000Z',
        );
      });
    });
  });
});
