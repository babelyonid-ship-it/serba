import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { createAlert as monolithCreateAlert } from '~/alert';
import { createAlert, reportError } from 'ee/security_orchestration/services';

jest.mock('~/sentry/sentry_browser_wrapper');

describe('security_orchestration services', () => {
  describe('reportError', () => {
    it('sends the same error object to Sentry once', () => {
      const error = new Error('request failed');

      reportError(error);

      expect(Sentry.captureException).toHaveBeenCalledTimes(1);
      expect(Sentry.captureException).toHaveBeenCalledWith(error);
    });
  });

  describe('createAlert', () => {
    it('is the createAlert from ~/alert, so callers keep the alert they can dismiss', () => {
      expect(createAlert).toBe(monolithCreateAlert);
    });
  });
});
