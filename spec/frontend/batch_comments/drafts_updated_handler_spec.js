import { createDraftsUpdatedHandler } from '~/batch_comments/drafts_updated_handler';
import * as Sentry from '~/sentry/sentry_browser_wrapper';

jest.mock('~/sentry/sentry_browser_wrapper');

const WAIT = 100;

describe('createDraftsUpdatedHandler', () => {
  let batchComments;
  let receive;

  beforeAll(() => {
    global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = WAIT;
  });

  afterAll(() => {
    global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = undefined;
  });

  beforeEach(() => {
    batchComments = {
      drafts: [],
      refreshDrafts: jest.fn().mockResolvedValue(),
      removeDrafts: jest.fn().mockResolvedValue(),
    };
    receive = createDraftsUpdatedHandler(batchComments, WAIT);
  });

  it('fetches the changed drafts once, after the wait', () => {
    receive({ action: 'created', draft_ids: [1] });
    receive({ action: 'updated', draft_ids: [2] });

    expect(batchComments.refreshDrafts).not.toHaveBeenCalled();

    jest.advanceTimersByTime(WAIT);

    expect(batchComments.refreshDrafts).toHaveBeenCalledTimes(1);
    expect(batchComments.refreshDrafts).toHaveBeenCalledWith([1, 2]);
  });

  it('skips drafts this page created itself', () => {
    batchComments.drafts = [{ id: 1 }];

    receive({ action: 'created', draft_ids: [1] });
    jest.advanceTimersByTime(WAIT);

    expect(batchComments.refreshDrafts).not.toHaveBeenCalled();
  });

  it('fetches updated drafts the page already holds', () => {
    batchComments.drafts = [{ id: 1 }];

    receive({ action: 'created', draft_ids: [1] });
    receive({ action: 'updated', draft_ids: [1] });
    jest.advanceTimersByTime(WAIT);

    expect(batchComments.refreshDrafts).toHaveBeenCalledWith([1]);
  });

  it.each(['deleted', 'published'])('removes %s drafts without a request', (action) => {
    receive({ action: 'created', draft_ids: [1, 2] });
    receive({ action, draft_ids: [1] });
    jest.advanceTimersByTime(WAIT);

    expect(batchComments.removeDrafts).toHaveBeenCalledWith([1]);
    expect(batchComments.refreshDrafts).toHaveBeenCalledWith([2]);
  });

  it('reports a failed refresh', async () => {
    const error = new Error('failed');
    batchComments.refreshDrafts.mockRejectedValue(error);

    receive({ action: 'updated', draft_ids: [1] });
    jest.advanceTimersByTime(WAIT);
    await Promise.resolve();

    expect(Sentry.captureException).toHaveBeenCalledWith(error);
  });
});
