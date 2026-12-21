import { http, HttpResponse } from 'msw';
import diffsStream from 'test_fixtures/rapid_diffs/integration/diffs_stream.html';
import {
  captureMissingOperation,
  captureRequest,
} from 'ee_jest/integration/core/operation_helpers';
import { recordedDataset } from 'ee_jest/integration/helpers/test_helpers';
import { server } from '../server';
import { mergeRequestDiffsPage } from './rest_endpoints';

// REST endpoints answer JSON only; the diffs stream is server-rendered HTML. Only the stream
// after the page's files is recorded, so any other stream request is a missing operation.
const { diffs_stream_url: diffsStreamUrl } = JSON.parse(
  recordedDataset(mergeRequestDiffsPage, '[data-rapid-diffs]').appData,
);
const STREAM_OFFSET = new URL(diffsStreamUrl, window.location.origin).searchParams.get('offset');

export const installRapidDiffsStreamHandlers = () => {
  server.use(
    http.get(/\/-\/merge_requests\/\d+\/diffs_stream$/, ({ request }) => {
      const { pathname, search, searchParams } = new URL(request.url);
      if (searchParams.get('offset') !== STREAM_OFFSET) {
        captureMissingOperation(`GET ${pathname}${search}`);
        return new HttpResponse(null, { status: 400 });
      }
      captureRequest('mergeRequestDiffsStream', request);
      return new HttpResponse(diffsStream, { headers: { 'Content-Type': 'text/html' } });
    }),
  );
};
