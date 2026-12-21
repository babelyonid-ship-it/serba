import tippy from 'tippy.js';
import { Plugin as MockPMPlugin } from '@tiptap/pm/state';
import { initEmojiMock, clearEmojiMock } from 'helpers/emoji';
import waitForPromises from 'helpers/wait_for_promises';
import Suggestions from '~/content_editor/extensions/suggestions';
import { MEMBER_COMMAND } from '~/lib/utils/member_commands';
import {
  findDuoCodeReviewLevelQuery,
  isDuoCodeReviewLevelEnabled,
} from 'ee_else_ce/content_editor/services/duo_code_review_levels';

import { createTestEditor } from '../test_utils';

jest.mock('@tiptap/suggestion', () => {
  const captured = [];
  const mock = (config) => {
    captured.push(config);
    return new MockPMPlugin({ props: { items: config.items } });
  };
  mock.getCaptured = () => captured;
  mock.findSuggestionMatch = jest.requireActual('@tiptap/suggestion').findSuggestionMatch;
  return mock;
});

jest.mock('tippy.js');
jest.mock('ee_else_ce/content_editor/services/duo_code_review_levels', () => ({
  findDuoCodeReviewLevelQuery: jest.fn().mockReturnValue(''),
  isDuoCodeReviewLevelEnabled: jest.fn().mockReturnValue(true),
}));

