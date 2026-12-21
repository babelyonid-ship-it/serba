import { cancelSession } from 'ee/ai/duo_agents_platform/utils/cancel_session';
import { cancelWorkflow } from 'ee/rest_api';
import { createAlert } from '~/alert';
import * as Sentry from '~/sentry/sentry_browser_wrapper';

jest.mock('ee/rest_api');
jest.mock('~/alert');
jest.mock('~/sentry/sentry_browser_wrapper');

describe('cancelSession', () => {
  const workflowId = '42';

  describe('when the request succeeds', () => {
    beforeEach(() => {
      cancelWorkflow.mockResolvedValue({});
    });

    it('cancels the workflow and resolves to true', async () => {
      await expect(cancelSession(workflowId)).resolves.toBe(true);

      expect(cancelWorkflow).toHaveBeenCalledWith(workflowId);
    });

    it('shows a success alert', async () => {
      await cancelSession(workflowId);

      expect(createAlert).toHaveBeenCalledWith({
        message: 'Session has been canceled successfully.',
        variant: 'success',
      });
    });
  });

  describe('when the request fails', () => {
    it('resolves to false and shows the message from the response', async () => {
      const error = {
        response: { status: 422, data: { message: 'Session is already finished' } },
      };
      cancelWorkflow.mockRejectedValue(error);

      await expect(cancelSession(workflowId)).resolves.toBe(false);

      expect(createAlert).toHaveBeenCalledWith({
        message: 'Session is already finished',
        captureError: true,
        error,
        variant: 'danger',
      });
    });

    describe('when the response has none', () => {
      let error;

      beforeEach(() => {
        error = new Error('Network error');
        cancelWorkflow.mockRejectedValue(error);
      });

      it('falls back to a generic message', async () => {
        await expect(cancelSession(workflowId)).resolves.toBe(false);

        expect(createAlert).toHaveBeenCalledWith({
          message: 'Failed to cancel session. Please try again.',
          captureError: true,
          error,
          variant: 'danger',
        });
      });
    });

    describe('with an onError callback', () => {
      const onError = jest.fn();
      const error = {
        response: { status: 422, data: { message: 'Session is already finished' } },
      };

      let result;

      beforeEach(async () => {
        cancelWorkflow.mockRejectedValue(error);
        result = await cancelSession(workflowId, { onError });
      });

      it('resolves to false and passes the message to the callback', () => {
        expect(result).toBe(false);
        expect(onError).toHaveBeenCalledWith('Session is already finished');
      });

      it('reports the error without a page-level alert', () => {
        expect(Sentry.captureException).toHaveBeenCalledWith(error);
        expect(createAlert).not.toHaveBeenCalled();
      });
    });
  });

  describe('with a showAlert callback', () => {
    const showAlert = jest.fn();

    beforeEach(async () => {
      cancelWorkflow.mockResolvedValue({});
      await cancelSession(workflowId, { showAlert });
    });

    it('shows the alert with the callback instead of createAlert', () => {
      expect(showAlert).toHaveBeenCalledWith({
        message: 'Session has been canceled successfully.',
        variant: 'success',
      });
      expect(createAlert).not.toHaveBeenCalled();
    });
  });
});
