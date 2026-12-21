import { highlight } from './highlight_utils';

/**
 * A webworker for highlighting large amounts of content with Highlight.js
 */
self.addEventListener(
  'message',
  async ({ data: { requestId, fileType, content, language, bidiTooltip } }) => {
    const chunks = await highlight(fileType, content, language, bidiTooltip);
    self.postMessage({ requestId, chunks });
  },
);
