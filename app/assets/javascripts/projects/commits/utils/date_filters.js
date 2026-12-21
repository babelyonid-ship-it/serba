import {
  DATE_ONLY_REGEX,
  nSecondsBefore,
  newDate,
  toISODateFormat,
} from '~/lib/utils/datetime_utility';

// newDate rolls impossible dates such as 2025-13-45 over, so reject anything that
// does not round-trip and let the API report it.
export const parseFilterDate = (value) => {
  if (!DATE_ONLY_REGEX.test(value ?? '')) return null;
  const date = newDate(value);
  return toISODateFormat(date) === value ? date : null;
};

// The API bound is inclusive, so stop one second before the next local midnight.
// Build that midnight from its parts: where DST starts at midnight, the day starts at
// 01:00, and adding a day to it would keep that hour.
export const endOfLocalDay = (date) =>
  nSecondsBefore(new Date(date.getFullYear(), date.getMonth(), date.getDate() + 1), 1);

// The API reads a bare date as midnight in the server's time zone, so send the local
// day bounds that the list groups by. Both dates are inclusive, so the same day on
// both is a valid one-day range.
export const toCommitDateRange = (after, before) => {
  const afterDate = parseFilterDate(after);
  const beforeDate = parseFilterDate(before);

  return {
    committedAfter: afterDate?.toISOString() ?? after,
    committedBefore: beforeDate ? endOfLocalDay(beforeDate).toISOString() : before,
    isReversed: Boolean(afterDate && beforeDate && afterDate > beforeDate),
  };
};
