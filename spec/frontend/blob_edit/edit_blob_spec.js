import MockAdapter from 'axios-mock-adapter';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import waitForPromises from 'helpers/wait_for_promises';
import EditBlob from '~/blob_edit/edit_blob';
import { BLOB_EDITOR_ERROR } from '~/blob_edit/constants';
import { SourceEditorExtension } from '~/editor/extensions/source_editor_extension_base';
import { FileTemplateExtension } from '~/editor/extensions/source_editor_file_template_ext';
import { EditorMarkdownExtension } from '~/editor/extensions/source_editor_markdown_ext';
import { SecurityPolicySchemaExtension } from '~/editor/extensions/source_editor_security_policy_schema_ext';
import { EditorMarkdownPreviewExtension } from '~/editor/extensions/source_editor_markdown_livepreview_ext';
import { ToolbarExtension } from '~/editor/extensions/source_editor_toolbar_ext';
import SourceEditor from '~/editor/source_editor';
import axios from '~/lib/utils/axios_utils';
import { addEditorMarkdownListeners } from '~/lib/utils/text_markdown';
import { TEST_HOST } from 'helpers/test_constants';
import {
  HTTP_STATUS_INTERNAL_SERVER_ERROR,
  HTTP_STATUS_OK,
  HTTP_STATUS_PAYLOAD_TOO_LARGE,
} from '~/lib/utils/http_status';
import { visitUrl } from '~/lib/utils/url_utility';
import { createAlert } from '~/alert';
import Api from '~/api';
import { createDynamicHeightManager } from '~/vue_shared/utils/dynamic_height';

jest.mock('~/api', () => ({ getRawFile: jest.fn().mockResolvedValue({ data: 'raw content' }) }));
jest.mock('~/editor/source_editor');
jest.mock('~/editor/extensions/source_editor_extension_base');
jest.mock('~/editor/extensions/source_editor_file_template_ext');
jest.mock('~/editor/extensions/source_editor_markdown_ext');
jest.mock('~/editor/extensions/source_editor_markdown_livepreview_ext');
jest.mock('~/editor/extensions/source_editor_toolbar_ext');
jest.mock('~/editor/extensions/source_editor_security_policy_schema_ext');
jest.mock('~/lib/utils/url_utility');
jest.mock('~/lib/utils/text_markdown');
jest.mock('~/alert');
jest.mock('~/vue_shared/utils/dynamic_height', () => ({
  createDynamicHeightManager: jest.fn().mockReturnValue({
    destroy: jest.fn(),
  }),
}));

const PREVIEW_MARKDOWN_PATH = '/foo/bar/preview_markdown';
const PREVIEW_ENDPOINT = `${TEST_HOST}/preview`;
const defaultExtensions = [
  { definition: ToolbarExtension },
  { definition: SourceEditorExtension },
  { definition: FileTemplateExtension },
];
const markdownExtensions = [
  { definition: EditorMarkdownExtension },
  {
    definition: EditorMarkdownPreviewExtension,
    setupOptions: { previewMarkdownPath: PREVIEW_MARKDOWN_PATH },
  },
];