describe('content_editor/extensions/suggestions', () => {
  let editor;
  let searchMock;

  const buildEditorWithExtension = (
    autocompleteResults,
    { serialized = '/command', threadParticipants = [] } = {},
  ) => {
    searchMock = jest.fn().mockImplementation(() => Promise.resolve(autocompleteResults));

    const mockAutocompleteHelper = {
      getDataSource: jest.fn().mockReturnValue({ search: searchMock }),
      threadParticipants,
    };

    const serializer = { serialize: jest.fn().mockReturnValue(serialized) };

    editor = createTestEditor({
      extensions: [
        Suggestions.configure({ autocompleteHelper: mockAutocompleteHelper, serializer }),
      ],
    });
  };

  const mockEditorCtx = (references = []) => ({
    state: {
      doc: {
        slice: jest.fn().mockReturnValue({ content: {} }),
        descendants: (callback) => references.forEach((reference) => callback(reference)),
      },
      selection: { to: 10 },
    },
    isActive: jest.fn().mockReturnValue(false),
  });

  const getItemsForChar = (char) => {
    const SuggestionMock = jest.requireMock('@tiptap/suggestion');
    const config = SuggestionMock.getCaptured().find((c) => c.char === char);
    if (!config) throw new Error(`Suggestion config for "${char}" not captured`);
    return config.items;
  };

  const getSlashItems = () => getItemsForChar('/');
  const getAtItems = () => getItemsForChar('@');

  const userReference = (text) => ({
    type: { name: 'reference' },
    attrs: { referenceType: 'user', text },
  });

  afterEach(() => {
    const SuggestionMock = jest.requireMock('@tiptap/suggestion');
    SuggestionMock.getCaptured().length = 0;

    editor.destroy();
  });

  describe('quick actions alphabetical sorting', () => {
    it('sorts quick action commands alphabetically by name', async () => {
      buildEditorWithExtension([
        { name: 'zebra', description: 'Zebra command' },
        { name: 'alpha', description: 'Alpha command' },
        { name: 'beta', description: 'Beta command' },
      ]);

      const items = getSlashItems();
      const result = await items({ query: '', editor: mockEditorCtx() });

      expect(result.map((r) => r.name)).toEqual(['alpha', 'beta', 'zebra']);
    });

    it('places null/undefined names at the end, preserving order among them', async () => {
      buildEditorWithExtension([
        { name: 'zebra', description: 'Zebra command' },
        { name: null, description: 'Null command' },
        { name: 'alpha', description: 'Alpha command' },
        { name: undefined, description: 'Undefined command' },
      ]);

      const items = getSlashItems();
      const result = await items({ query: '', editor: mockEditorCtx() });

      expect(result.map((r) => r.name)).toEqual(['alpha', 'zebra', null, undefined]);
    });

    describe('when query is present', () => {
      let result;

      beforeEach(async () => {
        buildEditorWithExtension([
          { name: 'beta', description: 'Beta command' },
          { name: 'alpha', description: 'Alpha command' },
          { name: 'zebra', description: 'Zebra command' },
        ]);

        const items = getSlashItems();
        result = await items({ query: 'a', editor: mockEditorCtx() });
      });

      it('does not re-sort and preserves data source order', () => {
        expect(result.map((r) => r.name)).toEqual(['beta', 'alpha', 'zebra']);
      });
    });
  });

  describe('inserting a quick action', () => {
    const insertCommand = (text, params = []) => {
      const SuggestionMock = jest.requireMock('@tiptap/suggestion');
      const { command } = SuggestionMock.getCaptured().find((c) => c.char === '/');
      const insertContentAt = jest.fn().mockReturnValue({ run: jest.fn() });
      const tiptapEditor = {
        state: { doc: { content: { size: 1 }, textBetween: () => '' } },
        chain: () => ({ focus: () => ({ insertContentAt }) }),
      };

      command({ editor: tiptapEditor, range: { from: 0, to: 1 }, props: { text, params } });

      return insertContentAt.mock.calls[0][1];
    };

    it.each(Object.values(MEMBER_COMMAND))('opens the user list after "%s"', (text) => {
      buildEditorWithExtension([]);

      expect(insertCommand(text)).toContainEqual({ type: 'text', text: ' @' });
    });

    it.each(['/unlink', '/relate'])('opens the item list after "%s"', (text) => {
      buildEditorWithExtension([]);

      expect(insertCommand(text, ['<#item | group/project#item | item URL>'])).toContainEqual({
        type: 'text',
        text: ' #',
      });
    });

    it.each(['/unlink', '/relate'])(
      'does not insert a prefix after "%s" for a merge request',
      (text) => {
        buildEditorWithExtension([]);

        expect(
          insertCommand(text, [
            '<!merge_request | group/project!merge_request | merge request URL>',
          ]),
        ).toContainEqual({ type: 'text', text: ' ' });
      },
    );

    it.each(['/duplicate', '/blocks'])('does not insert a prefix after "%s"', (text) => {
      buildEditorWithExtension([]);

      expect(insertCommand(text, ['<#item | group/project#item | item URL>'])).toContainEqual({
        type: 'text',
        text: ' ',
      });
    });
  });

  describe('prioritizing already-mentioned users', () => {
    it('passes usernames mentioned in the document to the data source', async () => {
      buildEditorWithExtension([], { serialized: '/request_review @' });

      const items = getAtItems();
      await items({
        query: '',
        editor: mockEditorCtx([
          userReference('@deloras'),
          { type: { name: 'reference' }, attrs: { referenceType: 'issue', text: '#1' } },
          userReference('@arlie'),
        ]),
      });

      expect(searchMock).toHaveBeenCalledWith('/request_review', '', {
        mentioned: ['deloras', 'arlie'],
        threadParticipants: [],
        onRefine: expect.any(Function),
      });
    });

    it('passes mentions to the data source for a plain @', async () => {
      buildEditorWithExtension([], { serialized: '@' });

      const items = getAtItems();
      await items({ query: '', editor: mockEditorCtx([userReference('@deloras')]) });

      expect(searchMock).toHaveBeenCalledWith(undefined, '', {
        mentioned: ['deloras'],
        threadParticipants: [],
        onRefine: expect.any(Function),
      });
    });

    it('passes the thread participants to the user data source', async () => {
      buildEditorWithExtension([], { serialized: '@', threadParticipants: ['arlie'] });

      const items = getAtItems();
      await items({ query: '', editor: mockEditorCtx() });

      expect(searchMock).toHaveBeenCalledWith(
        undefined,
        '',
        expect.objectContaining({ threadParticipants: ['arlie'] }),
      );
    });
  });

  describe('user suggestions with an empty query', () => {
    it('keeps the data source order so the author and participants stay first', async () => {
      buildEditorWithExtension(
        [
          { username: 'milissa', name: 'Maddie Witting' },
          { username: 'root', name: 'Administrator' },
          { username: 'iluminada.wiegand', name: 'Estefana Harvey' },
        ],
        { serialized: '@' },
      );

      const items = getAtItems();
      const result = await items({ query: '', editor: mockEditorCtx() });

      expect(result.map((r) => r.username)).toEqual(['milissa', 'root', 'iluminada.wiegand']);
    });
  });

  describe('emoji autocomplete preference', () => {
    const capturedChars = () =>
      jest
        .requireMock('@tiptap/suggestion')
        .getCaptured()
        .map((c) => c.char);

    describe('when the preference is enabled', () => {
      beforeEach(() => {
        window.gon = { emoji_autocomplete_enabled: true };
        buildEditorWithExtension([]);
      });

      it('registers the emoji suggestion', () => {
        expect(capturedChars()).toContain(':');
      });
    });

    describe('when the preference is unset', () => {
      beforeEach(() => {
        window.gon = {};
        buildEditorWithExtension([]);
      });

      it('registers the emoji suggestion', () => {
        expect(capturedChars()).toContain(':');
      });
    });

    describe('when the preference is disabled', () => {
      beforeEach(() => {
        window.gon = { emoji_autocomplete_enabled: false };
        buildEditorWithExtension([]);
      });

      it('does not register the emoji suggestion', () => {
        expect(capturedChars()).not.toContain(':');
      });

      it('leaves other suggestions registered', () => {
        expect(capturedChars()).toContain('@');
        expect(capturedChars()).toContain('/');
        expect(capturedChars()).not.toContain(':');
      });
    });

    it('leaves the emoji search to the emoji popup', async () => {
      window.gon = { emoji_autocomplete_enabled: true };
      buildEditorWithExtension([{ emoji: { name: 'fire' } }]);

      const result = await getItemsForChar(':')({ query: 'fire', editor: mockEditorCtx() });

      expect(result).toEqual([]);
      expect(searchMock).not.toHaveBeenCalled();
    });
  });

  describe('trigger configuration', () => {
    const capturedConfigs = () => jest.requireMock('@tiptap/suggestion').getCaptured();

    beforeEach(() => {
      window.gon = { emoji_autocomplete_enabled: true };
      buildEditorWithExtension([]);
    });

    it('registers every trigger', () => {
      expect(capturedConfigs().map((c) => c.char)).toEqual([
        '@',
        '#',
        '[issue:',
        '[work_item:',
        '$',
        '~',
        '&',
        '[epic:',
        '!',
        '[vulnerability:',
        '*iteration:',
        '"',
        '%',
        '-',
        ':',
        '[[',
        '/',
      ]);
    });

    it('lets every query run across spaces', () => {
      expect(capturedConfigs().every((c) => c.allowSpaces)).toBe(true);
    });

    it('narrows the match on a leading space for every trigger', () => {
      expect(capturedConfigs().every((c) => c.findSuggestionMatch)).toBe(true);
    });

    describe('the trigger match', () => {
      const matchTrigger = (char, text) =>
        capturedConfigs()
          .find((c) => c.char === char)
          .findSuggestionMatch({
            char,
            allowSpaces: true,
            allowToIncludeChar: false,
            allowedPrefixes: [' '],
            startOfLine: false,
            $position: { pos: text.length + 1, nodeBefore: { isText: true, text } },
          });

      it.each`
        description                        | char   | text                 | query
        ${'the colon on its own'}          | ${':'} | ${':'}               | ${''}
        ${'a name being typed'}            | ${':'} | ${':smil'}           | ${'smil'}
        ${'a name followed by a space'}    | ${':'} | ${':smiling '}       | ${'smiling '}
        ${'a name with a space inside it'} | ${':'} | ${'a :smiling f'}    | ${'smiling f'}
        ${'a title being typed'}           | ${'!'} | ${'!Fix the'}        | ${'Fix the'}
        ${'a title with a space after it'} | ${'!'} | ${'!Fix the '}       | ${'Fix the '}
        ${'an issue title with spaces'}    | ${'#'} | ${'#login page bug'} | ${'login page bug'}
      `('keeps searching for $description', ({ char, text, query }) => {
        expect(matchTrigger(char, text)).toMatchObject({ query });
      });

      it.each`
        description                              | char   | text
        ${'a space right after the colon'}       | ${':'} | ${': '}
        ${'French spacing before a word'}        | ${':'} | ${'Statut : suite'}
        ${'a space right after the bang'}        | ${'!'} | ${'! '}
        ${'French spacing after an exclamation'} | ${'!'} | ${'Bonjour ! Comment'}
        ${'a space right after the tilde'}       | ${'~'} | ${'~ '}
        ${'a space right after the hash'}        | ${'#'} | ${'# '}
      `('stops searching on $description', ({ char, text }) => {
        expect(matchTrigger(char, text)).toBeNull();
      });
    });

    it('only requires quick actions to start the line', () => {
      const startOfLine = capturedConfigs()
        .filter((c) => c.startOfLine)
        .map((c) => c.char);

      expect(startOfLine).toEqual(['/']);
    });
  });

  describe('Duo Code Review level trigger', () => {
    it('inserts the picked level as plain text followed by a space', () => {
      buildEditorWithExtension([]);
      editor.commands.setContent('<p>-de</p>');

      const { command } = jest
        .requireMock('@tiptap/suggestion')
        .getCaptured()
        .find((c) => c.char === '-');
      command({ editor, range: { from: 1, to: 4 }, props: { text: '-standard' } });

      expect(editor.getJSON().content[0].content).toEqual([{ type: 'text', text: '-standard ' }]);
    });

    describe('when Duo Code Review levels are disabled', () => {
      beforeEach(() => {
        isDuoCodeReviewLevelEnabled.mockReturnValueOnce(false);
        buildEditorWithExtension([]);
      });

      it('is not registered', () => {
        expect(
          jest
            .requireMock('@tiptap/suggestion')
            .getCaptured()
            .map((c) => c.char),
        ).not.toContain('-');
      });
    });

    describe('when the line does not request a Duo review level', () => {
      let items;

      beforeEach(async () => {
        findDuoCodeReviewLevelQuery.mockReturnValueOnce(null);
        buildEditorWithExtension([{ name: 'lite' }, { name: 'standard' }], {
          serialized: '/request_review @alice -',
        });

        items = await getItemsForChar('-')({ query: '', editor: mockEditorCtx() });
      });

      it('lists nothing', () => {
        expect(findDuoCodeReviewLevelQuery).toHaveBeenCalledWith('/request_review @alice -');
        expect(items).toEqual([]);
        expect(searchMock).not.toHaveBeenCalled();
      });
    });

    it('keeps the levels in their Lite, Standard order', async () => {
      buildEditorWithExtension([{ name: 'lite' }, { name: 'standard' }], {
        serialized: '/request_review @GitLabDuo -',
      });

      const items = await getItemsForChar('-')({ query: '', editor: mockEditorCtx() });

      expect(items.map(({ name }) => name)).toEqual(['lite', 'standard']);
    });
  });

  describe('popup keyboard handling', () => {
    let handlers;
    let popup;
    let tippyOptions;
    let command;
    let editorDom;

    const emojiItem = {
      emoji: {
        name: 'smile',
        e: '😄',
        d: 'smiling face with open mouth and smiling eyes',
        u: '6.0',
      },
      fieldValue: 'smile',
    };

    const keyDownEvent = (key) => {
      const event = new KeyboardEvent('keydown', { key, bubbles: true, cancelable: true });
      jest.spyOn(event, 'stopPropagation');
      return event;
    };

    // Builds the popup with its items already known. The live plugin passes the loaded
    // items through onStart, which updates the same props on the rendered component.
    const openPopup = async ({ query, items }) => {
      handlers.onBeforeStart({
        editor: { view: { dom: editorDom } },
        clientRect: () => new DOMRect(0, 0, 100, 20),
        items,
        query,
        command,
      });
      await waitForPromises();
    };
    beforeEach(async () => {
      await initEmojiMock([
        { n: 'smile', c: 'Smileys & Emotion', e: '😄', d: 'smiling face', u: '6.0' },
      ]);
      popup = { setProps: jest.fn(), destroy: jest.fn(), hide: jest.fn() };
      tippy.mockImplementation((_, options) => {
        tippyOptions = options;
        return [popup];
      });
      command = jest.fn();
      editorDom = document.createElement('div');

      buildEditorWithExtension([]);

      const SuggestionMock = jest.requireMock('@tiptap/suggestion');
      handlers = SuggestionMock.getCaptured()
        .find((c) => c.char === ':')
        .render();
    });

    afterEach(() => {
      handlers.onExit();
      clearEmojiMock();
    });

    it('renders the dropdown component as the popup content', async () => {
      await openPopup({ query: '', items: [emojiItem] });

      expect(tippyOptions.content.classList).toContain('content-editor-suggestions-dropdown');
    });

    it('keeps suggestion context off the popup element', async () => {
      await openPopup({ query: '', items: [emojiItem] });

      const contextAttributes = ['nodeType', 'nodeProps', 'items', 'char', 'loading'];
      expect(contextAttributes.filter((name) => tippyOptions.content.hasAttribute(name))).toEqual(
        [],
      );
    });

    it('renders the listbox controlled by the editor before a query is entered', async () => {
      editorDom.setAttribute('aria-controls', 'content-editor-suggestions');
      await openPopup({ query: '', items: [emojiItem] });

      expect(tippyOptions.content.querySelector('[role="listbox"]').id).toBe(
        editorDom.getAttribute('aria-controls'),
      );
    });

    it('renders category headings in the emoji popup', async () => {
      await openPopup({ query: 'smi', items: [emojiItem] });
      expect(tippyOptions.content.textContent).toContain('Smileys & Emotion');
    });

    describe('Escape', () => {
      it('hides the popup and stops the key from reaching the surrounding page', async () => {
        await openPopup({ query: '', items: [emojiItem] });
        const event = keyDownEvent('Escape');

        expect(handlers.onKeyDown({ event })).toBe(true);
        expect(popup.hide).toHaveBeenCalledTimes(1);
        expect(event.stopPropagation).toHaveBeenCalledTimes(1);
      });

      it('lets a second Escape through once the popup is hidden', async () => {
        await openPopup({ query: '', items: [emojiItem] });
        handlers.onKeyDown({ event: keyDownEvent('Escape') });
        tippyOptions.onHide();

        const event = keyDownEvent('Escape');

        expect(handlers.onKeyDown({ event })).toBe(false);
        expect(event.stopPropagation).not.toHaveBeenCalled();
      });
    });

    describe.each(['Enter', 'Tab'])('%s', (key) => {
      it('lets the key through and hides the popup while no item is highlighted', async () => {
        await openPopup({ query: '', items: [emojiItem] });
        const event = keyDownEvent(key);

        expect(handlers.onKeyDown({ event })).toBe(false);
        expect(command).not.toHaveBeenCalled();
        expect(popup.hide).toHaveBeenCalledTimes(1);
        expect(event.stopPropagation).not.toHaveBeenCalled();
      });

      describe('when the query matched', () => {
        let event;

        beforeEach(async () => {
          await openPopup({ query: 'smi', items: [emojiItem] });
          event = keyDownEvent(key);
        });

        it('inserts the highlighted item', () => {
          expect(handlers.onKeyDown({ event })).toBe(true);
          expect(command).toHaveBeenCalledWith(
            expect.objectContaining({ text: '😄', name: 'smile' }),
          );
          expect(popup.hide).not.toHaveBeenCalled();
        });
      });
    });

    it('clears aria-activedescendant on hide without setting aria-expanded', async () => {
      await openPopup({ query: 'smi', items: [emojiItem] });
      expect(editorDom.hasAttribute('aria-expanded')).toBe(false);
      expect(editorDom.getAttribute('aria-activedescendant')).toContain('smile');
      tippyOptions.onHide();
      await waitForPromises();
      expect(editorDom.hasAttribute('aria-expanded')).toBe(false);
      expect(editorDom.hasAttribute('aria-activedescendant')).toBe(false);
    });

    it('ignores every key once the popup is hidden', async () => {
      await openPopup({ query: 'smi', items: [emojiItem] });
      tippyOptions.onHide();

      expect(handlers.onKeyDown({ event: keyDownEvent('Enter') })).toBe(false);
      expect(command).not.toHaveBeenCalled();
    });

    describe.each(['Escape', 'Enter'])('when %s is pressed in a popup that was hidden', (key) => {
      const suggestion = { query: 'smi', items: [emojiItem] };

      beforeEach(async () => {
        await openPopup(suggestion);
        tippyOptions.onHide();
      });

      it('handles it again after a new suggestion starts', async () => {
        expect(handlers.onKeyDown({ event: keyDownEvent(key) })).toBe(false);
        expect(command).not.toHaveBeenCalled();

        handlers.onExit();
        await openPopup(suggestion);

        expect(handlers.onKeyDown({ event: keyDownEvent(key) })).toBe(true);
      });
    });

    describe('when callbacks run again after exit', () => {
      beforeEach(async () => {
        await openPopup({ query: 'smi', items: [emojiItem] });

        handlers.onExit();
        handlers.onExit();

        const props = {
          clientRect: () => new DOMRect(0, 0, 100, 20),
          items: [emojiItem],
          command,
        };
        handlers.onStart(props);
        handlers.onUpdate(props);
        handlers.onKeyDown({ event: keyDownEvent('Escape') });
      });

      it('leaves the popup untouched', () => {
        expect(handlers.onKeyDown({ event: keyDownEvent('Enter') })).toBe(false);
        expect(command).not.toHaveBeenCalled();
        expect(popup.destroy).toHaveBeenCalledTimes(1);
        expect(popup.setProps).not.toHaveBeenCalled();
        expect(popup.hide).not.toHaveBeenCalled();
      });
    });
  });

  describe('popup positioning', () => {
    it('tippy menu keyboard navigation prevents page scrolling on smaller viewports', () => {
      tippy.mockReturnValue([{ setProps: jest.fn(), destroy: jest.fn(), hide: jest.fn() }]);

      buildEditorWithExtension([]);

      const SuggestionMock = jest.requireMock('@tiptap/suggestion');
      const config = SuggestionMock.getCaptured().find((c) => c.char === '/');
      const handlers = config.render();

      handlers.onBeforeStart({
        editor: { view: { dom: document.createElement('div') } },
        clientRect: () => new DOMRect(0, 0, 100, 20),
        items: [],
        command: jest.fn(),
      });

      const tippyConfig = tippy.mock.calls[0][1];

      expect(tippyConfig).toMatchObject({
        placement: 'bottom-start',
        popperOptions: {
          modifiers: expect.arrayContaining([
            expect.objectContaining({
              name: 'flip',
              options: { fallbackPlacements: ['top-start'] },
            }),
            expect.objectContaining({
              name: 'preventOverflow',
              options: { boundary: 'clippingParents' },
            }),
          ]),
        },
      });
    });
  });
});
