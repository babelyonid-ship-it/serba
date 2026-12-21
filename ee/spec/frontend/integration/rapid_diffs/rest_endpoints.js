import mergeRequestDiffsPage from 'test_fixtures/rapid_diffs/integration/merge_request_diffs_page.html';
import diffFilesMetadata from 'test_fixtures/rapid_diffs/integration/diff_files_metadata.json';
import drafts from 'test_fixtures/rapid_diffs/integration/drafts.json';

export { diffFilesMetadata, mergeRequestDiffsPage };

export const rapidDiffsRestEndpoints = [
  {
    name: 'mergeRequestDiffFilesMetadata',
    method: 'get',
    path: /\/-\/merge_requests\/\d+\/diff_files_metadata$/,
    response: diffFilesMetadata,
  },
  {
    name: 'mergeRequestDrafts',
    method: 'get',
    path: /\/-\/merge_requests\/\d+\/drafts$/,
    response: drafts,
  },
];
