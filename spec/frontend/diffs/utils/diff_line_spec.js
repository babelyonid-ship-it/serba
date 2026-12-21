import { diffLineToString } from '~/diffs/utils/diff_line';

describe('diffs/utils/diff_line', () => {
  describe('diffLineToString', () => {
    describe('when text is present', () => {
      it('returns text directly', () => {
        expect(diffLineToString({ text: 'plain text', rich_text: '<b>ignored</b>' })).toBe(
          'plain text',
        );
      });
    });

    describe('when text is absent', () => {
      it('strips HTML tags from rich_text', () => {
        expect(diffLineToString({ rich_text: '<span>hello</span>' })).toBe('hello');
      });
    });

    it('unescapes HTML entities from rich_text', () => {
      expect(diffLineToString({ rich_text: '<span>&lt;div&gt;</span>' })).toBe('<div>');
    });

    it('replaces escaped newline sequences with \uE000', () => {
      expect(diffLineToString({ rich_text: '<span>hello\\nworld</span>' })).toBe(
        'hello\uE000world',
      );
    });

    it('removes actual newline characters', () => {
      expect(diffLineToString({ rich_text: '<span>hello\nworld</span>' })).toBe('helloworld');
    });
  });
});
