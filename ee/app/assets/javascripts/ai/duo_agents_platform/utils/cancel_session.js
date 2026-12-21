import { createAlert } from '~/alert';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { s__ } from '~/locale';
import { cancelWorkflow } from 'ee/rest_api';

/**
 * Cancels a Duo Agent Platform session and reports the outcome.
 *
 * Every place that cancels a session shows the same alerts, so they live here.
 * Resolves to `true` when the session was canceled and `false` when the request
 * failed, so callers only handle their own follow-up, such as refetching a query.
 *
 * Pass `showAlert`, which takes the `createAlert` options, to show the alerts elsewhere.
 * Pass `onError` to show the failure message yourself, for example inside the session view.
 */
export const cancelSession = async (workflowId, { onError, showAlert = createAlert } = {}) => {
  try {
    await cancelWorkflow(workflowId);

    showAlert({
      message: s__('DuoAgentsPlatform|Session has been canceled successfully.'),
      variant: 'success',
    });

    return true;
  } catch (error) {
    const message =
      error.response?.data?.message ||
      s__('DuoAgentsPlatform|Failed to cancel session. Please try again.');

    if (onError) {
      Sentry.captureException(error);
      onError(message);
      return false;
    }

    showAlert({
      message,
      captureError: true,
      error,
      variant: 'danger',
    });

    return false;
  }
};
