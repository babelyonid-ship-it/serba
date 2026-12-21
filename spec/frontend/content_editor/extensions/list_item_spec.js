import { builders } from 'prosemirror-test-builder';
import ListItem from '~/content_editor/extensions/list_item';
import createMarkdownDeserializer from '~/content_editor/services/gl_api_markdown_deserializer';
import MarkdownSerializer from '~/content_editor/services/markdown_serializer';
import { createTiptapEditor, triggerNodeInputRule } from '../test_utils';

jest.mock('~/emoji');

describe('content_editor/extensions/list_item', () => {
  let tiptapEditor;

  beforeEach(() => {
    tiptapEditor = createTiptapEditor([]);
  });

  it('sets the draggable option to true', () => {
    expect(ListItem.config.draggable).toBe(true);
  });

  it('still fills an empty list item with a paragraph', () => {
    const { listItem, paragraph } = builders(tiptapEditor.schema);

    expect(tiptapEditor.schema.nodes.listItem.createAndFill().toJSON()).toEqual(
      listItem(paragraph()).toJSON(),
    );
  });

  describe('a block other than a paragraph opening a list item', () => {
    // Each html fixture is the backend's own render of the markdown beside it.
    const deserialize = (html, markdown) =>
      createMarkdownDeserializer({ render: () => Promise.resolve({ body: html }) }).deserialize({
        schema: tiptapEditor.schema,
        markdown,
      });

    it.each`
      block                        | firstChild      | markdown                   | serialized                   | html
      ${'a blockquote'}            | ${'blockquote'} | ${'- > Blockquote'}        | ${undefined}                 | ${'<ul data-sourcepos="1:1-1:14" dir="auto">\n<li data-sourcepos="1:1-1:14">\n<blockquote data-sourcepos="1:3-1:14">\n<p data-sourcepos="1:5-1:14">Blockquote</p>\n</blockquote>\n</li>\n</ul>'}
      ${'a blockquote, ordered'}   | ${'blockquote'} | ${'1. > Quoted\n2. plain'} | ${undefined}                 | ${'<ol data-sourcepos="1:1-2:8" dir="auto">\n<li data-sourcepos="1:1-1:11">\n<blockquote data-sourcepos="1:4-1:11">\n<p data-sourcepos="1:6-1:11">Quoted</p>\n</blockquote>\n</li>\n<li data-sourcepos="2:1-2:8">plain</li>\n</ol>'}
      ${'a multiline blockquote'}  | ${'blockquote'} | ${'- >>>\n  multi\n  >>>'} | ${'- >>>\n  multi\n\n  >>>'} | ${'<ul data-sourcepos="1:1-3:5" dir="auto">\n<li data-sourcepos="1:1-3:5">\n<blockquote data-sourcepos="1:3-3:5">\n<p data-sourcepos="2:3-2:7">multi</p>\n</blockquote>\n</li>\n</ul>'}
      ${'a nested list'}           | ${'bulletList'} | ${'- - nested item'}       | ${undefined}                 | ${'<ul data-sourcepos="1:1-1:15" dir="auto">\n<li data-sourcepos="1:1-1:15">\n<ul data-sourcepos="1:3-1:15">\n<li data-sourcepos="1:3-1:15">nested item</li>\n</ul>\n</li>\n</ul>'}
      ${'a code block'}            | ${'codeBlock'}  | ${'- ```\n  code\n  ```'}  | ${undefined}                 | ${'<ul data-sourcepos="1:1-3:5" dir="auto">\n<li data-sourcepos="1:1-3:5">\n<div class="gl-relative markdown-code-block js-markdown-code"><pre data-sourcepos="1:3-3:5" class="code highlight js-syntax-highlight language-plaintext" v-pre="true"><code><span id="LC1" class="line" data-lang="plaintext">code</span></code></pre><copy-code></copy-code><insert-code-snippet></insert-code-snippet></div>\n</li>\n</ul>'}
      ${'a heading'}               | ${'heading'}    | ${'- # Heading'}           | ${undefined}                 | ${'<ul data-sourcepos="1:1-1:11" dir="auto">\n<li data-sourcepos="1:1-1:11">\n<h1 id="user-content-heading" data-sourcepos="1:3-1:11">Heading<a href="#heading" aria-label="Link to heading \'Heading\'" data-heading-content="Heading" class="anchor"></a></h1>\n</li>\n</ul>'}
      ${'a blockquote, then text'} | ${'blockquote'} | ${'- > Quoted\n\n  after'} | ${undefined}                 | ${'<ul data-sourcepos="1:1-3:7" dir="auto">\n<li data-sourcepos="1:1-3:7">\n<blockquote data-sourcepos="1:3-1:10">\n<p data-sourcepos="1:5-1:10">Quoted</p>\n</blockquote>\n<p data-sourcepos="3:3-3:7">after</p>\n</li>\n</ul>'}
    `(
      'keeps $block inside the list item it opens',
      async ({ firstChild, markdown, serialized, html }) => {
        const { document } = await deserialize(html, markdown);

        expect(document.childCount).toBe(1);
        expect(document.firstChild.firstChild.type.name).toBe('listItem');
        expect(document.firstChild.firstChild.firstChild.type.name).toBe(firstChild);
        expect(new MarkdownSerializer().serialize({ doc: document })).toBe(serialized ?? markdown);
      },
    );
  });

  describe('toggling a blockquote inside a list item', () => {
    let nodes;
    let toggleResult;

    beforeEach(() => {
      nodes = builders(tiptapEditor.schema);
    });

    describe('when the cursor is in a list item with text', () => {
      beforeEach(() => {
        const { doc, bulletList, listItem, paragraph } = nodes;

        tiptapEditor.commands.setContent(doc(bulletList(listItem(paragraph('one')))).toJSON());
        const insideOne = 4;
        tiptapEditor.commands.setTextSelection(insideOne);
        toggleResult = tiptapEditor.commands.toggleBlockquote();
      });

      it('wraps the content of the list item', () => {
        const { doc, bulletList, listItem, paragraph, blockquote } = nodes;

        expect(toggleResult).toBe(true);
        expect(tiptapEditor.getJSON()).toEqual(
          doc(bulletList(listItem(blockquote(paragraph('one'))))).toJSON(),
        );
      });
    });

    describe('when the cursor is in an empty list item', () => {
      beforeEach(() => {
        const { doc, bulletList, listItem, paragraph } = nodes;

        tiptapEditor.commands.setContent(doc(bulletList(listItem(paragraph()))).toJSON());
        const insideEmptyParagraph = 3;
        tiptapEditor.commands.setTextSelection(insideEmptyParagraph);
        toggleResult = tiptapEditor.commands.toggleBlockquote();
      });

      it('wraps the empty list item', () => {
        const { doc, bulletList, listItem, paragraph, blockquote } = nodes;

        expect(toggleResult).toBe(true);
        expect(tiptapEditor.getJSON()).toEqual(
          doc(bulletList(listItem(blockquote(paragraph())))).toJSON(),
        );
      });
    });
  });

  describe('typing a block shortcut at the start of a list item', () => {
    it.each`
      shortcut | block
      ${'> '}  | ${({ blockquote, paragraph }) => blockquote(paragraph('one'))}
      ${'# '}  | ${({ heading }) => heading({ level: 1 }, 'one')}
      ${'- '}  | ${({ bulletList, listItem, paragraph }) => bulletList(listItem(paragraph('one')))}
    `('turns "$shortcut" into the block it starts', ({ shortcut, block }) => {
      const nodes = builders(tiptapEditor.schema);
      const { doc, bulletList, listItem, paragraph } = nodes;

      tiptapEditor.commands.setContent(doc(bulletList(listItem(paragraph('one')))).toJSON());
      const startOfOne = 3;
      tiptapEditor.commands.setTextSelection(startOfOne);
      triggerNodeInputRule({ tiptapEditor, inputRuleText: shortcut });

      expect(tiptapEditor.getJSON()).toEqual(doc(bulletList(listItem(block(nodes)))).toJSON());
    });
  });

  describe('typing a rule at the start of a list item', () => {
    let nodes;

    beforeEach(() => {
      nodes = builders(tiptapEditor.schema);
      const { doc, bulletList, listItem, paragraph } = nodes;

      tiptapEditor.commands.setContent(
        doc(bulletList({ bullet: '-' }, listItem(paragraph('one')))).toJSON(),
      );
      const startOfOne = 3;
      tiptapEditor.commands.setTextSelection(startOfOne);
      triggerNodeInputRule({ tiptapEditor, inputRuleText: '---' });
    });

    it('keeps the rule inside the list item', () => {
      const { doc, bulletList, listItem, paragraph, horizontalRule } = nodes;

      expect(tiptapEditor.getJSON()).toEqual(
        doc(bulletList({ bullet: '-' }, listItem(horizontalRule(), paragraph('one')))).toJSON(),
      );
    });

    it('keeps the rule inside the list item through a save', () => {
      expect(new MarkdownSerializer().serialize({ doc: tiptapEditor.state.doc })).toBe(
        '- ___\n\n  one',
      );
    });
  });

  describe('editing around a list item that opens with a blockquote', () => {
    let quoteFirstList;
    let nodes;

    beforeEach(() => {
      nodes = builders(tiptapEditor.schema);
      const { doc, bulletList, listItem, paragraph, blockquote } = nodes;

      quoteFirstList = doc(
        bulletList(listItem(blockquote(paragraph('one'))), listItem(paragraph('two'))),
      );
      tiptapEditor.commands.setContent(quoteFirstList.toJSON());
    });

    describe('when the next item is sunk into it', () => {
      let sinkResult;

      beforeEach(() => {
        const insideTwo = 13;
        tiptapEditor.commands.setTextSelection(insideTwo);
        sinkResult = tiptapEditor.commands.sinkListItem('listItem');
      });

      it('nests the next item inside it', () => {
        const { doc, bulletList, listItem, paragraph, blockquote } = nodes;

        expect(sinkResult).toBe(true);
        expect(tiptapEditor.getJSON()).toEqual(
          doc(
            bulletList(
              listItem(blockquote(paragraph('one')), bulletList(listItem(paragraph('two')))),
            ),
          ).toJSON(),
        );
      });

      describe('and then lifted back out', () => {
        let liftResult;

        beforeEach(() => {
          liftResult = tiptapEditor.commands.liftListItem('listItem');
        });

        it('restores the original list', () => {
          expect(liftResult).toBe(true);
          expect(tiptapEditor.getJSON()).toEqual(quoteFirstList.toJSON());
        });
      });
    });

    describe('when joining backward from the start of the blockquote', () => {
      let joinResult;

      beforeEach(() => {
        const startOfQuotedOne = 4;
        tiptapEditor.commands.setTextSelection(startOfQuotedOne);
        joinResult = tiptapEditor.commands.joinBackward();
      });

      it('unwraps the blockquote', () => {
        const { doc, bulletList, listItem, paragraph } = nodes;

        expect(joinResult).toBe(true);
        expect(tiptapEditor.getJSON()).toEqual(
          doc(bulletList(listItem(paragraph('one')), listItem(paragraph('two')))).toJSON(),
        );
      });
    });
  });
});
