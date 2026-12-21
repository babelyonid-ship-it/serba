import { highlight } from '~/highlight_js/workers/highlight_utils';
import HighlightWorker from '~/highlight_js/workers/highlight_worker';
import waitForPromises from 'helpers/wait_for_promises';

jest.mock('~/highlight_js/workers/highlight_utils');

describe('highlight worker', () => {
  let worker;

  beforeEach(() => {
    worker = new HighlightWorker();
  });

  afterEach(() => {
    worker.terminate();
  });

  describe('when requests finish out of order', () => {
    const replies = [];
    const oldChunks = [{ totalLines: 1, highlightedContent: 'old file' }];
    const newChunks = [{ totalLines: 1, highlightedContent: 'new file' }];

    beforeEach(async () => {
      replies.length = 0;
      worker.addEventListener('message', ({ data }) => replies.push(data));
      let resolveOldHighlight;
      highlight
        .mockReturnValueOnce(
          new Promise((resolve) => {
            resolveOldHighlight = resolve;
          }),
        )
        .mockResolvedValueOnce(newChunks);

      worker.postMessage({
        requestId: 'old-visit',
        fileType: 'text',
        content: 'old file',
        language: 'javascript',
      });
      worker.postMessage({
        requestId: 'new-visit',
        fileType: 'text',
        content: 'new file',
        language: 'javascript',
      });
      await waitForPromises();
      resolveOldHighlight(oldChunks);
      await waitForPromises();
    });

    it('returns the request ID with its chunks', () => {
      expect(replies).toEqual([
        { requestId: 'new-visit', chunks: newChunks },
        { requestId: 'old-visit', chunks: oldChunks },
      ]);
    });
  });

  it('passes the BiDi tooltip to highlight', async () => {
    highlight.mockResolvedValueOnce([]);

    worker.postMessage({
      requestId: 'visit',
      fileType: 'text',
      content: 'file',
      language: 'javascript',
      bidiTooltip: 'Translated tooltip',
    });
    await waitForPromises();

    expect(highlight).toHaveBeenCalledWith('text', 'file', 'javascript', 'Translated tooltip');
  });
});
