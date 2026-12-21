import * as Sentry from '~/sentry/sentry_browser_wrapper';

export { createAlert } from '~/alert';

export const reportError = (error) => Sentry.captureException(error);