describe('Blob Editing', () => {
  let blobInstance;
  let mock;
  const projectId = '123';
  const filePath = 'path/to/file.js';
  const useMock = jest.fn(() => markdownExtensions);
  const unuseMock = jest.fn();
  const valueMock = 'test value';
  const getValueMock = jest.fn().mockReturnValue('test value');
  const mockInstance = {
    use: useMock,
    unuse: unuseMock,
    setValue: jest.fn(),
    getValue: getValueMock,
    focus: jest.fn(),
    updateModelLanguage: jest.fn(),
    updateOptions: jest.fn(),
  };

  const setEditorFixture = ({ editorContent = '' } = {}) => {
    setHTMLFixture(`
      <div class="js-edit-mode"><a href="#editor">Write</a><a href="#preview">Preview</a></div>
      <button class="soft-wrap-toggle" type="button">Soft wrap</button>
      <form class="js-edit-blob-form">
        <input id="file_path" />
        <div class="js-edit-mode-pane" id="editor" data-ref="main">${editorContent}</div>
        <div class="js-edit-mode-pane" id="preview"></div>
      </form>
    `);
  };

  beforeEach(() => {
    mock = new MockAdapter(axios);
    setEditorFixture();
    jest.spyOn(SourceEditor.prototype, 'createInstance').mockReturnValue(mockInstance);
  });
  afterEach(() => {
    mock.restore();
    unuseMock.mockClear();
    useMock.mockClear();
    resetHTMLFixture();
  });

  const initEditor = async ({ isSecurityPolicy = false } = {}) => {
    blobInstance = new EditBlob({
      previewMarkdownPath: PREVIEW_MARKDOWN_PATH,
      filePath: isSecurityPolicy ? '.gitlab/security-policies/policy.yml' : filePath,
      projectPath: 'path/to/project',
      projectId,
    });
    await waitForPromises();
  };

  // The new file page has a file name input instead of a file path input,
  // and no filePath option (nothing to fetch).
  const initNewFilePage = async ({ editorContent = '' } = {}) => {
    setHTMLFixture(`
      <div class="js-edit-mode"><a href="#editor">Write</a><a href="#preview">Preview</a></div>
      <form class="js-edit-blob-form">
        <input id="file_name" />
        <div class="js-edit-mode-pane" id="editor" data-ref="main">${editorContent}</div>
        <div class="js-edit-mode-pane" id="preview"></div>
      </form>
    `);
    blobInstance = new EditBlob({
      previewMarkdownPath: PREVIEW_MARKDOWN_PATH,
      projectPath: 'path/to/project',
      projectId,
    });
    await waitForPromises();
  };

  const findFileNameInput = () =>
    document.getElementById('file_path') || document.getElementById('file_name');

  const setFileName = (value) => {
    findFileNameInput().value = value;
  };

  // Fires a single input event, like one keystroke, without waiting,
  // so any load it triggers is still in flight when the test continues.
  // Call it back-to-back to simulate typing.
  const startRename = (value) => {
    const input = findFileNameInput();
    input.value = value;
    input.dispatchEvent(new Event('input'));
  };

  const renameFile = async (value) => {
    startRename(value);
    await waitForPromises();
  };

  const clickTab = async (tabToClick) => {
    document.querySelector(`a[href='${tabToClick}']`).click();
    await waitForPromises();
  };

  const findPane = (id) => document.querySelector(`.js-edit-mode-pane${id}`);

  const hasMarkdownPreviewExtension = (extensions) =>
    Array.isArray(extensions) &&
    extensions.some(({ definition }) => definition === EditorMarkdownPreviewExtension);

  const expectEditorPaneVisible = () => {
    expect(findPane('#editor').style.display).not.toBe('none');
    expect(findPane('#preview').style.display).toBe('none');
  };

  const expectPreviewPaneVisible = () => {
    expect(findPane('#editor').style.display).toBe('none');
    expect(findPane('#preview').style.display).not.toBe('none');
  };

  const stubPreviewEndpoint = (status = HTTP_STATUS_OK, response = '<div>rendered</div>') => {
    mock.onPost(PREVIEW_ENDPOINT).reply(status, response);
    document.querySelector(`a[href='#preview']`).dataset.previewUrl = PREVIEW_ENDPOINT;
  };

  const findPreviewRequest = () => mock.history.post.find(({ url }) => url === PREVIEW_ENDPOINT);

  const expectPreviewPaneRendered = (payload) => {
    const previewRequest = findPreviewRequest();
    expect(previewRequest).toBeDefined();
    expect(JSON.parse(previewRequest.data)).toEqual(payload);
    expect(findPane('#preview').innerHTML).toContain('rendered');
    expectPreviewPaneVisible();
  };

  describe('file content', () => {
    beforeEach(() => initEditor());
    it('requests raw file content', () => {
      expect(Api.getRawFile).toHaveBeenCalledWith(
        projectId,
        filePath,
        { ref: 'main' },
        { responseType: 'text', transformResponse: expect.any(Function) },
      );
    });

    it('creates an editor instance with the raw content', () => {
      expect(SourceEditor.prototype.createInstance).toHaveBeenCalledWith(
        expect.objectContaining({
          blobContent: 'raw content',
        }),
      );
    });

    it('returns content from the editor', () => {
      expect(blobInstance.getFileContent()).toBe(valueMock);
      expect(getValueMock).toHaveBeenCalled();
    });
  });

  describe('before the editor has loaded', () => {
    let resolveRawFile;
    let rejectRawFile;

    const clickSoftWrapToggle = async () => {
      document.querySelector('.soft-wrap-toggle').click();
      await waitForPromises();
    };

    beforeEach(() => {
      Api.getRawFile.mockReturnValueOnce(
        new Promise((resolve, reject) => {
          resolveRawFile = resolve;
          rejectRawFile = reject;
        }),
      );
      stubPreviewEndpoint();

      blobInstance = new EditBlob({
        previewMarkdownPath: PREVIEW_MARKDOWN_PATH,
        filePath,
        projectPath: 'path/to/project',
        projectId,
      });
    });

    describe('when a mode tab is clicked', () => {
      beforeEach(async () => {
        await clickTab('#preview');
      });

      it('waits for the editor and then renders the preview', async () => {
        expect(findPreviewRequest()).toBeUndefined();

        resolveRawFile({ data: 'raw content' });
        await waitForPromises();

        expectPreviewPaneRendered({ content: valueMock, file_path: '' });
      });
    });

    describe('when the toggle is clicked', () => {
      beforeEach(async () => {
        await clickSoftWrapToggle();
      });

      it('waits for the editor and then applies soft wrap', async () => {
        expect(document.querySelector('.soft-wrap-toggle').classList).not.toContain(
          'soft-wrap-active',
        );
        expect(mockInstance.updateOptions).not.toHaveBeenCalled();

        resolveRawFile({ data: 'raw content' });
        await waitForPromises();

        expect(mockInstance.updateOptions).toHaveBeenCalledWith({ wordWrap: 'off' });
      });
    });

    describe('when the file fails to load', () => {
      beforeEach(async () => {
        rejectRawFile(new Error('load failed'));
        await waitForPromises();
      });

      it('creates an alert', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message: BLOB_EDITOR_ERROR,
          error: expect.any(Error),
          captureError: true,
        });
      });

      describe('when a mode tab or the soft wrap toggle is clicked', () => {
        beforeEach(async () => {
          await clickTab('#preview');
          await clickSoftWrapToggle();
        });

        it('does not throw', () => {
          expect(findPreviewRequest()).toBeUndefined();
          expect(mockInstance.updateOptions).not.toHaveBeenCalled();
        });
      });
    });
  });

  it('loads SourceEditorExtension and FileTemplateExtension by default', async () => {
    await initEditor();
    expect(useMock).toHaveBeenCalledWith(defaultExtensions);
  });

  it('keeps the editor model language in sync with the file name', async () => {
    setFileName('index.js');
    await initEditor();

    expect(mockInstance.updateModelLanguage).toHaveBeenCalledWith('index.js');

    await renameFile('index.ts');

    expect(mockInstance.updateModelLanguage).toHaveBeenLastCalledWith('index.ts');
  });

  describe('Security Policy Yaml', () => {
    it('does not load SecurityPolicySchemaExtension by default', async () => {
      await initEditor();
      expect(SecurityPolicySchemaExtension).not.toHaveBeenCalled();
    });

    it('loads SecurityPolicySchemaExtension only for the security policies yml', async () => {
      await initEditor({ isSecurityPolicy: true });
      expect(useMock).toHaveBeenCalledTimes(2);
      expect(useMock.mock.calls[1]).toEqual([[{ definition: SecurityPolicySchemaExtension }]]);
    });
  });

  describe('Markdown', () => {
    const countMarkdownExtensionInstalls = () =>
      useMock.mock.calls.filter(([extensions]) => hasMarkdownPreviewExtension(extensions)).length;

    it.each`
      desc                                 | from
      ${'a pre-filled markdown file name'} | ${'README.md'}
      ${'.rmd, unknown to Monaco'}         | ${'README.rmd'}
    `(
      'installs markdown extensions for $desc and uninstalls them once renamed away',
      async ({ from }) => {
        setFileName(from);
        await initEditor();
        expect(countMarkdownExtensionInstalls()).toBe(1);
        expect(useMock).toHaveBeenCalledWith(markdownExtensions);
        expect(addEditorMarkdownListeners).toHaveBeenCalledTimes(1);

        await renameFile('README.rst');

        expect(unuseMock).toHaveBeenCalledWith(markdownExtensions);
      },
    );

    it('does not install markdown extensions for a pre-filled non-markdown file name', async () => {
      setFileName('README.rst');
      await initEditor();

      expect(countMarkdownExtensionInstalls()).toBe(0);
    });

    describe('when the file has a markdown name', () => {
      let loadSpy;

      beforeEach(async () => {
        loadSpy = jest.spyOn(EditBlob.prototype, 'loadMarkdownExtensions');
        setFileName('README.md');
        await initEditor();
      });

      it('does not reinstall markdown extensions after it is renamed to another markdown file extension', async () => {
        expect(countMarkdownExtensionInstalls()).toBe(1);
        expect(addEditorMarkdownListeners).toHaveBeenCalledTimes(1);

        await renameFile('README.markdown');

        expect(loadSpy).toHaveBeenCalledTimes(1);
        expect(countMarkdownExtensionInstalls()).toBe(1);
        expect(addEditorMarkdownListeners).toHaveBeenCalledTimes(1);
      });

      it('installs markdown extensions again after it is renamed away and back', async () => {
        expect(countMarkdownExtensionInstalls()).toBe(1);

        await renameFile('README.rst');
        await renameFile('README.md');

        expect(countMarkdownExtensionInstalls()).toBe(2);
      });
    });

    describe('on the new file page', () => {
      let loadSpy;

      beforeEach(async () => {
        loadSpy = jest.spyOn(EditBlob.prototype, 'loadMarkdownExtensions');
        await initNewFilePage();
      });

      describe.each`
        desc                         | to
        ${'a markdown file name'}    | ${'README.md'}
        ${'.rmd, unknown to Monaco'} | ${'README.rmd'}
      `('with $desc', ({ to }) => {
        it('installs markdown extensions once it is entered', async () => {
          expect(countMarkdownExtensionInstalls()).toBe(0);

          await renameFile(to);

          expect(countMarkdownExtensionInstalls()).toBe(1);
        });
      });

      describe('when a non-markdown file name is entered', () => {
        beforeEach(async () => {
          await renameFile('README.rst');
        });

        it('does nothing', () => {
          expect(countMarkdownExtensionInstalls()).toBe(0);
          expect(unuseMock).not.toHaveBeenCalled();
        });
      });

      it('does not start a second load while one is in progress', async () => {
        // Type two markdown names (.mkd, then .mkdn) without waiting,
        // so the second keystroke arrives while the first load is still in flight.
        startRename('README.mkd');
        startRename('README.mkdn');
        expect(loadSpy).toHaveBeenCalledTimes(1);
        await waitForPromises();

        expect(countMarkdownExtensionInstalls()).toBe(1);
      });

      it('does not install markdown extensions after the file name leaves markdown during load, and installs them once it returns', async () => {
        // Type into markdown and past it without waiting,
        // so the next keystroke arrives while the load is still in flight.
        startRename('README.md');
        startRename('README.mde');
        expect(loadSpy).toHaveBeenCalledTimes(1);
        await waitForPromises();

        expect(unuseMock).not.toHaveBeenCalled();
        expect(addEditorMarkdownListeners).not.toHaveBeenCalled();
        expect(countMarkdownExtensionInstalls()).toBe(0);

        // Renaming back after the stale load was skipped loads them again.
        await renameFile('README.md');

        expect(countMarkdownExtensionInstalls()).toBe(1);
      });

      describe('when the file name returns to markdown during load', () => {
        beforeEach(() => {
          // Type into markdown, past it, and backspace to it again without waiting,
          // so both loads are in flight at the same time.
          startRename('README.md');
          startRename('README.mde');
          startRename('README.md');
        });

        it('installs markdown extensions only once', async () => {
          expect(loadSpy).toHaveBeenCalledTimes(2);
          await waitForPromises();

          expect(countMarkdownExtensionInstalls()).toBe(1);
        });
      });

      describe('when the first markdown load failed', () => {
        // Verified via addEditorMarkdownListeners: use() calls are recorded
        // even when they throw, so countMarkdownExtensionInstalls cannot
        // distinguish a failed load from a successful one.
        beforeEach(async () => {
          useMock.mockImplementationOnce(() => {
            throw new Error('loading failed');
          });

          await renameFile('README.md');
        });

        it('installs markdown extensions again after a failed load', async () => {
          expect(createAlert).toHaveBeenCalledTimes(1);
          expect(createAlert).toHaveBeenCalledWith({
            message: BLOB_EDITOR_ERROR,
            error: expect.any(Error),
            captureError: true,
          });
          expect(addEditorMarkdownListeners).not.toHaveBeenCalled();

          await renameFile('README.rst');
          await renameFile('README.md');

          expect(addEditorMarkdownListeners).toHaveBeenCalledTimes(1);
        });
      });
    });
  });

  describe('correctly handles toggling the live-preview panel for different file types', () => {
    const expectFallbackToPreviewPane = (fire, previewFilePath) => {
      expect(fire).not.toHaveBeenCalled();
      expectPreviewPaneRendered({ content: valueMock, file_path: previewFilePath });
    };

    const expectLivePreviewOpened = (fire) => {
      expect(fire).toHaveBeenCalledTimes(1);
      expect(findPreviewRequest()).toBeUndefined();
      expectEditorPaneVisible();
    };

    const mockEditorWithMarkdownPreview = ({ shown = false } = {}) => {
      const fire = jest.fn();
      // markdownPreview only exists while the markdown extensions are used,
      // like on the real editor instance: using provides it, un-using removes it.
      const editor = {
        ...mockInstance,
        use: jest.fn((extensions) => {
          const result = useMock(extensions);
          if (hasMarkdownPreviewExtension(extensions)) {
            editor.markdownPreview = { shown, eventEmitter: { fire } };
          }
          return result;
        }),
        unuse: jest.fn((extensions) => {
          unuseMock(extensions);
          if (hasMarkdownPreviewExtension(extensions)) {
            delete editor.markdownPreview;
          }
        }),
      };
      jest.spyOn(SourceEditor.prototype, 'createInstance').mockReturnValue(editor);
      return { fire };
    };

    describe.each`
      fileType                     | fileName        | previewShown | tabToClick    | expectedFireCount
      ${'non-markdown'}            | ${'README.rst'} | ${false}     | ${'#editor'}  | ${0}
      ${'non-markdown'}            | ${'README.rst'} | ${false}     | ${'#preview'} | ${0}
      ${'markdown'}                | ${'README.md'}  | ${false}     | ${'#editor'}  | ${0}
      ${'markdown'}                | ${'README.md'}  | ${false}     | ${'#preview'} | ${1}
      ${'.rmd, unknown to Monaco'} | ${'README.rmd'} | ${false}     | ${'#preview'} | ${1}
      ${'markdown'}                | ${'README.md'}  | ${true}      | ${'#editor'}  | ${1}
      ${'markdown'}                | ${'README.md'}  | ${true}      | ${'#preview'} | ${0}
    `(
      'when the file type is $fileType (preview shown: $previewShown), clicking $tabToClick',
      ({ fileName, previewShown, tabToClick, expectedFireCount }) => {
        let fire;

        beforeEach(async () => {
          ({ fire } = mockEditorWithMarkdownPreview({ shown: previewShown }));
          setFileName(fileName);
          await initEditor();
          await clickTab(tabToClick);
        });

        it(`fires preview toggle ${expectedFireCount} time(s)`, () => {
          expect(fire).toHaveBeenCalledTimes(expectedFireCount);
        });
      },
    );

    describe('with a pre-filled markdown file name', () => {
      let fire;

      beforeEach(() => {
        ({ fire } = mockEditorWithMarkdownPreview());
        stubPreviewEndpoint();
        setFileName('README.md');
      });

      describe('when the file name input is absent but the extensions are already installed', () => {
        beforeEach(async () => {
          await initEditor();
          // Stands in for the race where the tab is clicked before the input is wired up.
          findFileNameInput().remove();
          await clickTab('#preview');
        });

        it('opens the live preview', () => {
          expectLivePreviewOpened(fire);
        });
      });

      describe('when the initial markdown extension load fails', () => {
        let loadSpy;

        beforeEach(async () => {
          loadSpy = jest.spyOn(EditBlob.prototype, 'loadMarkdownExtensions');
          // The first use() call installs the default extensions;
          // the second is the markdown install triggered by the file name.
          useMock
            .mockImplementationOnce((extensions) => extensions)
            .mockImplementationOnce(() => {
              throw new Error('loading failed');
            });
          await initEditor();
        });

        it('installs the extensions again and opens the live preview on tab click', async () => {
          expect(loadSpy).toHaveBeenCalledTimes(1);

          await clickTab('#preview');

          // A successful retry does not alert again.
          expect(createAlert).toHaveBeenCalledTimes(1);
          expect(loadSpy).toHaveBeenCalledTimes(2);
          expect(addEditorMarkdownListeners).toHaveBeenCalledTimes(1);
          expectLivePreviewOpened(fire);
        });

        describe('when the retry fails too', () => {
          beforeEach(async () => {
            // A persistent failure, like a chunk that no longer loads:
            // the retry on click fails like the initial load did.
            useMock.mockImplementationOnce(() => {
              throw new Error('loading failed');
            });
            await clickTab('#preview');
          });

          it('falls back to the preview pane', () => {
            expect(createAlert).toHaveBeenCalledTimes(2);
            expectFallbackToPreviewPane(fire, 'README.md');
          });
        });
      });
    });

    describe('when the file is renamed mid-edit', () => {
      let fire;

      beforeEach(() => {
        ({ fire } = mockEditorWithMarkdownPreview());
        stubPreviewEndpoint();
      });

      describe('when renamed away from markdown', () => {
        beforeEach(async () => {
          setFileName('README.md');
          await initEditor();
          await renameFile('README.rst');
          await clickTab('#preview');
        });

        it('opens the preview pane instead of the live preview', () => {
          expectFallbackToPreviewPane(fire, 'README.rst');
        });
      });

      describe('with the preview pane shown before the rename', () => {
        beforeEach(async () => {
          setFileName('README.rst');
          await initEditor();

          // Show the preview pane, which hides the editor pane
          await clickTab('#preview');

          await renameFile('README.md');
        });

        it('starts with the editor pane hidden by the preview pane', () => {
          expectPreviewPaneVisible();
        });

        describe('when clicking the write tab', () => {
          beforeEach(async () => {
            await clickTab('#editor');
          });

          it('restores the editor pane', () => {
            expect(fire).not.toHaveBeenCalled();
            expectEditorPaneVisible();
          });
        });

        describe('when clicking the preview tab', () => {
          beforeEach(async () => {
            await clickTab('#preview');
          });

          it('restores the editor pane and opens the live preview', () => {
            expect(fire).toHaveBeenCalledTimes(1);
            expectEditorPaneVisible();
          });
        });
      });
    });

    describe('on the new file page', () => {
      let fire;

      beforeEach(async () => {
        ({ fire } = mockEditorWithMarkdownPreview());
        await initNewFilePage();
        stubPreviewEndpoint();
      });

      describe('when a markdown file name is entered', () => {
        beforeEach(async () => {
          await renameFile('README.md');
          await clickTab('#preview');
        });

        it('opens the live preview', () => {
          expectLivePreviewOpened(fire);
        });
      });

      it('opens the live preview once the in-flight load resolves', async () => {
        const loadSpy = jest.spyOn(EditBlob.prototype, 'loadMarkdownExtensions');

        // Enter the file name without waiting, so the load is still in flight on click.
        startRename('README.md');
        await clickTab('#preview');

        expect(loadSpy).toHaveBeenCalledTimes(1);
        expectLivePreviewOpened(fire);
      });

      describe('when the in-flight load fails', () => {
        beforeEach(async () => {
          useMock.mockImplementationOnce(() => {
            throw new Error('loading failed');
          });
          // Enter the file name without waiting, so the failing load is still in flight on click.
          startRename('README.md');
          await clickTab('#preview');
        });

        it('falls back to the preview pane', () => {
          // A single alert: the click joins the in-flight load instead of retrying.
          expect(createAlert).toHaveBeenCalledTimes(1);
          expectFallbackToPreviewPane(fire, 'README.md');
        });
      });

      describe('when the load fails again on tab click', () => {
        beforeEach(async () => {
          // A persistent failure, like a chunk that no longer loads:
          // the load triggered by the rename and the retry on click both fail.
          useMock
            .mockImplementationOnce(() => {
              throw new Error('loading failed');
            })
            .mockImplementationOnce(() => {
              throw new Error('loading failed');
            });
          await renameFile('README.md');
          await clickTab('#preview');
        });

        it('falls back to the preview pane', () => {
          expect(createAlert).toHaveBeenCalledTimes(2);
          expectFallbackToPreviewPane(fire, 'README.md');
        });
      });
    });
  });

  describe('preview request', () => {
    describe('on the edit page', () => {
      beforeEach(async () => {
        stubPreviewEndpoint();
        setFileName('README.rst');
        await initEditor();
      });

      it('renders the preview using the submitted file path', async () => {
        await clickTab('#preview');

        expectPreviewPaneRendered({
          content: valueMock,
          file_path: 'README.rst',
        });
      });

      describe('when the file name input is absent', () => {
        beforeEach(async () => {
          // Stands in for the race where the tab is clicked before the input is wired up.
          findFileNameInput().remove();
          await clickTab('#preview');
        });

        it('omits the file path', () => {
          expectPreviewPaneRendered({
            content: valueMock,
          });
        });
      });
    });

    describe('on the new file page', () => {
      beforeEach(async () => {
        await initNewFilePage();
        stubPreviewEndpoint();
      });

      it('renders the preview using the entered file name', async () => {
        startRename('README.rst');
        await clickTab('#preview');

        expectPreviewPaneRendered({
          content: valueMock,
          file_path: 'README.rst',
        });
      });

      describe('when no file name is entered', () => {
        beforeEach(async () => {
          await clickTab('#preview');
        });

        it('submits an empty file path', () => {
          expectPreviewPaneRendered({
            content: valueMock,
            file_path: '',
          });
        });
      });
    });

    describe('when the request fails', () => {
      beforeEach(async () => {
        await initEditor();
      });

      it('creates an alert for file size limit exceeded', async () => {
        stubPreviewEndpoint(HTTP_STATUS_PAYLOAD_TOO_LARGE);
        await clickTab('#preview');

        expect(createAlert).toHaveBeenCalledWith(
          expect.objectContaining({
            message: 'The blob is too large to render',
          }),
        );
      });

      it('creates a generic alert for other errors', async () => {
        stubPreviewEndpoint(HTTP_STATUS_INTERNAL_SERVER_ERROR);
        await clickTab('#preview');

        expect(createAlert).toHaveBeenCalledWith({
          message: 'An error occurred previewing the blob',
        });
      });
    });
  });

  describe('submit form', () => {
    const findForm = () => document.querySelector('.js-edit-blob-form');
    const content = 'some \r\n content \n';
    const endpoint = `${TEST_HOST}/some/endpoint`;

    const setupSpec = async (method) => {
      setHTMLFixture(`
      <form class="js-edit-blob-form" data-form-method="${method}" action="${endpoint}">
        <input id="file_path" />
        <div id="editor"></div>
        <button class="js-submit" type="submit">Submit</button>
      </form>
    `);

      await initEditor();
      jest.spyOn(axios, method);
      findForm().dispatchEvent(new Event('submit'));
      await waitForPromises();
    };

    beforeEach(() => {
      mockInstance.getValue = jest.fn().mockReturnValue(content);
    });

    afterEach(() => {
      mockInstance.getValue = getValueMock;
    });

    it.each(['post', 'put'])(
      'submits a "%s" request without mutating line endings',
      async (method) => {
        await setupSpec(method);

        expect(axios[method]).toHaveBeenCalledWith(endpoint, { content });
      },
    );

    it('redirects to the correct URL', async () => {
      mock.onPost(endpoint).reply(HTTP_STATUS_OK, { filePath });
      await setupSpec('post');

      expect(visitUrl).toHaveBeenCalledWith(filePath);
    });

    describe('when an error occurs', () => {
      beforeEach(async () => {
        mock.onPost(endpoint).reply(HTTP_STATUS_INTERNAL_SERVER_ERROR);
        await setupSpec('post');
      });

      it('creates an alert', () => {
        expect(createAlert).toHaveBeenCalledWith(
          expect.objectContaining({
            message: 'An error occurred editing the blob',
            captureError: true,
          }),
        );
      });
    });
  });

  describe('dynamic height integration', () => {
    it('initializes dynamic height manager for the editor element', async () => {
      await initEditor();

      expect(createDynamicHeightManager).toHaveBeenCalledWith(document.getElementById('editor'));
    });

    it('cleans up dynamic height manager on destroy', async () => {
      await initEditor();
      const mockManager = createDynamicHeightManager.mock.results[0].value;

      blobInstance.destroy();

      expect(mockManager.destroy).toHaveBeenCalled();
    });
  });

  describe('new file with content query parameter', () => {
    describe('when filePath is set', () => {
      beforeEach(async () => {
        setEditorFixture({
          editorContent: '<pre class="editor-loading-content">ignored content</pre>',
        });
        blobInstance = new EditBlob({
          previewMarkdownPath: PREVIEW_MARKDOWN_PATH,
          filePath: 'path/to/file.js',
          projectPath: 'path/to/project',
          projectId,
        });
        await waitForPromises();
      });

      it('loads blob content from api', () => {
        expect(SourceEditor.prototype.createInstance).toHaveBeenCalledWith(
          expect.objectContaining({
            blobContent: 'raw content',
          }),
        );
      });
    });

    describe('when filePath is not set', () => {
      let preRenderedContent;

      beforeEach(async () => {
        preRenderedContent = 'hello world\nfrom query param';
        await initNewFilePage({
          editorContent: `<pre class="editor-loading-content">${preRenderedContent}</pre>`,
        });
      });

      it('loads blob content from content query param', () => {
        expect(Api.getRawFile).not.toHaveBeenCalled();
        expect(SourceEditor.prototype.createInstance).toHaveBeenCalledWith(
          expect.objectContaining({
            blobContent: preRenderedContent,
          }),
        );
      });
    });
  });
});
