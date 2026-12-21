import { createAlert } from '~/alert';
import { initCreditsDashboard } from 'ee/usage_quotas/init_credits_dashboard';

const mockImportError = new Error('Failed to fetch dynamically imported module');

jest.mock('~/alert');
jest.mock('ee/usage_quotas/wallet_agnostic_credits_dashboard/index', () => {
  throw mockImportError;
});
jest.mock('ee/usage_quotas/usage_billing/index', () => {
  throw mockImportError;
});

describe('initCreditsDashboard when a dashboard chunk fails to load', () => {
  describe.each(['true', 'false'])('when isFree is %s', (isFree) => {
    let el;

    beforeEach(() => {
      el = document.createElement('div');
      el.dataset.isFree = isFree;
    });

    it('shows an alert', async () => {
      await expect(initCreditsDashboard(el)).resolves.toBeNull();

      expect(createAlert).toHaveBeenCalledWith({
        message: 'An error occurred while loading a section of this page.',
        captureError: true,
        error: mockImportError,
      });
    });
  });
});
