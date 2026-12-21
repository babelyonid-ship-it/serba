import { serialize, builders } from '../../serialization_utils';

const {
  paragraph,
  bulletList,
  orderedList,
  listItem,
  horizontalRule,
  blockquote,
  codeBlock,
  table,
  tableRow,
  tableHeader,
  tableCell,
  taskList,
  taskItem,
} = builders;

it('correctly serializes bullet list', () => {
  expect(
    serialize(
      bulletList(
        listItem(paragraph('list item 1')),
        listItem(paragraph('list item 2')),
        listItem(paragraph('list item 3')),
      ),
    ),
  ).toBe(
    `
* list item 1
* list item 2
* list item 3
      `.trim(),
  );
});

it('correctly serializes bullet list with different bullet styles', () => {
  expect(
    serialize(
      bulletList(
        { bullet: '+' },
        listItem(paragraph('list item 1')),
        listItem(paragraph('list item 2')),
        listItem(
          paragraph('list item 3'),
          bulletList(
            { bullet: '-' },
            listItem(paragraph('sub-list item 1')),
            listItem(paragraph('sub-list item 2')),
          ),
        ),
      ),
    ),
  ).toBe(
    `
+ list item 1
+ list item 2
+ list item 3
  - sub-list item 1
  - sub-list item 2
      `.trim(),
  );
});

it('correctly serializes a list item that opens with a blockquote', () => {
  expect(
    serialize(
      bulletList(
        { bullet: '-' },
        listItem(blockquote(paragraph('quoted')), paragraph('after')),
        listItem(paragraph('plain')),
      ),
    ),
  ).toBe(
    `
- > quoted

  after
- plain
      `.trim(),
  );
});

it('correctly serializes a list item that opens with a nested list', () => {
  expect(
    serialize(
      bulletList(
        { bullet: '-' },
        listItem(bulletList({ bullet: '-' }, listItem(paragraph('nested item')))),
      ),
    ),
  ).toBe('- - nested item');
});

it('correctly serializes a list item that opens with a code block', () => {
  expect(serialize(bulletList({ bullet: '-' }, listItem(codeBlock('code'))))).toBe(
    `
- \`\`\`
  code
  \`\`\`
      `.trim(),
  );
});

it('correctly serializes a list item that opens with a table', () => {
  expect(
    serialize(
      bulletList(
        { bullet: '-' },
        listItem(
          table(
            tableRow(tableHeader(paragraph('a')), tableHeader(paragraph('b'))),
            tableRow(tableCell(paragraph('1')), tableCell(paragraph('2'))),
          ),
        ),
      ),
    ).trim(),
  ).toBe(
    `
- | a | b |
  |---|---|
  | 1 | 2 |
      `.trim(),
  );
});

it('correctly serializes a list item that opens with a task list', () => {
  expect(
    serialize(
      bulletList({ bullet: '-' }, listItem(taskList({ bullet: '-' }, taskItem(paragraph('task'))))),
    ),
  ).toBe('- - [ ] task');
});

it.each(['-', '*'])(
  'serializes a rule that opens a list item with "%s" bullets so it stays in the item',
  (bullet) => {
    expect(serialize(bulletList({ bullet }, listItem(horizontalRule(), paragraph('after'))))).toBe(
      `${bullet} ___\n\n  after`,
    );
  },
);

it.each`
  bullet | expected
  ${'-'} | ${'- - + '}
  ${'*'} | ${'* * + '}
`(
  'serializes three empty nested lists with "$bullet" bullets so they do not read as a rule',
  ({ bullet, expected }) => {
    expect(
      serialize(
        bulletList(
          { bullet },
          listItem(bulletList({ bullet }, listItem(bulletList({ bullet }, listItem(paragraph()))))),
        ),
      ),
    ).toBe(expected);
  },
);

it.each`
  shape                             | doc                                                                                                                                             | expected
  ${'two empty nested lists'}       | ${() => bulletList({ bullet: '-' }, listItem(bulletList({ bullet: '-' }, listItem(paragraph()))))}                                              | ${'- - '}
  ${'three nested lists with text'} | ${() => bulletList({ bullet: '-' }, listItem(bulletList({ bullet: '-' }, listItem(bulletList({ bullet: '-' }, listItem(paragraph('item')))))))} | ${'- - - item'}
  ${'a nested list with text'}      | ${() => bulletList({ bullet: '-' }, listItem(bulletList({ bullet: '-' }, listItem(paragraph('item')))))}                                        | ${'- - item'}
`('keeps the bullets of $shape', ({ doc, expected }) => {
  expect(serialize(doc())).toBe(expected);
});

it('serializes empty nested lists that open a later item so they do not read as a rule', () => {
  expect(
    serialize(
      bulletList(
        { bullet: '-' },
        listItem(paragraph('first')),
        listItem(
          bulletList({ bullet: '-' }, listItem(bulletList({ bullet: '-' }, listItem(paragraph())))),
        ),
      ),
    ),
  ).toBe('- first\n- - + ');
});

it.each`
  parent                               | doc                                                                                                                                                                              | expected
  ${'a bullet list of another marker'} | ${() => bulletList({ bullet: '-' }, listItem(bulletList({ bullet: '*' }, listItem(bulletList({ bullet: '*' }, listItem(bulletList({ bullet: '*' }, listItem(paragraph()))))))))} | ${'- * * + '}
  ${'an ordered list'}                 | ${() => orderedList(listItem(bulletList({ bullet: '*' }, listItem(bulletList({ bullet: '*' }, listItem(bulletList({ bullet: '*' }, listItem(paragraph()))))))))}                 | ${'1. * * + '}
`(
  'serializes three empty nested lists under $parent so they do not read as a rule',
  ({ doc, expected }) => {
    expect(serialize(doc())).toBe(expected);
  },
);
