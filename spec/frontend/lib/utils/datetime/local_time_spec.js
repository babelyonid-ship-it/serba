import timezoneMock from 'timezone-mock';
import { localeDateFormat } from '~/lib/utils/datetime/locale_dateformat';
import { formatLocalTime } from '~/lib/utils/datetime/local_time';

describe('~/lib/utils/datetime/local_time', () => {
  afterEach(() => {
    delete window.gon.time_display_format;
    localeDateFormat.reset();
  });

  it.each`
    timeDisplayFormat | input                    | expected
    ${1}              | ${'2026-11-28T15:30:00'} | ${'3:30 PM'}
    ${2}              | ${'2026-11-28T15:30:00'} | ${'15:30'}
    ${0}              | ${'2026-11-28T15:30:00'} | ${'3:30 PM'}
  `(
    'formats the local time in the $timeDisplayFormat time format preference',
    ({ timeDisplayFormat, input, expected }) => {
      window.gon.time_display_format = timeDisplayFormat;
      localeDateFormat.reset();

      expect(formatLocalTime(input)).toBe(expected);
    },
  );

  it('returns null for missing input', () => {
    expect(formatLocalTime(undefined)).toBeNull();
    expect(formatLocalTime(null)).toBeNull();
    expect(formatLocalTime('')).toBeNull();
  });

  it('ignores the fallback for an explicit null', () => {
    expect(formatLocalTime(null, '3:30 PM')).toBeNull();
  });

  it('returns null for malformed input', () => {
    expect(formatLocalTime('not-a-date')).toBeNull();
  });

  // Jest pins TZ=GMT, and GMT has no DST transitions, so the spring-forward gap
  // is only reproducible with timezone-mock. `mockReturnValue` keeps the mocked
  // Date away from Intl; the spy records the Date handed to the formatter, and
  // moment-parsing would report 03, the hour-minute construction must report 02.
  it('keeps wall-clock hours that fall in the DST spring-forward gap', () => {
    timezoneMock.register('US/Eastern');
    const formatSpy = jest.spyOn(localeDateFormat.asTime, 'format').mockReturnValue('');

    try {
      // 2:30 AM does not exist on 2026-03-08 in America/New_York
      formatLocalTime('2026-03-08T02:30:00');

      const [[date]] = formatSpy.mock.calls;
      expect([date.getHours(), date.getMinutes()]).toEqual([2, 30]);
    } finally {
      timezoneMock.unregister();
    }
  });
});
