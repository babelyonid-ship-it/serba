// Waits before each automatic retry. Their count is the number of retries.
export const QUERY_RETRY_DELAYS_MS = [1000, 3000];

// A failed request (no response, or a 5xx) can succeed on a retry. A GraphQL error or a
// 4xx comes from the request itself and would fail the same way again.
export const isRetryableQueryError = (error) => {
  const networkError = error?.networkError;
  if (!networkError) return false;

  const { statusCode } = networkError;
  return statusCode === undefined || statusCode >= 500;
};

/**
 * Calls `refetch` after the delay for retry number `retryCount` (0-based), when `error` can
 * be retried and retries remain.
 *
 * @returns {?number} The timeout ID, or `null` when no retry is scheduled.
 */
export const scheduleQueryRetry = ({ error, retryCount, refetch }) => {
  const delay = QUERY_RETRY_DELAYS_MS[retryCount];
  if (delay === undefined || !isRetryableQueryError(error)) return null;

  return setTimeout(refetch, delay);
};
