import MockAdapter from 'axios-mock-adapter';
import { createTestingPinia } from '@pinia/testing';
import { nextTick } from 'vue';
import { HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import { createMergeRequestRapidDiffsApp } from '~/rapid_diffs/merge_request_app';
import { RapidDiffsFacade } from '~/rapid_diffs/app';
import { setHTMLFixture } from 'helpers/fixtures';
import waitForPromises from 'helpers/wait_for_promises';
import axios from '~/lib/utils/axios_utils';
import { useDiffsView } from '~/rapid_diffs/stores/diffs_view';
import { initFileBrowser } from '~/rapid_diffs/app/file_browser';
import { useDiffsList } from '~/rapid_diffs/stores/diffs_list';
import { useCodeReview } from '~/diffs/stores/code_review';
import { useLegacyDiffs } from '~/diffs/stores/legacy_diffs';
import { useMergeRequestDiscussions } from '~/merge_request/stores/merge_request_discussions';
import { useMergeRequestVersions } from '~/merge_request/stores/merge_request_versions';
import { useDiscussions } from '~/notes/store/discussions';
import { DiffFile } from '~/rapid_diffs/web_components/diff_file';
import { EXPAND_FILE } from '~/rapid_diffs/adapter_events';
import { settledScroll } from '~/rapid_diffs/utils/settled_scroll_into_view';
import { scrollPastCoveringElements } from '~/lib/utils/sticky';
import { initCompareVersions } from '~/rapid_diffs/app/init_compare_versions';
import { initNewDiscussionToggle } from '~/rapid_diffs/app/init_new_discussions_toggle';
import { initLineRangeSelection } from '~/rapid_diffs/app/init_line_range_selection';
import { initHotkeys } from '~/rapid_diffs/app/init_hotkeys';
import { initFileFinder } from '~/rapid_diffs/app/init_file_finder';
import { globalAccessorPlugin } from '~/pinia/plugins';
import { pinia } from '~/pinia/instance';

jest.mock('~/lib/graphql');
jest.mock('~/rapid_diffs/app/view_settings');
jest.mock('~/rapid_diffs/app/init_hidden_files_warning');
jest.mock('~/rapid_diffs/app/file_browser');
jest.mock('~/rapid_diffs/app/quirks/safari_fix');
jest.mock('~/rapid_diffs/app/quirks/content_visibility_fix');
jest.mock('~/rapid_diffs/app/init_compare_versions');
jest.mock('~/rapid_diffs/app/init_new_discussions_toggle');
jest.mock('~/rapid_diffs/app/init_line_range_selection');
jest.mock('~/rapid_diffs/app/init_hotkeys');
jest.mock('~/rapid_diffs/app/init_file_finder');
jest.mock('~/rapid_diffs/utils/settled_scroll_into_view');
jest.mock('~/lib/utils/sticky');

describe('Merge Request Rapid Diffs app', () => {
  let app;
  let mockAxios;

  const appData = {
    diffsStreamUrl: '/stream',
    reloadStreamUrl: '/reload',
    diffFilesEndpoint: '/diff-files-metadata',
    shouldSortMetadataFiles: true,
    lazy: false,
  };

  const buildApp = (data = {}, options = {}) => {
    setHTMLFixture(
      `
      <main>
        <div class="container-fluid" data-diffs-container>
        <div
            data-rapid-diffs
            data-app-data='${JSON.stringify({ ...appData, ...data })}'
          >
            <diff-file>
              <button>Click me!</button>
            </diff-file>
            <div data-view-settings></div>
            <div data-list-loading></div>
            <div data-file-browser></div>
            <div data-file-browser-toggle></div>
            <div data-hidden-files-warning></div>
            <div data-stream-remaining-diffs></div>
            <div data-after-browser-toggle></div>
          </div>
       </div>
      </main>
      `,
    );
    app = createMergeRequestRapidDiffsApp(options);
  };

  beforeAll(() => {
    Object.defineProperty(window, 'customElements', {
      value: { define: jest.fn() },
      writable: true,
    });
  });

  beforeEach(() => {
    window.gon = { current_user_id: 1 };
    createTestingPinia({ plugins: [globalAccessorPlugin] });
    useLegacyDiffs();
    mockAxios = new MockAdapter(axios);
    mockAxios
      .onGet(appData.diffFilesEndpoint)
      .reply(HTTP_STATUS_OK, { diff_files: [], diffs_stats: {} });
    useDiffsList().reloadDiffs.mockResolvedValue();
    useDiffsList().streamRemainingDiffs.mockResolvedValue();
    useMergeRequestDiscussions().fetchNotesAndDrafts.mockResolvedValue();
    initFileBrowser.mockResolvedValue();
  });

  afterEach(() => {
    mockAxios.restore();
    window.gon = {};
  });

  it('initializes app', async () => {
    buildApp();
    await app.init();
    expect(app.root).toBeDefined();
  });

  it('initializes file browser', async () => {
    buildApp();
    await app.init();
    expect(initFileBrowser).toHaveBeenCalled();
  });

  describe('unresolvedThreads', () => {
    const diffRefs = { base_sha: 'base', head_sha: 'head', start_sha: 'start' };
    const file = { fileHash: 'file-1', filePaths: { old: 'a.js', new: 'a.js' } };
    const position = { old_path: 'a.js', new_path: 'a.js', position_type: 'text', ...diffRefs };

    const getUnresolvedThreads = async () => {
      buildApp();
      await app.init();
      return initFileBrowser.mock.calls[0][0].provide.unresolvedThreads;
    };

    const loadVersions = () => {
      useMergeRequestVersions().commit = { diff_refs: diffRefs };
    };

    describe('count', () => {
      beforeEach(() => {
        useDiscussions().discussions = [
          {
            id: '1',
            diff_discussion: true,
            resolvable: true,
            resolved: false,
            position,
            notes: [],
          },
          { id: '2', diff_discussion: true, resolvable: true, resolved: true, position, notes: [] },
          { id: '3', diff_discussion: true, resolvable: false, position, notes: [] },
        ];
      });

      it('returns 0 until versions are loaded', async () => {
        const unresolvedThreads = await getUnresolvedThreads();

        expect(unresolvedThreads.count(file)).toBe(0);
      });

      it('counts unresolved threads of the file', async () => {
        const unresolvedThreads = await getUnresolvedThreads();
        loadVersions();

        expect(unresolvedThreads.count(file)).toBe(1);
        expect(unresolvedThreads.count({ filePaths: { old: 'b.js', new: 'b.js' } })).toBe(0);
      });
    });

    describe('goToFirst', () => {
      it('scrolls to the topmost unresolved thread of the file', async () => {
        const discussion = (id, line, resolved = false) => ({
          id,
          diff_discussion: true,
          resolvable: true,
          resolved,
          position: { ...position, old_line: null, new_line: line },
          notes: [],
        });
        useDiscussions().discussions = [
          discussion('lower', 20),
          discussion('resolved', 1, true),
          discussion('top', 5),
        ];
        const unresolvedThreads = await getUnresolvedThreads();
        loadVersions();
        jest.spyOn(app, 'scrollToDiffNote').mockImplementation(() => {});

        unresolvedThreads.goToFirst(file);

        expect(app.scrollToDiffNote).toHaveBeenCalledWith(expect.objectContaining({ id: 'top' }));
      });

      it('scrolls to the topmost unresolved image thread of the file', async () => {
        const discussion = (id, y) => ({
          id,
          diff_discussion: true,
          resolvable: true,
          resolved: false,
          position: { ...position, position_type: 'image', x: 10, y, width: 100, height: 100 },
          notes: [],
        });
        useDiscussions().discussions = [discussion('lower', 80), discussion('top', 20)];
        const unresolvedThreads = await getUnresolvedThreads();
        loadVersions();
        jest.spyOn(app, 'scrollToDiffNote').mockImplementation(() => {});

        unresolvedThreads.goToFirst(file);

        expect(app.scrollToDiffNote).toHaveBeenCalledWith(expect.objectContaining({ id: 'top' }));
      });

      describe('when the file has no unresolved threads', () => {
        beforeEach(async () => {
          useDiscussions().discussions = [];
          const unresolvedThreads = await getUnresolvedThreads();
          loadVersions();
          jest.spyOn(app, 'scrollToDiffNote').mockImplementation(() => {});

          unresolvedThreads.goToFirst(file);
        });

        it('does nothing', () => {
          expect(app.scrollToDiffNote).not.toHaveBeenCalled();
        });
      });
    });
  });

  describe('bare note link', () => {
    const diffRefs = { base_sha: 'base', head_sha: 'head', start_sha: 'start' };
    const discussion = (id, extra) => ({
      id,
      diff_discussion: true,
      position: { old_path: 'a.js', new_path: 'a.js', ...diffRefs },
      notes: [{ id: 1 }, { id: 2 }],
      ...extra,
    });

    beforeEach(() => {
      window.location.hash = '#note_2';
      useMergeRequestVersions().commit = { diff_refs: diffRefs };
      buildApp();
      jest.spyOn(app, 'scrollToDiffNote').mockImplementation(() => {});
    });

    afterEach(() => {
      window.location.hash = '';
    });

    it('scrolls to the linked diff note', async () => {
      useDiscussions().discussions = [discussion('target')];
      await app.init();
      await waitForPromises();
      expect(app.scrollToDiffNote).toHaveBeenCalledWith(
        expect.objectContaining({ id: 'target' }),
        '2',
      );
    });

    describe('in file-by-file mode', () => {
      beforeEach(() => {
        useDiffsView().singleFileMode = true;
        useDiscussions().discussions = [discussion('target')];
      });

      it.each`
        initialFile
        ${null}
        ${{ old_path: 'b.js', new_path: 'b.js' }}
      `('loads only the linked note file (initialFile: $initialFile)', async ({ initialFile }) => {
        buildApp({ initialFile });
        jest.spyOn(app, 'scrollToDiffNote').mockImplementation(() => {});
        await app.init();
        await waitForPromises();
        expect(app.scrollToDiffNote).toHaveBeenCalledTimes(1);
        expect(useDiffsView().loadCurrentFile).not.toHaveBeenCalled();
      });

      describe('when the note is not found', () => {
        beforeEach(async () => {
          useDiscussions().discussions = [];
          await app.init();
          await waitForPromises();
        });

        it('loads the first file', () => {
          expect(app.scrollToDiffNote).not.toHaveBeenCalled();
          expect(useDiffsView().loadCurrentFile).toHaveBeenCalled();
        });
      });
    });

    describe.each`
      scenario                        | discussions                                                                     | linkedFileData
      ${'note is not a diff note'}    | ${[discussion('target', { diff_discussion: false })]}                           | ${null}
      ${'note is in another version'} | ${[discussion('target', { position: { old_path: 'a.js', new_path: 'a.js' } })]} | ${null}
      ${'note is not found'}          | ${[]}                                                                           | ${null}
      ${'URL links a file'}           | ${[discussion('target')]}                                                       | ${{ old_path: 'a.js', new_path: 'a.js' }}
    `('when $scenario', ({ discussions, linkedFileData }) => {
      beforeEach(async () => {
        useDiscussions().discussions = discussions;
        useDiffsList().linkedFileData = linkedFileData;
        await app.init();
        await waitForPromises();
      });

      it('does nothing', () => {
        expect(app.scrollToDiffNote).not.toHaveBeenCalled();
      });
    });
  });

  it('initializes code review store with mrPath', async () => {
    buildApp({ mr_path: '/namespace/project/-/merge_requests/1' });
    await app.init();
    expect(useCodeReview().setMrPath).toHaveBeenCalledWith('/namespace/project/-/merge_requests/1');
    expect(useCodeReview().restoreFromAutosave).toHaveBeenCalled();
    expect(useCodeReview().restoreFromLegacyMrReviews).toHaveBeenCalled();
  });

  describe('when mrPath is not provided', () => {
    beforeEach(async () => {
      buildApp();
      await app.init();
    });

    it('skips code review initialization', () => {
      expect(useCodeReview().setMrPath).not.toHaveBeenCalled();
    });
  });

  describe('when user is not authenticated', () => {
    beforeEach(async () => {
      window.gon = {};
      buildApp({ mr_path: '/namespace/project/-/merge_requests/1' });
      await app.init();
    });

    it('skips code review initialization', () => {
      expect(useCodeReview().setMrPath).not.toHaveBeenCalled();
    });
  });

  it('fetches notes and drafts on init', async () => {
    buildApp();
    await app.init();
    expect(useMergeRequestDiscussions().fetchNotesAndDrafts).toHaveBeenCalled();
  });

  it('initializes hotkeys and file finder before notes and drafts load', () => {
    useMergeRequestDiscussions().fetchNotesAndDrafts.mockReturnValue(new Promise(() => {}));
    buildApp();
    app.init();
    expect(initHotkeys).toHaveBeenCalled();
    expect(initFileFinder).toHaveBeenCalled();
  });

  describe('goToFile', () => {
    let calls;
    let showDiffsTab;

    beforeEach(() => {
      calls = [];
      showDiffsTab = jest.fn(() => Promise.resolve().then(() => calls.push('showDiffsTab')));
      jest
        .spyOn(RapidDiffsFacade.prototype, 'goToFile')
        .mockImplementation((fileHash) => calls.push(`goToFile ${fileHash}`));
    });

    afterEach(() => {
      RapidDiffsFacade.prototype.goToFile.mockRestore();
    });

    it('shows the diffs tab before going to the file', async () => {
      buildApp({}, { showDiffsTab });

      await app.goToFile('abc123');

      expect(calls).toEqual(['showDiffsTab', 'goToFile abc123']);
    });

    it('goes to the file picked in the file finder', async () => {
      buildApp({}, { showDiffsTab });
      await app.init();

      await initFileFinder.mock.calls[0][0].goToFile('abc123');

      expect(calls).toEqual(['showDiffsTab', 'goToFile abc123']);
    });

    it('goes to the file without a tab to show', async () => {
      buildApp();

      await app.goToFile('abc123');

      expect(calls).toEqual(['goToFile abc123']);
    });
  });

  it('initializes compare versions on init', async () => {
    const versions = {
      source_versions: [{ id: 1, version_index: 1, selected: true }],
      target_versions: [{ id: 'head', is_merge_head: true, selected: true }],
    };
    buildApp({ versions });
    await app.init();

    expect(initCompareVersions).toHaveBeenCalledWith(
      document.querySelector('[data-after-browser-toggle]'),
      expect.objectContaining({ versions }),
    );
  });

  describe('when versions data is absent', () => {
    beforeEach(async () => {
      buildApp();
      await app.init();
    });

    it('skips compare versions', () => {
      expect(initCompareVersions).not.toHaveBeenCalled();
    });
  });

  it('initializes new discussion toggle with allowExpandedLines', async () => {
    buildApp();
    await app.init();
    expect(initNewDiscussionToggle).toHaveBeenCalledWith(app.root, { allowExpandedLines: true });
  });

  it('initializes line range selection', async () => {
    buildApp();
    await app.init();
    expect(initLineRangeSelection).toHaveBeenCalledWith(app.root);
  });

  describe('changes tab count', () => {
    const addTabCountBadge = (initial = '-') => {
      const tabCount = document.createElement('span');
      tabCount.className = 'js-changes-tab-count';
      tabCount.textContent = initial;
      document.body.appendChild(tabCount);
      return tabCount;
    };

    describe('when diffsStats becomes available', () => {
      let tabCount;

      beforeEach(async () => {
        buildApp();
        tabCount = addTabCountBadge();
        await app.init();
        useDiffsView(pinia).diffsStats = { diffsCount: 354, realSize: '354+' };
        await nextTick();
      });

      it('updates the changes tab count with realSize', () => {
        expect(tabCount.textContent).toBe('354+');
      });
    });

    it('uses the existing realSize on init if diffsStats is already loaded', async () => {
      useDiffsView(pinia).diffsStats = { diffsCount: 5, realSize: '5' };
      buildApp();
      const tabCount = addTabCountBadge();
      await app.init();
      expect(tabCount.textContent).toBe('5');
    });

    describe('when realSize is missing', () => {
      let tabCount;

      beforeEach(async () => {
        buildApp();
        tabCount = addTabCountBadge();
        await app.init();
        useDiffsView(pinia).diffsStats = { diffsCount: 0, realSize: null };
        await nextTick();
      });

      it('falls back to diffsCount', () => {
        expect(tabCount.textContent).toBe('0');
      });
    });

    it('does not touch the badge while diffsStats stays unset', async () => {
      buildApp();
      const tabCount = addTabCountBadge();
      await app.init();
      expect(tabCount.textContent).toBe('-');
    });

    describe('when the badge is absent', () => {
      beforeEach(async () => {
        buildApp();
        await app.init();
        useDiffsView(pinia).diffsStats = { diffsCount: 5, realSize: '5' };
        await nextTick();
      });

      it('does not throw', () => {
        expect(document.querySelector('.js-changes-tab-count')).toBeNull();
      });
    });
  });

  describe('scrollToDiffNote', () => {
    const discussion = {
      id: 'abc',
      hidden: true,
      notes: [{ id: 7 }],
      original_position: {
        old_path: 'file.js',
        new_path: 'file.js',
        old_line: 5,
        new_line: 10,
      },
    };

    const mockDiffFile = {
      id: 'file-hash',
      data: { oldPath: 'file.js', newPath: 'file.js' },
      closest: jest.fn(),
      selectLine: jest.fn(),
      querySelector: jest.fn(),
      trigger: jest.fn(),
    };

    beforeEach(() => {
      buildApp();
      jest.spyOn(DiffFile, 'getAll').mockReturnValue([mockDiffFile]);
      mockDiffFile.selectLine.mockClear();
      mockDiffFile.querySelector.mockReset();
    });

    it('selects the line on the matching diff file', () => {
      app.scrollToDiffNote(discussion);
      expect(mockDiffFile.selectLine).toHaveBeenCalledWith(5, 10);
    });

    describe('when the thread is not rendered', () => {
      beforeEach(() => {
        mockDiffFile.trigger.mockClear();
        app.scrollToDiffNote(discussion);
      });

      it('expands the file', () => {
        expect(mockDiffFile.trigger).toHaveBeenCalledWith(EXPAND_FILE);
      });
    });

    it('stops watching once it has gone to a file that was already rendered', async () => {
      await app.scrollToDiffNote(discussion);
      useDiffsList().loadedFiles = { 'file-hash': true };
      await nextTick();
      expect(mockDiffFile.selectLine).toHaveBeenCalledTimes(1);
    });

    it('stops watching once a streamed file has been shown', async () => {
      useDiffsList().status = 'streaming';
      DiffFile.getAll.mockReturnValue([]);
      await app.scrollToDiffNote(discussion);

      DiffFile.getAll.mockReturnValue([mockDiffFile]);
      useDiffsList().loadedFiles = { 'file-hash': true };
      await nextTick();
      useDiffsList().loadedFiles = { 'file-hash': true, other: true };
      await nextTick();

      expect(mockDiffFile.selectLine).toHaveBeenCalledTimes(1);
    });

    describe('when line_range is present', () => {
      beforeEach(() => {
        const disc = {
          ...discussion,
          original_position: {
            ...discussion.original_position,
            line_range: { end: { old_line: 8, new_line: 15 } },
          },
        };
        app.scrollToDiffNote(disc);
      });

      it('uses line_range end', () => {
        expect(mockDiffFile.selectLine).toHaveBeenCalledWith(8, 15);
      });
    });

    it('expands the discussion', () => {
      app.scrollToDiffNote(discussion);
      expect(useMergeRequestDiscussions().expandDiscussion).toHaveBeenCalledWith(discussion);
    });

    it('selects the line for a draft discussion without notes', async () => {
      const { notes, ...draft } = discussion;
      await app.scrollToDiffNote(draft);
      expect(mockDiffFile.selectLine).toHaveBeenCalledWith(5, 10);
    });

    describe('when the target file is not rendered', () => {
      beforeEach(() => {
        jest.spyOn(DiffFile, 'getAll').mockReturnValue([]);
        app.scrollToDiffNote(discussion);
      });

      it('does not select line', () => {
        expect(mockDiffFile.selectLine).not.toHaveBeenCalled();
      });

      it('goes to the target file first', () => {
        expect(useDiffsView().goToFile).toHaveBeenCalledWith({
          oldPath: 'file.js',
          newPath: 'file.js',
        });
      });
    });

    describe('when the target file is rendered', () => {
      beforeEach(() => {
        app.scrollToDiffNote(discussion);
      });

      it('does not go to the target file', () => {
        expect(useDiffsView().goToFile).not.toHaveBeenCalled();
      });
    });

    describe('when the thread is shown', () => {
      let thread;

      beforeEach(() => {
        const diffFile = document.querySelector('diff-file');
        diffFile.innerHTML = '<div data-discussion-id="abc"></div>';
        Object.defineProperty(diffFile, 'data', { value: mockDiffFile.data });
        diffFile.trigger = jest.fn();
        jest.spyOn(DiffFile, 'getAll').mockReturnValue([diffFile]);
        thread = diffFile.querySelector('[data-discussion-id]');
        thread.scrollIntoView = jest.fn();
        app.scrollToDiffNote(discussion);
        settledScroll.mock.calls[0][1]();
      });

      it('expands the file before scrolling to the thread', () => {
        const { trigger } = document.querySelector('diff-file');
        expect(trigger).toHaveBeenCalledWith(EXPAND_FILE);
        expect(trigger.mock.invocationCallOrder[0]).toBeLessThan(
          settledScroll.mock.invocationCallOrder[0],
        );
      });

      it('links to the thread', () => {
        expect(window.location.hash).toBe('#note_7');
      });

      it('links to the given note instead of the first note', () => {
        app.scrollToDiffNote(discussion, '8');
        settledScroll.mock.calls.at(-1)[1]();
        expect(window.location.hash).toBe('#note_8');
      });

      it('scrolls the thread past covering elements', () => {
        expect(settledScroll).toHaveBeenCalledWith(
          document.querySelector('[data-rapid-diffs]'),
          expect.any(Function),
        );
        expect(thread.scrollIntoView).toHaveBeenCalledWith({ block: 'start' });
        expect(scrollPastCoveringElements).toHaveBeenCalledWith(thread);
        expect(mockDiffFile.selectLine).not.toHaveBeenCalled();
      });
    });
  });

  describe('setLinkedFile', () => {
    it('sets linked file data on the diffs list store', () => {
      buildApp();
      app.setLinkedFile({ old_path: 'a.js', new_path: 'b.js' });
      expect(useDiffsList().setLinkedFileData).toHaveBeenCalledWith({
        old_path: 'a.js',
        new_path: 'b.js',
      });
    });
  });
});
