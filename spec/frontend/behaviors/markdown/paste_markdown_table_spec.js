import PasteMarkdownTable from '~/behaviors/markdown/paste_markdown_table';

describe('PasteMarkdownTable', () => {
  let data;

  beforeEach(() => {
    const event = new window.Event('paste');

    Object.defineProperty(event, 'dataTransfer', {
      value: {
        getData: jest.fn().mockImplementation((type) => {
          if (type === 'text/html') {
            return '<table><tr><td>First</td><td>Second</td></tr></table>';
          }
          return 'First\tSecond';
        }),
      },
    });

    data = event.dataTransfer;
  });

  describe('isTable', () => {
    describe('when no HTML data is provided', () => {
      beforeEach(() => {
        data.types = ['text/plain'];
      });

      it('returns false', () => {
        expect(new PasteMarkdownTable(data).isTable()).toBe(false);
      });
    });

    describe('when no text data is provided', () => {
      beforeEach(() => {
        data.types = ['text/html'];
      });

      it('returns false', () => {
        expect(new PasteMarkdownTable(data).isTable()).toBe(false);
      });
    });

    describe('when a table is provided in both text and HTML', () => {
      beforeEach(() => {
        data.types = ['text/html', 'text/plain'];
      });

      it('returns true', () => {
        expect(new PasteMarkdownTable(data).isTable()).toBe(true);
      });
    });

    describe('when no HTML table is included', () => {
      beforeEach(() => {
        data.types = ['text/html', 'text/plain'];
        data.getData = jest.fn().mockImplementation(() => 'nothing');
      });

      it('returns false', () => {
        expect(new PasteMarkdownTable(data).isTable()).toBe(false);
      });
    });

    describe('when the number of rows is not consistent', () => {
      beforeEach(() => {
        data.types = ['text/html', 'text/plain'];
        data.getData = jest.fn().mockImplementation((mimeType) => {
          if (mimeType === 'text/html') {
            return '<table><tr><td>def test<td></tr></table>';
          }
          return "def test\n  'hello'\n";
        });
      });

      it('returns false', () => {
        expect(new PasteMarkdownTable(data).isTable()).toBe(false);
      });
    });

    describe('when the table copy comes from a diff', () => {
      beforeEach(() => {
        data.types = ['text/html', 'text/plain'];
        data.getData = jest.fn().mockImplementation((mimeType) => {
          if (mimeType === 'text/html') {
            return '<table class="diff-wrap-lines"><tr><td>First</td><td>Second</td></tr></table>';
          }
          return 'First\tSecond';
        });
      });

      it('returns false', () => {
        expect(new PasteMarkdownTable(data).isTable()).toBe(false);
      });
    });
  });

  describe('convertToTableMarkdown', () => {
    it('returns a Markdown table', () => {
      data.types = ['text/html', 'text/plain'];
      data.getData = jest.fn().mockImplementation((type) => {
        if (type === 'text/html') {
          return '<table><tr><td>First</td><td>Last</td><tr><td>John</td><td>Doe</td><tr><td>Jane</td><td>Doe</td></table>';
        }
        if (type === 'text/plain') {
          return 'First\tLast\nJohn\tDoe\nJane\tDoe';
        }

        return '';
      });

      const expected = [
        '| First | Last |',
        '|-------|------|',
        '| John  | Doe  |',
        '| Jane  | Doe  |',
      ].join('\n');

      const converter = new PasteMarkdownTable(data);

      expect(converter.isTable()).toBe(true);
      expect(converter.convertToTableMarkdown()).toBe(expected);
    });

    it('returns a Markdown table with rows normalized', () => {
      data.types = ['text/html', 'text/plain'];
      data.getData = jest.fn().mockImplementation((type) => {
        if (type === 'text/html') {
          return '<table><tr><td>First</td><td>Last</td><tr><td>John</td><td>Doe</td><tr><td>Jane</td><td>/td></table>';
        }
        if (type === 'text/plain') {
          return 'First\tLast\nJohn\tDoe\nJane';
        }

        return '';
      });

      const expected = [
        '| First | Last |',
        '|-------|------|',
        '| John  | Doe  |',
        '| Jane  |      |',
      ].join('\n');

      const converter = new PasteMarkdownTable(data);

      expect(converter.isTable()).toBe(true);
      expect(converter.convertToTableMarkdown()).toBe(expected);
    });
  });
});
