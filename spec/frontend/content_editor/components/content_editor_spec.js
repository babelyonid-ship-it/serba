import { GlAlert, GlLink, GlSprintf, GlLoadingIcon } from '@gitlab/ui';
import { EditorContent, Editor } from '@tiptap/vue-2';
import { markRaw, nextTick } from 'vue';
import * as Y from 'yjs';
import { Awareness } from 'y-protocols/awareness';
import MockAdapter from 'axios-mock-adapter';
import axios from '~/lib/utils/axios_utils';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { iframeProviders } from 'helpers/iframe_providers';
import { CONTENT_EDITOR_PASTE } from '~/vue_shared/constants';
import markdownEditorEventHub from '~/vue_shared/components/markdown/eventhub';
import ContentEditor from '~/content_editor/components/content_editor.vue';
import { ContentEditor as ContentEditorService } from '~/content_editor/services/content_editor';
import ContentEditorAlert from '~/content_editor/components/content_editor_alert.vue';
import ContentEditorProvider from '~/content_editor/components/content_editor_provider.vue';
import EditorStateObserver from '~/content_editor/components/editor_state_observer.vue';
import CodeBlockBubbleMenu from '~/content_editor/components/bubble_menus/code_block_bubble_menu.vue';
import IframeInsertBubbleMenu from '~/content_editor/components/bubble_menus/iframe_insert_bubble_menu.vue';
import AlertBubbleMenu from '~/content_editor/components/bubble_menus/alert_bubble_menu.vue';
import LinkBubbleMenu from '~/content_editor/components/bubble_menus/link_bubble_menu.vue';
import MediaBubbleMenu from '~/content_editor/components/bubble_menus/media_bubble_menu.vue';
import ReferenceBubbleMenu from '~/content_editor/components/bubble_menus/reference_bubble_menu.vue';
import FormattingToolbar from '~/content_editor/components/formatting_toolbar.vue';
import waitForPromises from 'helpers/wait_for_promises';
import { KEYDOWN_EVENT } from '~/content_editor/constants';
import EditorModeSwitcher from '~/vue_shared/components/markdown/editor_mode_switcher.vue';
import { HTTP_STATUS_OK } from '~/lib/utils/http_status';
import { mockChainedCommands } from '../test_utils';

