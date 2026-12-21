import { formatNumber, sprintf } from '~/locale';
import * as Sentry from '~/sentry/sentry_browser_wrapper';

const SHORT_FINGERPRINT_LENGTH = 16;

export const shortFingerprint = (fingerprint) =>
  (fingerprint ?? '').slice(-SHORT_FINGERPRINT_LENGTH);

export const retryAfter = (error) =>
  error?.graphQLErrors?.find(({ extensions }) => extensions?.retry_after != null)?.extensions
    .retry_after ?? null;

export const reportError = (error) => {
  if (retryAfter(error) == null) Sentry.captureException(error);
};

export const retryErrorMessage = (error, genericMessage, retryMessageFor) => {
  const seconds = retryAfter(error);

  return seconds == null
    ? genericMessage
    : sprintf(retryMessageFor(seconds), { seconds: formatNumber(seconds) });
};
