import $ from 'jquery';
import AxiosMockAdapter from 'axios-mock-adapter';
import { HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import {
  insertMarkdownText,
  keypressNoteText,
  compositionStartNoteText,
  compositionEndNoteText,
  updateTextForToolbarBtn,
  resolveSelectedImage,
  repeatCodeBackticks,
  handlePasteModifications,
} from '~/lib/utils/text_markdown';
import '~/lib/utils/jquery_at_who';
import axios from '~/lib/utils/axios_utils';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';

describe('init markdown', () => {
  let mdArea;
  let textArea;
  let indentButton;
  let outdentButton;
  let axiosMock;

  let spyTextAreaInput;

  beforeAll(() => {
    setHTMLFixture(
      `<div class='md-area'>
        <textarea class="js-gfm-input"></textarea>
        <button data-md-command="indentLines" id="indentButton"></button>
        <button data-md-command="outdentLines" id="outdentButton"></button>
      </div>`,
    );
    mdArea = document.querySelector('.md-area');
    textArea = mdArea.querySelector('textarea');
    indentButton = mdArea.querySelector('#indentButton');
    outdentButton = mdArea.querySelector('#outdentButton');

    textArea.focus();

    spyTextAreaInput = jest.fn();
    textArea.addEventListener('input', spyTextAreaInput);

    // needed for the underlying insertText to work
    document.execCommand = jest.fn(() => false);
  });

  beforeEach(() => {
    axiosMock = new AxiosMockAdapter(axios);
  });

  afterEach(() => {
    axiosMock.restore();
  });

  afterAll(() => {
    resetHTMLFixture();
  });

  describe('insertMarkdownText', () => {
    it('will not error if selected text is a number', () => {
      const selected = 2;

      insertMarkdownText({
        textArea,
        text: '2',
        tag: '*',
        blockTag: null,
        selected,
        wrap: false,
      });

      expect(spyTextAreaInput).toHaveBeenCalled();
      expect(textArea.value).toBe('*2');
    });

    it('will not do anything if tag, blockTag, and selected are falsey', () => {
      insertMarkdownText({
        textArea,
        text: 'lorem ipsum',
        tab: '',
        blockTag: '',
        selected: '',
        wrap: false,
      });

      expect(spyTextAreaInput).not.toHaveBeenCalled();
    });
  });

  describe('textArea', () => {
    describe('without selection', () => {
      it('inserts the tag on an empty line', () => {
        const initialValue = '';

        textArea.value = initialValue;
        textArea.selectionStart = 0;
        textArea.selectionEnd = 0;

        insertMarkdownText({
          textArea,
          text: textArea.value,
          tag: '- ',
          blockTag: null,
          selected: '',
          wrap: false,
        });

        expect(textArea.value).toEqual(`${initialValue}- `);
      });

      it('inserts dollar signs correctly', () => {
        const initialValue = '';

        textArea.value = initialValue;
        textArea.selectionStart = 0;
        textArea.selectionEnd = 0;

        insertMarkdownText({
          textArea,
          text: textArea.value,
          tag: '```suggestion:-0+0\n{text}\n```',
          blockTag: true,
          selected: '# Does not parse the `$` currently.',
          wrap: false,
        });

        expect(textArea.value).toContain('# Does not parse the `$` currently.');
      });

      it('inserts the tag on a new line if the current one is not empty', () => {
        const initialValue = 'some text';

        textArea.value = initialValue;
        textArea.setSelectionRange(initialValue.length, initialValue.length);

        insertMarkdownText({
          textArea,
          text: textArea.value,
          tag: '- ',
          blockTag: null,
          selected: '',
          wrap: false,
        });

        expect(textArea.value).toEqual(`${initialValue}\n- `);
      });

      it('unescapes new line characters', () => {
        const initialValue = '';

        textArea.value = initialValue;
        textArea.selectionStart = 0;
        textArea.selectionEnd = 0;

        insertMarkdownText({
          textArea,
          text: textArea.value,
          tag: '```suggestion:-0+0\n{text}\n```',
          blockTag: true,
          selected: '# Does not \uE000 parse the \uE000 currently.',
          wrap: false,
        });

        expect(textArea.value).toContain('# Does not \\n parse the \\n currently.');
      });

      it('inserts the tag on the same line if the current line only contains spaces', () => {
        const initialValue = '  ';

        textArea.value = initialValue;
        textArea.setSelectionRange(initialValue.length, initialValue.length);

        insertMarkdownText({
          textArea,
          text: textArea.value,
          tag: '- ',
          blockTag: null,
          selected: '',
          wrap: false,
        });

        expect(textArea.value).toEqual(`${initialValue}- `);
      });

      it('inserts the tag on the same line if the current line only contains tabs', () => {
        const initialValue = '\t\t\t';

        textArea.value = initialValue;
        textArea.setSelectionRange(initialValue.length, initialValue.length);

        insertMarkdownText({
          textArea,
          text: textArea.value,
          tag: '- ',
          blockTag: null,
          selected: '',
          wrap: false,
        });

        expect(textArea.value).toEqual(`${initialValue}- `);
      });

      it('places the cursor inside the tags', () => {
        const start = 'lorem ';
        const end = ' ipsum';
        const tag = '*';

        textArea.value = `${start}${end}`;
        textArea.setSelectionRange(start.length, start.length);

        insertMarkdownText({
          textArea,
          text: textArea.value,
          tag,
          blockTag: null,
          selected: '',
          wrap: true,
        });

        expect(textArea.value).toEqual(`${start}**${end}`);

        // cursor placement should be between tags
        expect(textArea.selectionStart).toBe(start.length + tag.length);
      });

      describe('Continuing markdown lists', () => {
        let enterEvent;

        beforeAll(() => {
          const $textArea = $(textArea);
          $textArea.on('keydown', keypressNoteText);
          $textArea.on('compositionstart', compositionStartNoteText);
          $textArea.on('compositionend', compositionEndNoteText);
        });

        afterAll(() => {
          const $textArea = $(textArea);
          $textArea.off('keydown', keypressNoteText);
          $textArea.off('compositionstart', compositionStartNoteText);
          $textArea.off('compositionend', compositionEndNoteText);
        });
        beforeEach(() => {
          enterEvent = new KeyboardEvent('keydown', { key: 'Enter', cancelable: true });
          gon.markdown_automatic_lists = true;
        });

        it.each`
          text                           | expected
          ${'- item'}                    | ${'- item\n- '}
          ${'* item'}                    | ${'* item\n* '}
          ${'+ item'}                    | ${'+ item\n+ '}
          ${'  - item'}                  | ${'  - item\n  - '}
          ${'  * item'}                  | ${'  * item\n  * '}
          ${'  + item'}                  | ${'  + item\n  + '}
          ${'- [ ] item'}                | ${'- [ ] item\n- [ ] '}
          ${'- [x] item'}                | ${'- [x] item\n- [ ] '}
          ${'- [X] item'}                | ${'- [X] item\n- [ ] '}
          ${'- [~] item'}                | ${'- [~] item\n- [ ] '}
          ${'- [ ] nbsp (U+00A0)'}       | ${'- [ ] nbsp (U+00A0)\n- [ ] '}
          ${'- item\n  - second'}        | ${'- item\n  - second\n  - '}
          ${'- - -'}                     | ${'- - -'}
          ${'- --'}                      | ${'- --'}
          ${'* **'}                      | ${'* **'}
          ${' **  * ** * ** * **'}       | ${' **  * ** * ** * **'}
          ${'- - -x'}                    | ${'- - -x\n- '}
          ${'+ ++'}                      | ${'+ ++\n+ '}
          ${'1. item'}                   | ${'1. item\n2. '}
          ${'1. [ ] item'}               | ${'1. [ ] item\n2. [ ] '}
          ${'1. [x] item'}               | ${'1. [x] item\n2. [ ] '}
          ${'1. [X] item'}               | ${'1. [X] item\n2. [ ] '}
          ${'1. [~] item'}               | ${'1. [~] item\n2. [ ] '}
          ${'108. item'}                 | ${'108. item\n109. '}
          ${'108. item\n     - second'}  | ${'108. item\n     - second\n     - '}
          ${'108. item\n     1. second'} | ${'108. item\n     1. second\n     2. '}
          ${'non-item, will not change'} | ${'non-item, will not change'}
        `('adds correct list continuation characters', ({ text, expected }) => {
          textArea.value = text;
          textArea.setSelectionRange(text.length, text.length);

          textArea.dispatchEvent(enterEvent);

          expect(textArea.value).toEqual(expected);
          expect(textArea.selectionStart).toBe(expected.length);
        });

        // test that when pressing Enter on an empty list item, the empty
        // list item text is selected, so that when the Enter propagates,
        // it's removed
        it.each`
          text                                     | expected
          ${'- item\n- '}                          | ${'- item\n'}
          ${'- [ ] item\n- [ ] '}                  | ${'- [ ] item\n'}
          ${'- [x] item\n- [x] '}                  | ${'- [x] item\n'}
          ${'- [X] item\n- [X] '}                  | ${'- [X] item\n'}
          ${'- [~] item\n- [~] '}                  | ${'- [~] item\n'}
          ${'- item\n  - second\n  - '}            | ${'- item\n  - second\n'}
          ${'1. item\n2. '}                        | ${'1. item\n'}
          ${'1. [ ] item\n2. [ ] '}                | ${'1. [ ] item\n'}
          ${'1. [x] item\n2. [x] '}                | ${'1. [x] item\n'}
          ${'1. [X] item\n2. [X] '}                | ${'1. [X] item\n'}
          ${'1. [~] item\n2. [~] '}                | ${'1. [~] item\n'}
          ${'108. item\n109. '}                    | ${'108. item\n'}
          ${'108. item\n     - second\n     - '}   | ${'108. item\n     - second\n'}
          ${'108. item\n     1. second\n     1. '} | ${'108. item\n     1. second\n'}
        `('remove list continuation characters', ({ text, expected }) => {
          textArea.value = text;
          textArea.setSelectionRange(text.length, text.length);

          textArea.dispatchEvent(enterEvent);

          expect(textArea.value.substr(0, textArea.selectionStart)).toEqual(expected);
          expect(textArea.selectionStart).toBe(expected.length);
          expect(textArea.selectionEnd).toBe(text.length);
        });

        // test that when we're in the middle of autocomplete, we don't
        // add a new list item
        it.each`
          text          | expected          | atwho_selecting
          ${'- item @'} | ${'- item @'}     | ${true}
          ${'- item @'} | ${'- item @\n- '} | ${false}
        `('behaves correctly during autocomplete', ({ text, expected, atwho_selecting }) => {
          jest.spyOn($.fn, 'atwho').mockReturnValue(atwho_selecting);

          textArea.value = text;
          textArea.setSelectionRange(text.length, text.length);

          textArea.dispatchEvent(enterEvent);

          expect(textArea.value).toEqual(expected);
        });

        describe.each`
          text                                                       | add_at | expected
          ${'1. one\n2. two\n3. three'}                              | ${13}  | ${'1. one\n2. two\n3. \n4. three'}
          ${'108. item\n     5. second\n     6. six\n     7. seven'} | ${36}  | ${'108. item\n     5. second\n     6. six\n     7. \n     8. seven'}
        `('when the cursor is in the middle of a list', ({ text, add_at, expected }) => {
          beforeEach(() => {
            textArea.value = text;
            textArea.setSelectionRange(add_at, add_at);

            textArea.dispatchEvent(enterEvent);
          });

          it('adds correct numbered continuation characters', () => {
            expect(textArea.value).toEqual(expected);
          });
        });

        // As the enter does not actually get propagated the line does not get deleted in the test.
        // Check that the selection start and end is on the part which gets removed when the Enter gets propagated.
        describe.each`
          text                                                            | addAt | expectedSelectionStart | expected
          ${'1. one\n2. \n3. one\n4. two'}                                | ${10} | ${7}                   | ${'1. one\n2. \n1. one\n2. two'}
          ${'108. item\n     1. one\n     2. \n     3. one\n     4. two'} | ${30} | ${22}                  | ${'108. item\n     1. one\n     2. \n     1. one\n     2. two'}
        `(
          'when breaking up an existing list',
          ({ text, addAt, expectedSelectionStart, expected }) => {
            beforeEach(() => {
              textArea.value = text;
              textArea.setSelectionRange(addAt, addAt);

              textArea.dispatchEvent(enterEvent);
            });

            it('updates correct numbered continuation characters', () => {
              expect(textArea.value).toEqual(expected);
              expect(textArea.selectionStart).toEqual(expectedSelectionStart);
              expect(textArea.selectionEnd).toEqual(addAt);
            });
          },
        );

        // test that when pressing Enter in the prefix area of a list item,
        // such as between `2.`, we simply propagate the Enter,
        // adding a newline.  Since the event doesn't actually get propagated
        // in the test, check that `defaultPrevented` is false
        it.each`
          text                                     | add_at | prevented
          ${'- one\n- two\n- three'}               | ${6}   | ${false}
          ${'- one\n- two\n- three'}               | ${7}   | ${false}
          ${'- one\n- two\n- three'}               | ${8}   | ${true}
          ${'- [ ] one\n- [ ] two\n- [ ] three'}   | ${10}  | ${false}
          ${'- [ ] one\n- [ ] two\n- [ ] three'}   | ${15}  | ${false}
          ${'- [ ] one\n- [ ] two\n- [ ] three'}   | ${16}  | ${true}
          ${'- [ ] one\n  - [ ] two\n- [ ] three'} | ${10}  | ${false}
          ${'- [ ] one\n  - [ ] two\n- [ ] three'} | ${11}  | ${false}
          ${'- [ ] one\n  - [ ] two\n- [ ] three'} | ${17}  | ${false}
          ${'- [ ] one\n  - [ ] two\n- [ ] three'} | ${18}  | ${true}
          ${'1. one\n2. two\n3. three'}            | ${7}   | ${false}
          ${'1. one\n2. two\n3. three'}            | ${9}   | ${false}
          ${'1. one\n2. two\n3. three'}            | ${10}  | ${true}
        `(
          'allows a newline to be added if cursor is inside the list marker prefix area',
          ({ text, add_at, prevented }) => {
            textArea.value = text;
            textArea.setSelectionRange(add_at, add_at);

            textArea.dispatchEvent(enterEvent);

            expect(enterEvent.defaultPrevented).toBe(prevented);
          },
        );

        it('does not duplicate a line item for IME characters', () => {
          const text = '- 日本語';
          const expected = '- 日本語\n- ';

          textArea.dispatchEvent(new CompositionEvent('compositionstart'));
          textArea.value = text;

          // Press enter to end composition
          textArea.dispatchEvent(enterEvent);
          textArea.dispatchEvent(new CompositionEvent('compositionend'));
          textArea.setSelectionRange(text.length, text.length);

          // Press enter to make new line
          textArea.dispatchEvent(enterEvent);

          expect(textArea.value).toEqual(expected);
          expect(textArea.selectionStart).toBe(expected.length);
        });

        it('does not continue the list if user preference disabled', () => {
          const text = '- test';

          gon.markdown_automatic_lists = false;

          textArea.value = text;
          textArea.setSelectionRange(text.length, text.length);
          textArea.dispatchEvent(enterEvent);

          expect(textArea.value).toEqual(text);
        });
      });

      describe('Maintain indented text', () => {
        let enterEvent;

        beforeAll(() => {
          const $textArea = $(textArea);
          $textArea.on('keydown', keypressNoteText);
          $textArea.on('compositionstart', compositionStartNoteText);
          $textArea.on('compositionend', compositionEndNoteText);
        });
        afterAll(() => {
          const $textArea = $(textArea);
          $textArea.off('keydown', keypressNoteText);
          $textArea.off('compositionstart', compositionStartNoteText);
          $textArea.off('compositionend', compositionEndNoteText);
        });

        beforeEach(() => {
          enterEvent = new KeyboardEvent('keydown', { key: 'Enter', cancelable: true });
        });

        // Note that the `  a` tests use an invisible newline followed by a space, `0A20`
        it.each`
          text          | markdownMaintainIndentation | markdownAutomaticLists | expected
          ${'  nice'}   | ${true}                     | ${true}                | ${'  nice\n  '}
          ${'  a'}      | ${true}                     | ${true}                | ${'  a\n  '}
          ${'  - item'} | ${true}                     | ${true}                | ${'  - item\n  - '}
          ${'  - item'} | ${true}                     | ${false}               | ${'  - item\n  '}
          ${'  nice'}   | ${false}                    | ${true}                | ${'  nice'}
          ${'  a'}      | ${false}                    | ${true}                | ${'  a'}
          ${'  - item'} | ${false}                    | ${true}                | ${'  - item\n  - '}
          ${'  - item'} | ${false}                    | ${false}               | ${'  - item'}
        `(
          'adds correct indentation characters based on user preference markdownMaintainIndentation',
          ({ text, markdownMaintainIndentation, markdownAutomaticLists, expected }) => {
            gon.markdown_maintain_indentation = markdownMaintainIndentation;
            gon.markdown_automatic_lists = markdownAutomaticLists;
            textArea.value = text;
            textArea.setSelectionRange(text.length, text.length);

            textArea.dispatchEvent(enterEvent);

            expect(textArea.value).toEqual(expected);
            expect(textArea.selectionStart).toBe(expected.length);
          },
        );

        it('does not duplicate a line item for IME characters', () => {
          const text = ' 日本語';
          const expected = ' 日本語\n ';

          gon.markdown_maintain_indentation = true;

          textArea.dispatchEvent(new CompositionEvent('compositionstart'));
          textArea.value = text;

          // Press enter to end composition
          textArea.dispatchEvent(enterEvent);
          textArea.dispatchEvent(new CompositionEvent('compositionend'));
          textArea.setSelectionRange(text.length, text.length);

          // Press enter to make new line
          textArea.dispatchEvent(enterEvent);

          expect(textArea.value).toEqual(expected);
          expect(textArea.selectionStart).toBe(expected.length);
        });
      });
    });

    describe('shifting selected lines left or right', () => {
      it.each`
        selectionStart | selectionEnd | expected                | expectedSelectionStart | expectedSelectionEnd
        ${0}           | ${0}         | ${'  012\n456\n89'}     | ${2}                   | ${2}
        ${5}           | ${5}         | ${'012\n  456\n89'}     | ${7}                   | ${7}
        ${10}          | ${10}        | ${'012\n456\n  89'}     | ${12}                  | ${12}
        ${0}           | ${2}         | ${'  012\n456\n89'}     | ${0}                   | ${4}
        ${1}           | ${2}         | ${'  012\n456\n89'}     | ${3}                   | ${4}
        ${5}           | ${7}         | ${'012\n  456\n89'}     | ${7}                   | ${9}
        ${0}           | ${7}         | ${'  012\n  456\n89'}   | ${0}                   | ${11}
        ${2}           | ${9}         | ${'  012\n  456\n  89'} | ${4}                   | ${15}
      `(
        'indents the selected lines two spaces to the right',
        ({
          selectionStart,
          selectionEnd,
          expected,
          expectedSelectionStart,
          expectedSelectionEnd,
        }) => {
          const text = '012\n456\n89';
          textArea.value = text;
          textArea.setSelectionRange(selectionStart, selectionEnd);

          updateTextForToolbarBtn($(indentButton));

          expect(textArea.value).toEqual(expected);
          expect(textArea.selectionStart).toEqual(expectedSelectionStart);
          expect(textArea.selectionEnd).toEqual(expectedSelectionEnd);
        },
      );

      it('indents a blank line two spaces to the right', () => {
        textArea.value = '012\n\n89';
        textArea.setSelectionRange(4, 4);

        updateTextForToolbarBtn($(indentButton));

        expect(textArea.value).toEqual('012\n  \n89');
        expect(textArea.selectionStart).toEqual(6);
        expect(textArea.selectionEnd).toEqual(6);
      });

      it.each`
        selectionStart | selectionEnd | expected              | expectedSelectionStart | expectedSelectionEnd
        ${0}           | ${0}         | ${'234\n 789\n  34'}  | ${0}                   | ${0}
        ${3}           | ${3}         | ${'234\n 789\n  34'}  | ${1}                   | ${1}
        ${7}           | ${7}         | ${'  234\n789\n  34'} | ${6}                   | ${6}
        ${0}           | ${3}         | ${'234\n 789\n  34'}  | ${0}                   | ${1}
        ${8}           | ${10}        | ${'  234\n789\n  34'} | ${7}                   | ${9}
        ${14}          | ${15}        | ${'  234\n 789\n34'}  | ${12}                  | ${13}
        ${0}           | ${15}        | ${'234\n789\n34'}     | ${0}                   | ${10}
        ${3}           | ${13}        | ${'234\n789\n34'}     | ${1}                   | ${8}
        ${6}           | ${6}         | ${'  234\n789\n  34'} | ${6}                   | ${6}
      `(
        'outdents the selected lines two spaces to the left',
        ({
          selectionStart,
          selectionEnd,
          expected,
          expectedSelectionStart,
          expectedSelectionEnd,
        }) => {
          const text = '  234\n 789\n  34';
          textArea.value = text;
          textArea.setSelectionRange(selectionStart, selectionEnd);

          updateTextForToolbarBtn($(outdentButton));

          expect(textArea.value).toEqual(expected);
          expect(textArea.selectionStart).toEqual(expectedSelectionStart);
          expect(textArea.selectionEnd).toEqual(expectedSelectionEnd);
        },
      );

      it('outdent a blank line has no effect', () => {
        textArea.value = '012\n\n89';
        textArea.setSelectionRange(4, 4);

        updateTextForToolbarBtn($(outdentButton));

        expect(textArea.value).toEqual('012\n\n89');
        expect(textArea.selectionStart).toEqual(4);
        expect(textArea.selectionEnd).toEqual(4);
      });

      it('does not indent if meta is not set', () => {
        const indentNoMetaEvent = new KeyboardEvent('keydown', { key: ']' });
        const text = '012\n456\n89';
        textArea.value = text;
        textArea.setSelectionRange(0, 0);

        textArea.dispatchEvent(indentNoMetaEvent);

        expect(textArea.value).toEqual(text);
      });

      it.each`
        keyEvent
        ${new KeyboardEvent('keydown', { key: ']', metaKey: false })}
        ${new KeyboardEvent('keydown', { key: ']', metaKey: true, shiftKey: true })}
        ${new KeyboardEvent('keydown', { key: ']', metaKey: true, altKey: true })}
        ${new KeyboardEvent('keydown', { key: ']', metaKey: true, ctrlKey: true })}
      `('does not indent if meta is not set', ({ keyEvent }) => {
        const text = '012\n456\n89';
        textArea.value = text;
        textArea.setSelectionRange(0, 0);

        textArea.dispatchEvent(keyEvent);

        expect(textArea.value).toEqual(text);
      });

      describe('with multiple textareas (immersive mode regression)', () => {
        let titleTextarea;
        let contentTextarea;
        let container;

        beforeEach(() => {
          // Simulate immersive mode where a title textarea appears before the content textarea
          container = document.createElement('div');
          container.classList.add('md-area');

          titleTextarea = document.createElement('textarea');
          titleTextarea.id = 'title';
          titleTextarea.classList.add('wiki-title');
          titleTextarea.value = 'My Title';

          contentTextarea = document.createElement('textarea');
          contentTextarea.id = 'content';
          contentTextarea.classList.add('js-gfm-input');
          contentTextarea.value = '';

          container.appendChild(titleTextarea);
          container.appendChild(contentTextarea);
          document.body.appendChild(container);
        });

        afterEach(() => {
          container?.remove();
        });

        it('targets the content textarea with js-gfm-input, not the first textarea', () => {
          const boldButton = document.createElement('button');
          boldButton.classList.add('js-md');
          boldButton.dataset.mdTag = '**';
          container.appendChild(boldButton);

          // Use spies to verify the right textarea is targeted
          const titleSetSelectionRange = jest.spyOn(titleTextarea, 'setSelectionRange');
          const contentSetSelectionRange = jest.spyOn(contentTextarea, 'setSelectionRange');

          updateTextForToolbarBtn($(boldButton));

          // updateTextForToolbarBtn should call setSelectionRange on content textarea, not title
          expect(contentSetSelectionRange).toHaveBeenCalled();
          expect(titleSetSelectionRange).not.toHaveBeenCalled();
        });
      });
    });

    describe('Tab / Shift+Tab indent and outdent via keypressNoteText', () => {
      beforeAll(() => {
        const $textArea = $(textArea);
        $textArea.on('keydown', keypressNoteText);
      });

      afterAll(() => {
        const $textArea = $(textArea);
        $textArea.off('keydown', keypressNoteText);
      });

      describe('with text selected', () => {
        describe('when Tab is pressed', () => {
          let tabEvent;

          beforeEach(() => {
            const text = 'line one\nline two';
            textArea.value = text;
            textArea.setSelectionRange(0, text.length);

            tabEvent = new KeyboardEvent('keydown', { key: 'Tab', cancelable: true });
            textArea.dispatchEvent(tabEvent);
          });

          it('indents by delegating to indentLines', () => {
            expect(textArea.value).toBe('  line one\n  line two');
            expect(tabEvent.defaultPrevented).toBe(true);
          });
        });

        describe('when Shift+Tab is pressed', () => {
          let shiftTabEvent;

          beforeEach(() => {
            const text = '  line one\n  line two';
            textArea.value = text;
            textArea.setSelectionRange(0, text.length);

            shiftTabEvent = new KeyboardEvent('keydown', {
              key: 'Tab',
              shiftKey: true,
              cancelable: true,
            });
            textArea.dispatchEvent(shiftTabEvent);
          });

          it('outdents by delegating to outdentLines', () => {
            expect(textArea.value).toBe('line one\nline two');
            expect(shiftTabEvent.defaultPrevented).toBe(true);
          });
        });
      });

      describe('without text selected', () => {
        describe('when Tab is pressed', () => {
          const text = 'line one\nline two';
          let tabEvent;

          beforeEach(() => {
            textArea.value = text;
            textArea.setSelectionRange(4, 4);

            tabEvent = new KeyboardEvent('keydown', { key: 'Tab', cancelable: true });
            textArea.dispatchEvent(tabEvent);
          });

          it('does not indent and does not prevent default', () => {
            expect(textArea.value).toBe(text);
            expect(tabEvent.defaultPrevented).toBe(false);
          });
        });

        describe('when Shift+Tab is pressed', () => {
          const text = '  line one\n  line two';
          let shiftTabEvent;

          beforeEach(() => {
            textArea.value = text;
            textArea.setSelectionRange(2, 2);

            shiftTabEvent = new KeyboardEvent('keydown', {
              key: 'Tab',
              shiftKey: true,
              cancelable: true,
            });
            textArea.dispatchEvent(shiftTabEvent);
          });

          it('does not outdent and does not prevent default', () => {
            expect(textArea.value).toBe(text);
            expect(shiftTabEvent.defaultPrevented).toBe(false);
          });
        });
      });
    });

    describe('with selection', () => {
      let text = 'initial selected value';
      let selected = 'selected';
      let selectedIndex;

      beforeEach(() => {
        textArea.value = text;
        selectedIndex = text.indexOf(selected);
        textArea.setSelectionRange(selectedIndex, selectedIndex + selected.length);
      });

      it('applies the tag to the selected value', () => {
        const tag = '*';

        insertMarkdownText({
          textArea,
          text: textArea.value,
          tag,
          blockTag: null,
          selected,
          wrap: true,
        });

        expect(textArea.value).toEqual(text.replace(selected, `*${selected}*`));

        // cursor placement should be after selection + 2 tag lengths
        expect(textArea.selectionStart).toBe(selectedIndex + selected.length + 2 * tag.length);
      });

      describe('removes tag for the selected value', () => {
        it.each([{ tag: '**' }, { tag: '_' }, { tag: '~~' }, { tag: '`' }])(
          'removes $tag',
          ({ tag }) => {
            const initialValue = `${tag}${text}${tag}`;
            textArea.value = initialValue;
            textArea.setSelectionRange(0, initialValue.length);

            insertMarkdownText({
              textArea,
              text: textArea.value,
              tag,
              blockTag: null,
              selected: initialValue,
              wrap: true,
            });

            expect(textArea.value).toEqual(text);
          },
        );
      });

      describe('preserves selection', () => {
        describe.each([{ tag: '**' }, { tag: '_' }, { tag: '~~' }, { tag: '`' }])(
          "when removing '$tag' with the selection containing the tag",
          ({ tag }) => {
            beforeEach(() => {
              const initialValue = `${tag}${text}${tag}`;
              textArea.value = initialValue;
              textArea.setSelectionRange(0, initialValue.length);

              insertMarkdownText({
                textArea,
                text: textArea.value,
                tag,
                blockTag: null,
                selected: initialValue,
                wrap: true,
              });
            });

            it('preserves the selection', () => {
              expect(textArea.value).toEqual(text);
              expect(textArea.selectionStart).toBe(0);
              expect(textArea.selectionEnd).toBe(text.length);
            });
          },
        );

        describe.each([{ tag: '**' }, { tag: '_' }, { tag: '~~' }])(
          "when removing '$tag' with the selection inside the tag",
          ({ tag }) => {
            beforeEach(() => {
              const initialValue = `${tag}${text}${tag}`;
              textArea.value = initialValue;
              textArea.setSelectionRange(tag.length, initialValue.length - tag.length);

              insertMarkdownText({
                textArea,
                text: textArea.value,
                tag,
                blockTag: null,
                selected: text,
                wrap: true,
              });
            });

            it('preserves the selection', () => {
              expect(textArea.value).toEqual(text);
              expect(textArea.selectionStart).toBe(0);
              expect(textArea.selectionEnd).toBe(text.length);
            });
          },
        );

        describe.each([{ tag: '**' }, { tag: '_' }, { tag: '~~' }, { tag: '`' }])(
          "when adding '$tag'",
          ({ tag }) => {
            beforeEach(() => {
              textArea.value = text;
              textArea.setSelectionRange(0, text.length);

              insertMarkdownText({
                textArea,
                text: textArea.value,
                tag,
                blockTag: null,
                selected: text,
                wrap: true,
              });
            });

            it('selects the text with the created tags', () => {
              const expectedValue = `${tag}${text}${tag}`;
              expect(textArea.value).toEqual(expectedValue);
              expect(textArea.selectionStart).toBe(0);
              expect(textArea.selectionEnd).toBe(expectedValue.length);
            });
          },
        );
      });

      describe('removes selection and moves cursor to end of selection', () => {
        describe.each([{ prefix: '> ' }, { prefix: '  >' }, { prefix: '>' }])(
          "when removing the selection with prefix '$prefix'",
          ({ prefix }) => {
            beforeEach(() => {
              const tag = '> ';
              const initialValue = `${prefix}${text}`;
              textArea.value = initialValue;
              textArea.setSelectionRange(0, initialValue.length);

              insertMarkdownText({
                textArea,
                text: textArea.value,
                tag,
                blockTag: null,
                selected: initialValue,
                wrap: false,
              });
            });

            it('removes the prefix and moves the cursor to the end of the selection', () => {
              expect(textArea.value).toEqual(text);
              expect(textArea.selectionStart).toBe(text.length);
              expect(textArea.selectionEnd).toBe(text.length);
            });
          },
        );

        describe.each([{ tag: '> ' }])("when adding '$tag'", ({ tag }) => {
          beforeEach(() => {
            textArea.value = text;
            textArea.setSelectionRange(0, text.length);

            insertMarkdownText({
              textArea,
              text: textArea.value,
              tag,
              blockTag: null,
              selected: text,
              wrap: false,
            });
          });

          it('adds the tag and moves the cursor to the end of the text', () => {
            const expectedValue = `${tag}${text}`;
            expect(textArea.value).toEqual(expectedValue);
            expect(textArea.selectionStart).toBe(expectedValue.length);
            expect(textArea.selectionEnd).toBe(expectedValue.length);
          });
        });
      });

      it('replaces the placeholder in the tag', () => {
        insertMarkdownText({
          textArea,
          text: textArea.value,
          tag: '[{text}](url)',
          blockTag: null,
          selected,
          wrap: false,
        });

        expect(textArea.value).toEqual(text.replace(selected, `[${selected}](url)`));
      });

      describe('surrounds selected text with matching character', () => {
        beforeAll(() => {
          const $textArea = $(textArea);
          $textArea.on('keydown', keypressNoteText);
        });
        describe.each`
          key    | expected
          ${'['} | ${`[${selected}]`}
          ${'*'} | ${`**${selected}**`}
          ${"'"} | ${`'${selected}'`}
          ${'_'} | ${`_${selected}_`}
          ${'`'} | ${`\`${selected}\``}
          ${'"'} | ${`"${selected}"`}
          ${'{'} | ${`{${selected}}`}
          ${'('} | ${`(${selected})`}
          ${'<'} | ${`<${selected}>`}
        `('when $key is pressed', ({ key, expected }) => {
          beforeEach(() => {
            const event = new KeyboardEvent('keydown', { key });
            gon.markdown_surround_selection = true;

            textArea.dispatchEvent(event);
          });

          it(`generates ${expected} and places the cursor after it`, () => {
            expect(textArea.value).toEqual(text.replace(selected, expected));
            expect(textArea.selectionStart).toBe(selectedIndex + expected.length);
          });
        });

        it('does not surround the selection if user preference disabled', () => {
          const event = new KeyboardEvent('keydown', { key: '[' });
          gon.markdown_surround_selection = false;

          textArea.dispatchEvent(event);

          expect(textArea.value).toEqual(text);
        });

        it('does not surround the selection if meta is set', () => {
          const event = new KeyboardEvent('keydown', { key: '[', metaKey: true });

          textArea.dispatchEvent(event);

          expect(textArea.value).toEqual(text);
        });
      });

      describe('in multiple lines', () => {
        it('indents quote further', () => {
          const initialValue = '> aaa\nbbb\nccc';
          textArea.value = initialValue;
          textArea.setSelectionRange(0, initialValue.length);
          const tag = '> ';

          insertMarkdownText({
            textArea,
            text: textArea.value,
            tag,
            blockTag: null,
            selected: initialValue,
            wrap: false,
          });

          const expectedText = '> > aaa\n> bbb\n> ccc';

          expect(textArea.value).toEqual(expectedText);
        });

        it('wraps collapsible section text correctly', () => {
          const initialValue = 'first line\nsecond line';
          textArea.value = initialValue;
          textArea.setSelectionRange(0, initialValue.length);
          const tag = '<details><summary>Click to expand</summary>\n{text}\n</details>';

          insertMarkdownText({
            textArea,
            text: textArea.value,
            tag,
            blockTag: null,
            selected: initialValue,
            wrap: true,
          });

          const expectedText = `<details><summary>Click to expand</summary>\n${initialValue}\n</details>`;

          expect(textArea.value).toEqual(expectedText);
        });

        describe.each([{ linePrefix: '> ' }, { linePrefix: '  >' }, { linePrefix: '>' }])(
          "when the line prefix is '$linePrefix'",
          ({ linePrefix }) => {
            beforeEach(() => {
              const initialValue = `${linePrefix}> aaa\n${linePrefix}bbb\n${linePrefix}ccc`;
              textArea.value = initialValue;
              textArea.setSelectionRange(0, initialValue.length);
              const tag = '> ';

              insertMarkdownText({
                textArea,
                text: textArea.value,
                tag,
                blockTag: null,
                selected: initialValue,
                wrap: false,
              });
            });

            it('removes the quotes', () => {
              const expectedText = '> aaa\nbbb\nccc';

              expect(textArea.value).toEqual(expectedText);
            });
          },
        );
      });

      describe.each`
        condition                                               | value               | start | end   | expected
        ${'when the selection starts at a line break'}          | ${'test\nbold'}     | ${4}  | ${9}  | ${'test\n**bold**'}
        ${'when the selection starts at several line breaks'}   | ${'test\n\n\nbold'} | ${4}  | ${11} | ${'test\n\n\n**bold**'}
        ${'when the selection starts and ends at a line break'} | ${'test\nbold\n'}   | ${4}  | ${10} | ${'test\n**bold**\n'}
        ${'when the selection ends at a line break'}            | ${'test\nbold\n'}   | ${5}  | ${10} | ${'test\n**bold**\n'}
      `('$condition', ({ value, start, end, expected }) => {
        beforeEach(() => {
          textArea.value = value;
          textArea.setSelectionRange(start, end);

          insertMarkdownText({
            textArea,
            text: value,
            tag: '**',
            blockTag: null,
            selected: value.slice(start, end),
            wrap: true,
          });
        });

        it('wraps the selected text and keeps its line breaks', () => {
          expect(textArea.value).toBe(expected);
        });
      });

      describe('and text to be selected', () => {
        const tag = '[{text}](url)';
        const select = 'url';

        it('selects the text', () => {
          insertMarkdownText({
            textArea,
            text: textArea.value,
            tag,
            blockTag: null,
            selected,
            wrap: false,
            select,
          });

          const expectedText = text.replace(selected, `[${selected}](url)`);

          expect(textArea.value).toEqual(expectedText);
          expect(textArea.selectionStart).toEqual(expectedText.indexOf(select));
          expect(textArea.selectionEnd).toEqual(expectedText.indexOf(select) + select.length);
        });

        describe('when multiple tags are present', () => {
          let initialValue;

          beforeEach(() => {
            initialValue = `${tag} ${tag} ${selected}`;
            textArea.value = initialValue;
            selectedIndex = initialValue.indexOf(selected);
            textArea.setSelectionRange(selectedIndex, selectedIndex + selected.length);
            insertMarkdownText({
              textArea,
              text: textArea.value,
              tag,
              blockTag: null,
              selected,
              wrap: false,
              select,
            });
          });

          it('selects the right text', () => {
            const expectedText = initialValue.replace(selected, `[${selected}](url)`);

            expect(textArea.value).toEqual(expectedText);
            expect(textArea.selectionStart).toEqual(expectedText.lastIndexOf(select));
            expect(textArea.selectionEnd).toEqual(expectedText.lastIndexOf(select) + select.length);
          });
        });

        it('should support selected urls', () => {
          const expectedUrl = 'http://www.gitlab.com';
          const expectedSelectionText = 'text';
          const expectedText = `text [${expectedSelectionText}](${expectedUrl}) text`;
          const initialValue = `text ${expectedUrl} text`;

          textArea.value = initialValue;
          selectedIndex = initialValue.indexOf(expectedUrl);
          textArea.setSelectionRange(selectedIndex, selectedIndex + expectedUrl.length);

          insertMarkdownText({
            textArea,
            text: textArea.value,
            tag,
            blockTag: null,
            selected: expectedUrl,
            wrap: false,
            select,
          });

          expect(textArea.value).toEqual(expectedText);
          expect(textArea.selectionStart).toEqual(expectedText.indexOf(expectedSelectionText, 1));
          expect(textArea.selectionEnd).toEqual(
            expectedText.indexOf(expectedSelectionText, 1) + expectedSelectionText.length,
          );
        });

        it('only converts valid URLs', () => {
          const notValidUrl = 'group::label';
          const expectedUrlValue = 'url';
          const expectedText = `other [${notValidUrl}](${expectedUrlValue}) text`;
          const initialValue = `other ${notValidUrl} text`;

          textArea.value = initialValue;
          selectedIndex = initialValue.indexOf(notValidUrl);
          textArea.setSelectionRange(selectedIndex, selectedIndex + notValidUrl.length);

          insertMarkdownText({
            textArea,
            text: textArea.value,
            tag,
            blockTag: null,
            selected: notValidUrl,
            wrap: false,
            select,
          });

          expect(textArea.value).toEqual(expectedText);
          expect(textArea.selectionStart).toEqual(expectedText.indexOf(expectedUrlValue, 1));
          expect(textArea.selectionEnd).toEqual(
            expectedText.indexOf(expectedUrlValue, 1) + expectedUrlValue.length,
          );
        });

        it('adds block tags on line above and below selection', () => {
          selected = 'this text\nis multiple\nlines';
          text = `before \n${selected}\nafter `;

          textArea.value = text;
          selectedIndex = text.indexOf(selected);
          textArea.setSelectionRange(selectedIndex, selectedIndex + selected.length);

          insertMarkdownText({
            textArea,
            text,
            tag: '',
            blockTag: '***',
            selected,
            wrap: true,
          });

          expect(textArea.value).toEqual(`before \n***\n${selected}\n***\nafter `);
        });

        it('removes block tags on line above and below selection', () => {
          selected = 'this text\nis multiple\nlines';
          text = `before \n***\n${selected}\n***\nafter `;

          textArea.value = text;
          selectedIndex = text.indexOf(selected);
          textArea.setSelectionRange(selectedIndex, selectedIndex + selected.length);

          insertMarkdownText({
            textArea,
            text,
            tag: '',
            blockTag: '***',
            selected,
            wrap: true,
          });

          expect(textArea.value).toEqual(`before \n${selected}\nafter `);
        });
      });
      describe('and clipboard being pasted', () => {
        beforeEach(() => {
          textArea.addEventListener('paste', handlePasteModifications);
        });
        afterEach(() => {
          textArea.removeEventListener('paste', handlePasteModifications);
        });
        const synthesizePasteEvent = (textBeingPasted) => {
          // From __helpers__/dom_shims at time of writing
          const dt = new DataTransfer();
          dt.setData('text/plain', textBeingPasted);
          const ce = new ClipboardEvent('paste', {
            clipboardData: dt,
          });
          jest.spyOn(ce, 'preventDefault');
          return ce;
        };

        const parseTextSpec = (t) => {
          // quick and dirty, because I control the input.
          // toss all underscores, and use the (translated) indices
          // of the first two as the selectionBounds
          const selectionStart = t.indexOf('_');
          return {
            text: t.replaceAll('_', ''),
            selectionStart,
            selectionEnd: selectionStart + t.substring(selectionStart + 1).indexOf('_'),
          };
        };
        /*
         * Fragility Note: These tests are validating the current incomplete simulation
         * of the system paste event. Through a combination of jest, jsdom, and our local
         * dom_shims helpers, the current behavior when dispatching a paste event is:
         * 1. The textArea is expected to receive an event with a proper target and
         *    a clipboard event defined in our dom_shims.
         * 2. This allows the function being tested to call insertText, and have it update
         *    the value of the textArea as expected.
         * 3. HOWEVER: If our handler does NOT call e.preventDefault, in the live site
         *    we expect the system paste handler to still update the textArea widget.
         *    For these tests, that does not happen, and the effective behavior
         *    of the default paste behavior is a noop.
         * If that situation changes, and the test harness is fixed such that the system
         * default paste behavior is properly simulated, these test cases will have to be
         * updated.
         * I've tried to be nice to our future selves by including that expected future
         * behavior in the test cases. If the system paste is properly simulated:
         * 1. Update this test to validate that `afterSystemPaste` is now the expected
         *    value regardless of preventDefault
         * 2. Either remove beforeSystemPaste from this function and the examples below,
         *    or leave it as canary to flag breakage of the system paste simulation.
         */
        const pasteMatchesExpectation = ({
          textSpec,
          pastedValue,
          beforeSystemPaste,
          preventDefault,
          afterSystemPaste,
        }) => {
          const pasteEvent = synthesizePasteEvent(pastedValue);
          const { text: thisText, selectionStart, selectionEnd } = parseTextSpec(textSpec);
          textArea.value = thisText;
          textArea.setSelectionRange(selectionStart, selectionEnd);
          textArea.dispatchEvent(pasteEvent);
          if (!preventDefault) {
            // If this test fails, read block comment above. It may be time to
            // clean up these tests
            expect(textArea.value).not.toBe(afterSystemPaste);
          }
          expect(textArea.value).toBe(beforeSystemPaste);
          expect(jest.mocked(pasteEvent.preventDefault).mock.calls).toHaveLength(
            preventDefault ? 1 : 0,
          );
        };
        describe('contains a URL', () => {
          const url = 'http://example.com';

          it.each`
            textSpec              | pastedValue | beforeSystemPaste             | preventDefault | afterSystemPaste
            ${'_link_'}           | ${`${url}`} | ${`[link](${url})`}           | ${true}        | ${`[link](${url})`}
            ${'[_text_](url)'}    | ${`${url}`} | ${'[text](url)'}              | ${false}       | ${`[${url}](url)`}
            ${'[text](_url_)'}    | ${`${url}`} | ${'[text](url)'}              | ${false}       | ${`[text](${url})`}
            ${'[s_ubtext_](url)'} | ${`${url}`} | ${`[s[ubtext](${url})](url)`} | ${true}        | ${`[s[ubtext](${url})](url)`}
          `('uses selected text as markdown link text', pasteMatchesExpectation);
        });

        describe('does not contain a URL', () => {
          it.each`
            textSpec              | pastedValue    | beforeSystemPaste   | preventDefault | afterSystemPaste
            ${'_link_'}           | ${'just text'} | ${'link'}           | ${false}       | ${'just text'}
            ${'[_text_](url)'}    | ${'just text'} | ${'[text](url)'}    | ${false}       | ${'[just text](url)'}
            ${'[text](_url_)'}    | ${'just text'} | ${'[text](url)'}    | ${false}       | ${'[text](just text)'}
            ${'[s_ubtext_](url)'} | ${'just text'} | ${'[subtext](url)'} | ${false}       | ${'[sjust text](url)'}
          `(
            'handlePaste does not insert the pasted text, and does not prevent default',
            pasteMatchesExpectation,
          );
        });
      });
    });
  });

  describe('resolveSelectedImage', () => {
    const markdownPreviewPath = '/markdown/preview';
    const imageMarkdown = '![image](/uploads/image.png)';
    const imageAbsoluteUrl = '/abs/uploads/image.png';

    describe('when textarea cursor is positioned on an image', () => {
      beforeEach(() => {
        axiosMock.onPost(markdownPreviewPath, { text: imageMarkdown }).reply(HTTP_STATUS_OK, {
          body: `
        <p><a href="${imageAbsoluteUrl}"><img src="${imageAbsoluteUrl}"></a></p>
        `,
        });
        textArea.value = `image ${imageMarkdown}`;
        textArea.setSelectionRange(8, 8);
      });

      it('returns the image absolute URL, markdown, and filename', async () => {
        expect(await resolveSelectedImage(textArea, markdownPreviewPath)).toEqual({
          imageURL: imageAbsoluteUrl,
          imageMarkdown,
          filename: 'image.png',
        });
      });
    });

    describe.each`
      markdown                    | selectionRange
      ${`image ${imageMarkdown}`} | ${[4, 4]}
      ${`!2 (issue)`}             | ${[2, 2]}
    `('when textarea cursor is not positioned on an image', ({ markdown, selectionRange }) => {
      beforeEach(() => {
        textArea.value = markdown;
        textArea.setSelectionRange(...selectionRange);
      });

      it('returns null', async () => {
        expect(await resolveSelectedImage(textArea, markdownPreviewPath)).toBe(null);
      });
    });

    describe('when textarea cursor is positioned between images', () => {
      beforeEach(() => {
        const position = imageMarkdown.length + 1;

        textArea.value = `${imageMarkdown}\n\n${imageMarkdown}`;
        textArea.setSelectionRange(position, position);
      });

      it('returns null', async () => {
        expect(await resolveSelectedImage(textArea, markdownPreviewPath)).toBe(null);
      });
    });
  });

  describe('Source Editor', () => {
    let editor;

    beforeEach(() => {
      editor = {
        getSelection: jest.fn().mockReturnValue({
          startLineNumber: 1,
          startColumn: 1,
          endLineNumber: 2,
          endColumn: 2,
        }),
        getValue: jest.fn().mockReturnValue('this is text \n in two lines'),
        selectWithinSelection: jest.fn(),
        replaceSelectedText: jest.fn(),
        moveCursor: jest.fn(),
      };
    });

    it('replaces selected text', () => {
      insertMarkdownText({
        text: editor.getValue,
        tag: '*',
        blockTag: null,
        selected: '',
        wrap: false,
        editor,
      });

      expect(editor.replaceSelectedText).toHaveBeenCalled();
    });

    it('adds block tags on line above and below selection', () => {
      const selected = 'this text \n is multiple \n lines';
      const text = `before \n ${selected} \n after`;

      insertMarkdownText({
        text,
        tag: '',
        blockTag: '***',
        selected,
        wrap: true,
        editor,
      });

      expect(editor.replaceSelectedText).toHaveBeenCalledWith(`***\n${selected}\n***\n`, undefined);
    });

    it('removes block tags on line above and below selection', () => {
      const selected = 'this text\nis multiple\nlines';
      const text = `before\n***\n${selected}\n***\nafter`;

      editor.getSelection = jest.fn().mockReturnValue({
        startLineNumber: 2,
        startColumn: 1,
        endLineNumber: 4,
        endColumn: 2,
        setSelectionRange: jest.fn(),
      });

      insertMarkdownText({
        text,
        tag: '',
        blockTag: '***',
        selected,
        wrap: true,
        editor,
      });

      expect(editor.replaceSelectedText).toHaveBeenCalledWith(`${selected}\n`, undefined);
    });

    describe('when no text is selected', () => {
      beforeEach(() => {
        editor.getSelection = jest.fn().mockReturnValue({
          startLineNumber: 1,
          startColumn: 1,
          endLineNumber: 1,
          endColumn: 1,
        });

        insertMarkdownText({
          text: editor.getValue,
          tag: '*',
          blockTag: null,
          selected: '',
          wrap: true,
          editor,
        });
      });

      it('uses editor to navigate back tag length', () => {
        expect(editor.moveCursor).toHaveBeenCalledWith(-1);
      });
    });

    describe('when there is selected text', () => {
      beforeEach(() => {
        insertMarkdownText({
          text: editor.getValue,
          tag: '*',
          blockTag: null,
          selected: 'foobar',
          wrap: true,
          editor,
        });
      });

      it('does not navigate the editor back', () => {
        expect(editor.selectWithinSelection).not.toHaveBeenCalled();
      });
    });
  });

  describe('repeatCodeBackticks', () => {
    it.each([
      ['````', '```html\\n```'],
      ['```', '`console.log`'],
      ['`````', '````html\\n````'],
      ['``````', '````html\\n````\\n`````html\\n`````'],
    ])('returns %p for markdown %p', (expected, text) => {
      expect(repeatCodeBackticks(text)).toBe(expected);
    });
  });
});
