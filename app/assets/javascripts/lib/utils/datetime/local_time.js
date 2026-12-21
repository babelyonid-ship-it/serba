import { localeDateFormat } from './locale_dateformat';

/**
 * @param {String|null|undefined} iso8601 The user's local time without an offset.
 * @param {String|null} [fallback] Display string from older API responses.
 * @returns {String|null} The formatted local time, or null if unavailable.
 */
export const formatLocalTime = (iso8601, fallback = null) => {
  if (iso8601 === undefined) return fallback;
  if (!iso8601) return null;

  // Build the Date from hour and minute only: dates in the DST spring-forward
  // gap (e.g. 2:30 AM in America/New_York) shift when parsed as local time.
  const match = /^\d{4}-\d{2}-\d{2}T(\d{2}):(\d{2})/.exec(iso8601);
  if (!match) return null;

  return localeDateFormat.asTime.format(new Date(2000, 0, 1, Number(match[1]), Number(match[2])));
};
