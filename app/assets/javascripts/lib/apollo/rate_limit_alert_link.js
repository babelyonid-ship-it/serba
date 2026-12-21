import { Observable } from '@apollo/client/core';
import { onError } from '@apollo/client/link/error';
import { HTTP_STATUS_TOO_MANY_REQUESTS } from '@gitlab/frontend-utils';
import { s__ } from '~/locale';
import { createAlert } from '~/alert';
import { helpPagePath } from '~/helpers/help_page_helper';
import { isLoggedIn } from '~/lib/utils/common_utils';
import { newUserSessionPath } from '~/lib/utils/path_helpers/routes';

export const SKIP_RATE_LIMIT_ALERT = 'skipRateLimitAlert';

const THROTTLE_MS = 30000;
let lastAlertTimestamp = 0;

export const resetRateLimitState = () => {
  lastAlertTimestamp = 0;
};

function getRateLimitAlert() {
  if (isLoggedIn()) {
    return {
      message: s__(
        'RateLimits|Rate limit reached. Some content on this page might be missing. Refresh the page later to load it. %{linkStart}Learn more about rate limits%{linkEnd}.',
      ),
      messageLinks: {
        link: helpPagePath('rate_limits/_index'),
      },
    };
  }

  return {
    message: s__(
      'RateLimits|Rate limit reached. Some content on this page might be missing. Refresh the page later to load it. %{signInLinkStart}Sign in%{signInLinkEnd} for higher limits. %{learnMoreLinkStart}Learn more about rate limits%{learnMoreLinkEnd}.',
    ),
    messageLinks: {
      signInLink: newUserSessionPath({ redirect_to_referer: 'yes', organizationPath: null }),
      learnMoreLink: helpPagePath('rate_limits/_index'),
    },
  };
}

// A 429 the link should handle: the operation did not opt out with SKIP_RATE_LIMIT_ALERT.
const isHandledRateLimitError = ({ networkError, operation }) =>
  networkError?.statusCode === HTTP_STATUS_TOO_MANY_REQUESTS &&
  !operation.getContext()[SKIP_RATE_LIMIT_ALERT];

// True when no rate limit alert was shown in the last THROTTLE_MS.
const isOutsideThrottleWindow = (now) => now - lastAlertTimestamp >= THROTTLE_MS;

const isMutation = (operation) =>
  operation.query.definitions.some((definition) => definition.operation === 'mutation');

// Resolves the operation with empty data, so components do not show their own errors.
const emptyResult = () =>
  new Observable((observer) => {
    observer.next({ data: {} });
    observer.complete();
  });

// Fails the operation with a rate limit message. Used for mutations, so the component
// keeps the user's input and shows why the save did not work.
const rateLimitError = () =>
  new Observable((observer) => {
    observer.error(new Error(s__('RateLimits|Rate limit reached. Try again later.')));
  });

// Returns an Apollo link. On a 429 it shows a throttled rate limit alert. Queries
// resolve with empty data, and mutations fail with a rate limit error.
// Other errors pass through unchanged.
export const getRateLimitLink = () =>
  onError(({ networkError, operation }) => {
    if (isHandledRateLimitError({ networkError, operation })) {
      const now = Date.now();

      if (isOutsideThrottleWindow(now)) {
        lastAlertTimestamp = now;
        createAlert({
          ...getRateLimitAlert(),
          containerSelector: '.js-rate-limit-alert-container',
        });
      }

      return isMutation(operation) ? rateLimitError() : emptyResult();
    }

    // Returning undefined lets the original error reach the component.
    return undefined;
  });
