import { pinia } from '~/pinia/instance';
import { setupNotesState } from '~/mr_notes/init_mr_notes';
import { useMrNotes } from '~/mr_notes/store/legacy_mr_notes';
import { useNotes } from '~/notes/store/legacy_notes';
import { useDiscussions } from '~/notes/store/discussions';
import { useBatchComments } from '~/batch_comments/store';
import { useDiffsList } from '~/rapid_diffs/stores/diffs_list';
import { useDiffsView } from '~/rapid_diffs/stores/diffs_view';
import { createMergeRequestRapidDiffsApp } from 'ee/rapid_diffs/merge_request_app';
import { screen, waitForAssertion } from 'ee_jest/integration/helpers/test_helpers';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import restMergeRequestDiscussionsVariants from 'ee_jest/integration/merge_request_notes/fixture_variants/rest_merge_request_discussions';
import { installRapidDiffsStreamHandlers } from './handlers';
import { diffFilesMetadata, mergeRequestDiffsPage } from './rest_endpoints';

const PAGE_TESTID = 'merge-request-diffs-page';

// A window defines each custom element once, but every app defines its own, bound to itself.
// Each element forwards to the current app's definition. Elements already in the document when
// an app defines one are connected to it then, as a browser upgrades them on definition.
let currentDefinitions = new Map();

const defineCustomElementsPerApp = () => {
  currentDefinitions = new Map();
  const { define } = window.customElements;
  jest.spyOn(window.customElements, 'define').mockImplementation((name, constructor) => {
    currentDefinitions.set(name, constructor);
    if (!window.customElements.get(name)) {
      define.call(
        window.customElements,
        name,
        class extends constructor {
          connectedCallback() {
            currentDefinitions.get(name)?.prototype.connectedCallback?.call(this);
          }
        },
      );
      return;
    }
    document.querySelectorAll(name).forEach((element) => {
      constructor.prototype.connectedCallback?.call(element);
    });
  });
};

const renderPage = () => {
  screen.queryByTestId(PAGE_TESTID)?.remove();

  const page = document.createElement('div');
  page.dataset.testid = PAGE_TESTID;
  page.innerHTML = new DOMParser().parseFromString(
    mergeRequestDiffsPage,
    'text/html',
  ).body.innerHTML;
  document.body.appendChild(page);
};

// Mirrors `initMrNotes` in app/assets/javascripts/mr_notes/init_mr_notes.js and the diffs tab in
// app/assets/javascripts/merge_request_tabs.js, fed the merge request diffs page.
export async function mountMergeRequestRapidDiffsApp() {
  [useNotes, useDiscussions, useMrNotes, useBatchComments, useDiffsList, useDiffsView].forEach(
    (store) => store(pinia).$reset(),
  );
  // The merge request notes domain serves the discussions endpoint; this merge request has none.
  setQueryVariant(restMergeRequestDiscussionsVariants).empty();
  installRapidDiffsStreamHandlers();
  defineCustomElementsPerApp();
  renderPage();
  setupNotesState(document.getElementById('js-vue-mr-discussions').dataset);

  const app = createMergeRequestRapidDiffsApp();
  await app.init();
  await waitForAssertion(() =>
    expect(Object.keys(useDiffsList(pinia).loadedFiles)).toHaveLength(
      diffFilesMetadata.diff_files.length,
    ),
  );

  return app;
}

export const findDiffFiles = () => Array.from(document.querySelectorAll('diff-file'));

export const findDiffFile = (path) =>
  findDiffFiles().find((file) => file.data.newPath === path) ?? null;