describe('ContentEditor', () => {
  let wrapper;
  let renderMarkdown;
  let mock;
  const uploadsPath = '/uploads';

  const findEditorElement = () => wrapper.findByTestId('content-editor');
  const findEditorContent = () => wrapper.findComponent(EditorContent);
  const findEditorStateObserver = () => wrapper.findComponent(EditorStateObserver);
  const findLoadingIndicator = () => wrapper.findComponent(GlLoadingIcon);
  const findContentEditorAlert = () => wrapper.findComponent(ContentEditorAlert);
  const findEditorDom = () => findEditorContent().props('editor').view.dom;
  const createWrapper = ({ markdown, autofocus, ...props } = {}) => {
    wrapper = shallowMountExtended(ContentEditor, {
      propsData: {
        renderMarkdown,
        markdownDocsPath: '/docs/markdown',
        uploadsPath,
        markdown,
        autofocus,
        placeholder: 'Enter some text here...',
        ...props,
      },
      stubs: {
        EditorStateObserver,
        ContentEditorProvider,
        ContentEditorAlert,
        GlLink,
        GlSprintf,
      },
    });
  };

  beforeEach(() => {
    mock = new MockAdapter(axios);
    // ignore /-/emojis requests
    mock.onGet().reply(HTTP_STATUS_OK, []);

    renderMarkdown = jest.fn();
  });

  afterEach(() => {
    mock.restore();
  });

  describe('manual resize', () => {
    const press = () =>
      document.dispatchEvent(new MouseEvent('mousedown', { clientX: 198, clientY: 198 }));

    const start = () => {
      createWrapper();
      const editor = findEditorDom();
      const field = document.createElement('div');
      field.className = 'js-editor';
      field.append(editor);
      const measure = jest
        .spyOn(editor, 'getBoundingClientRect')
        .mockReturnValue({ right: 200, bottom: 200 });

      return { editor, field, measure };
    };

    it('stops measuring the editor after it is removed', async () => {
      const { editor, field, measure } = start();
      await waitForPromises();
      Object.defineProperty(editor, 'offsetHeight', { value: 240 });
      press();
      expect(measure).toHaveBeenCalled();
      document.dispatchEvent(new MouseEvent('mouseup'));
      expect(field.dataset.gfmEditorMinHeight).toBe('240px');

      wrapper.destroy();
      measure.mockClear();
      press();

      expect(measure).not.toHaveBeenCalled();
    });

    it('ignores the end of a drag after the editor is removed', async () => {
      const { field } = start();
      field.dataset.gfmEditorMinHeight = '180px';
      await waitForPromises();
      press();
      expect(field.dataset.gfmEditorMinHeight).not.toBe('180px');
      wrapper.destroy();

      field.dataset.gfmEditorMinHeight = '240px';
      document.dispatchEvent(new MouseEvent('mouseup'));

      expect(field.dataset.gfmEditorMinHeight).toBe('240px');
    });

    it('skips resize setup if the editor is removed during initialization', async () => {
      const { measure } = start();
      wrapper.destroy();
      await waitForPromises();

      measure.mockClear();
      press();

      expect(measure).not.toHaveBeenCalled();
    });
  });

  describe('initialized event', () => {
    beforeEach(() => {
      createWrapper();
    });

    describe('before the tiptap editor is created', () => {
      it('does not emit initialized', () => {
        expect(wrapper.emitted('initialized')).toBeUndefined();
      });
    });

    describe('when the tiptap editor is created', () => {
      beforeEach(() => {
        jest.runOnlyPendingTimers();
      });

      it('emits initialized', () => {
        expect(wrapper.emitted('initialized')).toHaveLength(1);
      });
    });
  });

  it('renders EditorContent component and provides tiptapEditor instance', async () => {
    const markdown = 'hello world';

    createWrapper({ markdown });

    renderMarkdown.mockResolvedValueOnce({ body: markdown });

    await nextTick();

    const editorContent = findEditorContent();

    expect(editorContent.props().editor).toBeInstanceOf(Editor);
    expect(editorContent.classes()).toContain('md');
  });

  it('allows setting the tiptap editor to autofocus', async () => {
    createWrapper({ autofocus: 'start' });

    await nextTick();

    expect(findEditorContent().props().editor.options.autofocus).toBe('start');
  });

  it('renders ContentEditorProvider component', () => {
    createWrapper();

    expect(wrapper.findComponent(ContentEditorProvider).exists()).toBe(true);
  });

  it('renders toolbar component', () => {
    createWrapper();

    expect(wrapper.findComponent(FormattingToolbar).exists()).toBe(true);
  });

  it('displays an attachment button', () => {
    createWrapper();

    expect(wrapper.findComponent(FormattingToolbar).props().hideAttachmentButton).toBe(false);
  });

  it('hides the attachment button if attachments are disabled', () => {
    createWrapper({ disableAttachments: true });

    expect(wrapper.findComponent(FormattingToolbar).props().hideAttachmentButton).toBe(true);
  });

  it('shows the footer', () => {
    createWrapper({ disableAttachments: true });

    expect(wrapper.findByTestId('content-editor-footer').exists()).toBe(true);
  });

  it('does not show the immersive class', () => {
    createWrapper();

    expect(wrapper.findByTestId('content-editor-container').classes()).not.toContain('immersive');
  });

  describe('when setting initial content', () => {
    it('displays loading indicator', async () => {
      createWrapper();

      await nextTick();

      expect(findLoadingIndicator().exists()).toBe(true);
    });

    it('emits loading event', async () => {
      createWrapper();

      await nextTick();

      expect(wrapper.emitted('loading')).toHaveLength(1);
    });

    describe('succeeds', () => {
      beforeEach(async () => {
        renderMarkdown.mockResolvedValueOnce({ body: '' });

        createWrapper({ markdown: '' });
        await nextTick();
      });

      it('hides loading indicator', async () => {
        await nextTick();
        expect(findLoadingIndicator().exists()).toBe(false);
      });

      it('shows placeholder text', () => {
        expect(wrapper.text()).toContain('Enter some text here...');
      });
    });

    it('ignores a failed render after the editor is removed', async () => {
      renderMarkdown.mockRejectedValueOnce(new Error());
      createWrapper({ markdown: 'hello world' });
      const setEditable = jest.spyOn(ContentEditorService.prototype, 'setEditable');
      wrapper.destroy();
      setEditable.mockClear();

      await waitForPromises();

      expect(setEditable).not.toHaveBeenCalled();
    });

    describe('fails', () => {
      beforeEach(async () => {
        renderMarkdown.mockRejectedValueOnce(new Error());

        createWrapper({ markdown: 'hello world' });
        await nextTick();
      });

      it('sets the content editor as read only', async () => {
        await nextTick();

        expect(findEditorContent().props().editor.isEditable).toBe(false);
      });

      it('hides loading indicator', async () => {
        await nextTick();

        expect(findLoadingIndicator().exists()).toBe(false);
      });

      it('displays error alert indicating that the content editor failed to load', () => {
        expect(findContentEditorAlert().text()).toContain(
          'An error occurred while trying to render the rich text editor. Please try again.',
        );
      });

      describe('when clicking the retry button in the loading error alert and loading succeeds', () => {
        beforeEach(async () => {
          renderMarkdown.mockResolvedValueOnce({ body: 'hello markdown' });
          await wrapper.findComponent(GlAlert).vm.$emit('primary-action');
        });

        it('hides the loading error alert', () => {
          expect(findContentEditorAlert().text()).toBe('');
        });

        it('sets the content editor as writable', async () => {
          await nextTick();

          expect(findEditorContent().props().editor.isEditable).toBe(true);
        });
      });
    });
  });

  describe('when loading markdown', () => {
    let setSerializedContent;

    const findTiptapEditor = () => findEditorContent().props('editor');

    beforeEach(async () => {
      renderMarkdown.mockResolvedValue({ body: '<p>hello</p>' });
      setSerializedContent = jest.spyOn(ContentEditorService.prototype, 'setSerializedContent');

      createWrapper({ markdown: 'hello' });
      await waitForPromises();
    });

    it('loads the initial markdown outside the undo history', () => {
      expect(setSerializedContent).toHaveBeenCalledTimes(1);
      expect(setSerializedContent.mock.calls[0]).toEqual(['hello', undefined]);
    });

    it('loads a changed markdown prop as an undoable replacement', async () => {
      await wrapper.setProps({ markdown: 'replaced' });

      expect(setSerializedContent).toHaveBeenCalledWith('replaced', { addToHistory: true });
    });

    describe('when a changed markdown prop fails to load and Retry succeeds', () => {
      beforeEach(async () => {
        renderMarkdown.mockRejectedValueOnce(new Error());
        await wrapper.setProps({ markdown: 'replaced' });
        await waitForPromises();

        renderMarkdown.mockResolvedValueOnce({ body: '<p>replaced</p>' });
        await wrapper.findComponent(GlAlert).vm.$emit('primary-action');
        await waitForPromises();
      });

      it('loads the replacement as undoable on both attempts', () => {
        expect(setSerializedContent.mock.calls).toEqual([
          ['hello', undefined],
          ['replaced', { addToHistory: true }],
          ['replaced', { addToHistory: true }],
        ]);
      });

      it('restores the previous content after undo is pressed', () => {
        const tiptapEditor = findTiptapEditor();

        expect(tiptapEditor.state.doc.textContent).toBe('replaced');

        expect(tiptapEditor.commands.undo()).toBe(true);
        expect(tiptapEditor.state.doc.textContent).toBe('hello');

        expect(tiptapEditor.commands.undo()).toBe(false);
      });
    });
  });

  describe('when focused event is emitted', () => {
    beforeEach(async () => {
      createWrapper();

      findEditorStateObserver().vm.$emit('focus');

      await nextTick();
    });

    it('adds is-focused class', () => {
      expect(findEditorElement().classes()).toContain('is-focused');
    });

    describe('when blur event is emitted', () => {
      beforeEach(async () => {
        findEditorStateObserver().vm.$emit('blur');
        await nextTick();
      });

      it('removes is-focused class', () => {
        expect(findEditorElement().classes()).not.toContain('is-focused');
      });
    });

    it('hides placeholder text', () => {
      expect(wrapper.text()).not.toContain('Enter some text here...');
    });

    it('emits focus event', () => {
      expect(wrapper.emitted('focus')).toHaveLength(1);
    });

    describe('when editorStateObserver emits blur event', () => {
      beforeEach(async () => {
        findEditorStateObserver().vm.$emit('blur');
        await nextTick();
      });

      it('emits blur event', () => {
        expect(wrapper.emitted('blur')).toHaveLength(1);
      });
    });
  });
  describe('when editorStateObserver emits doc-update event', () => {
    let markdown;

    beforeEach(async () => {
      markdown = 'Loaded content';

      renderMarkdown.mockResolvedValueOnce({ body: markdown });

      createWrapper({ markdown: 'initial content' });

      await nextTick();
      await waitForPromises();

      findEditorStateObserver().vm.$emit('doc-update');
    });

    it('emits change event with the latest markdown', () => {
      expect(wrapper.emitted('change')).toEqual([[{ markdown }]]);
    });

    it('hides the placeholder text', () => {
      expect(wrapper.text()).not.toContain('Enter some text here...');
    });
  });

  const createCollaborationProvider = (whenSynced = Promise.resolve({ seed: false })) => {
    const doc = new Y.Doc();

    return markRaw({
      doc,
      awareness: new Awareness(doc),
      whenSynced,
      seed: jest.fn(),
      seeded: false,
    });
  };

  it('skips the seed listener if synchronization finishes after removal', async () => {
    let finishSync;
    const whenSynced = new Promise((resolve) => {
      finishSync = resolve;
    });
    const collaborationProvider = createCollaborationProvider(whenSynced);
    createWrapper({ markdown: 'Saved page', collaborationProvider });
    wrapper.destroy();

    const listen = jest.spyOn(collaborationProvider.doc, 'on');
    finishSync({ seed: false });
    await waitForPromises();

    expect(listen).not.toHaveBeenCalledWith('update', expect.any(Function));
  });

  describe('when collaborating', () => {
    let collaborationProvider;

    beforeEach(async () => {
      collaborationProvider = createCollaborationProvider();
      createWrapper({ markdown: 'Saved page', collaborationProvider });

      await waitForPromises();
    });

    it('does not report or expose the document before it is seeded', () => {
      findEditorStateObserver().vm.$emit('doc-update');

      expect(wrapper.emitted('change')).toBeUndefined();
      expect(wrapper.vm.getSerializedContent()).toBeNull();
    });

    it('stays read-only and loading until the seed arrives', async () => {
      expect(findEditorContent().props('editor').isEditable).toBe(false);
      expect(findLoadingIndicator().exists()).toBe(true);

      collaborationProvider.seeded = true;
      collaborationProvider.doc.getMap('seed').set('complete', true);
      await nextTick();

      expect(findEditorContent().props('editor').isEditable).toBe(true);
      expect(findLoadingIndicator().exists()).toBe(false);
    });

    it('reports and exposes a seeded document, including an empty one', () => {
      collaborationProvider.seeded = true;
      findEditorStateObserver().vm.$emit('doc-update');

      expect(wrapper.emitted('change')).toEqual([[{ markdown: '' }]]);
      expect(wrapper.vm.getSerializedContent()).toBe('');
    });
  });

  describe('when editorStateObserver emits keydown event', () => {
    it('bubbles up event', () => {
      const event = new Event('keydown');

      createWrapper();

      findEditorStateObserver().vm.$emit(KEYDOWN_EVENT, event);
      expect(wrapper.emitted(KEYDOWN_EVENT)).toEqual([[event]]);
    });
  });

  it.each`
    name           | component
    ${'alert'}     | ${AlertBubbleMenu}
    ${'link'}      | ${LinkBubbleMenu}
    ${'media'}     | ${MediaBubbleMenu}
    ${'codeBlock'} | ${CodeBlockBubbleMenu}
    ${'reference'} | ${ReferenceBubbleMenu}
  `('renders $name bubble menu', ({ component }) => {
    createWrapper();

    expect(wrapper.findComponent(component).exists()).toBe(true);
  });

  describe('when iframe rendering is enabled', () => {
    beforeEach(() => {
      window.gon = {
        iframe_rendering_providers: iframeProviders(),
      };

      createWrapper();
    });

    it('renders the iframe insert bubble menu', () => {
      expect(wrapper.findComponent(IframeInsertBubbleMenu).exists()).toBe(true);
    });
  });

  describe('when iframe rendering is disabled', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('does not render the iframe insert bubble menu', () => {
      expect(wrapper.findComponent(IframeInsertBubbleMenu).exists()).toBe(false);
    });
  });

  it('renders an editor mode dropdown', () => {
    createWrapper();

    expect(wrapper.findComponent(EditorModeSwitcher).exists()).toBe(true);
  });

  describe('when the editor mode dropdown switches', () => {
    beforeEach(() => {
      createWrapper();
      wrapper.findComponent(EditorModeSwitcher).vm.$emit('switch');
    });

    it('emits `enable-markdown-editor`', () => {
      expect(wrapper.emitted('enable-markdown-editor')).toEqual([[]]);
    });
  });

  describe('when CONTENT_EDITOR_PASTE event is emitted', () => {
    let commands;

    beforeEach(async () => {
      const markdown = 'hello world';
      createWrapper({ markdown });
      renderMarkdown.mockResolvedValueOnce({ body: markdown });
      await waitForPromises();
      const editorContent = findEditorContent();
      commands = mockChainedCommands(editorContent.props('editor'), [
        'focus',
        'pasteContent',
        'run',
      ]);
      markdownEditorEventHub.$emit(CONTENT_EDITOR_PASTE, 'Paste content');
      await waitForPromises();
    });

    it('pastes content', () => {
      expect(commands.focus).toHaveBeenCalled();
      expect(commands.pasteContent).toHaveBeenCalledWith('Paste content');
      expect(commands.run).toHaveBeenCalled();
    });
  });

  describe('aria attributes', () => {
    describe('when no ariaLabel prop is provided', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('uses the default aria-label', () => {
        expect(findEditorDom().getAttribute('aria-label')).toBe('Rich text editor');
      });
    });

    it('uses the provided ariaLabel prop', () => {
      createWrapper({ ariaLabel: 'Description' });

      expect(findEditorDom().getAttribute('aria-label')).toBe('Description');
    });

    describe('when ariaLabelledBy prop is provided', () => {
      beforeEach(() => {
        createWrapper({ ariaLabelledBy: 'my-label-id' });
      });

      it('uses aria-labelledby', () => {
        expect(findEditorDom().getAttribute('aria-labelledby')).toBe('my-label-id');
        expect(findEditorDom().hasAttribute('aria-label')).toBe(false);
      });
    });

    describe('when ariaDescribedBy prop is provided with ariaLabelledBy', () => {
      beforeEach(() => {
        createWrapper({ ariaLabelledBy: 'my-label-id', ariaDescribedBy: 'my-desc-id' });
      });

      it('uses aria-describedby', () => {
        expect(findEditorDom().getAttribute('aria-labelledby')).toBe('my-label-id');
        expect(findEditorDom().getAttribute('aria-describedby')).toBe('my-desc-id');
      });
    });

    describe('when ariaLabelledBy is not provided', () => {
      beforeEach(() => {
        createWrapper({ ariaLabel: 'Description', ariaDescribedBy: 'my-desc-id' });
      });

      it('uses aria-describedby with aria-label fallback', () => {
        expect(findEditorDom().getAttribute('aria-label')).toBe('Description');
        expect(findEditorDom().getAttribute('aria-describedby')).toBe('my-desc-id');
        expect(findEditorDom().hasAttribute('aria-labelledby')).toBe(false);
      });
    });

    it('updates aria attributes reactively after props change', async () => {
      createWrapper({ ariaLabel: 'Initial label' });

      expect(findEditorDom().getAttribute('aria-label')).toBe('Initial label');

      await wrapper.setProps({ ariaLabel: 'Updated label' });
      await nextTick();

      expect(findEditorDom().getAttribute('aria-label')).toBe('Updated label');
    });

    it('removes the stale aria-label after switching to aria-labelledby after mount', async () => {
      createWrapper({ ariaLabel: 'Description' });

      expect(findEditorDom().getAttribute('aria-label')).toBe('Description');
      expect(findEditorDom().hasAttribute('aria-labelledby')).toBe(false);

      await wrapper.setProps({ ariaLabel: '', ariaLabelledBy: 'work-item-description-label' });
      await nextTick();

      expect(findEditorDom().getAttribute('aria-labelledby')).toBe('work-item-description-label');
      expect(findEditorDom().hasAttribute('aria-label')).toBe(false);
    });
  });

  describe('when the thread participants change', () => {
    let update;

    beforeEach(async () => {
      update = jest.spyOn(ContentEditorService.prototype, 'updateThreadParticipants');
      createWrapper({ threadParticipants: ['arlie'] });
      await wrapper.setProps({ threadParticipants: ['deloras', 'arlie'] });
    });

    it('updates the thread participants', () => {
      expect(update).toHaveBeenCalledWith(['deloras', 'arlie']);
    });
  });

  describe('immersive mode', () => {
    beforeEach(() => {
      createWrapper({ immersive: true });
    });

    it('does show the immersive class', () => {
      expect(wrapper.findByTestId('content-editor-container').classes()).toContain('immersive');
    });

    it('removes relative positioning, so it can be positioned by the parent', () => {
      expect(wrapper.findByTestId('content-editor-container').classes()).not.toContain(
        'gl-relative',
      );
    });

    it('has a sticky header', () => {
      expect(wrapper.findByTestId('content-editor-header').classes()).toContain('gl-sticky');
    });

    it('hides the footer', () => {
      expect(wrapper.findByTestId('content-editor-footer').exists()).toBe(false);
    });

    it('renders an editor mode dropdown', () => {
      expect(wrapper.findComponent(EditorModeSwitcher).exists()).toBe(true);
    });
  });

  describe.each([true, false])('when readableWidth is %s', (readableWidth) => {
    beforeEach(async () => {
      createWrapper({ markdown: '', readableWidth });
      await nextTick();
    });

    it('sets the readable width class on the editable element accordingly', () => {
      expect(findEditorDom().classList.contains('md-readable-width')).toBe(readableWidth);
    });

    it('places the placeholder in the readable text column accordingly', () => {
      expect(wrapper.find('.placeholder').classes('md-readable-width-column')).toBe(readableWidth);
    });

    it('insets the formatting toolbar to the readable text column accordingly', () => {
      expect(wrapper.findComponent(FormattingToolbar).classes('md-readable-width-inset')).toBe(
        readableWidth,
      );
    });
  });
});
