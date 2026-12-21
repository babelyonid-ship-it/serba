import { highlightPlugins, registerPlugins } from '~/highlight_js/plugins';
import wrapChildNodes from '~/highlight_js/plugins/wrap_child_nodes';
import wrapBidiChars from '~/highlight_js/plugins/wrap_bidi_chars';

jest.mock('~/highlight_js/plugins/wrap_child_nodes', () => 'wrapChildNodes');
jest.mock('~/highlight_js/plugins/wrap_bidi_chars', () => jest.fn());
jest.mock('~/highlight_js/plugins/wrap_lines', () => 'wrapLines');

describe('index.js', () => {
  describe('highlightPlugins', () => {
    it('returns correct plugins without wrapping lines', () => {
      const result = highlightPlugins('javascript', 'const x = 5;', false);

      expect(result).toHaveLength(3);
      expect(result[0]).toBe(wrapChildNodes);
      expect(typeof result[1]).toBe('function');
      expect(typeof result[2]).toBe('function');
    });

    it('passes the BiDi tooltip to wrapBidiChars', () => {
      const hljsResult = { value: '' };

      highlightPlugins('js', 'code', false, 'Translated tooltip')[1](hljsResult);

      expect(wrapBidiChars).toHaveBeenCalledWith(hljsResult, 'Translated tooltip');
    });

    describe('when shouldWrapLines is true', () => {
      let withoutWrapLines;
      let withWrapLines;

      beforeEach(() => {
        withoutWrapLines = highlightPlugins('js', 'code', false);
        withWrapLines = highlightPlugins('js', 'code', true);
      });

      it('adds wrapLines', () => {
        expect(withoutWrapLines).not.toContain('wrapLines');
        expect(withWrapLines).toContain('wrapLines');
        expect(withWrapLines).toHaveLength(withoutWrapLines.length + 1);
      });
    });
  });

  describe('registerPlugins', () => {
    let mockHljs;

    beforeEach(() => {
      mockHljs = { addPlugin: jest.fn() };
    });

    it('registers each plugin with hljs', () => {
      const mockPlugins = [jest.fn(), jest.fn()];
      registerPlugins(mockHljs, mockPlugins);

      expect(mockHljs.addPlugin).toHaveBeenCalledTimes(2);
      mockPlugins.forEach((plugin) => {
        expect(mockHljs.addPlugin).toHaveBeenCalledWith({
          'after:highlight': plugin,
        });
      });
    });

    describe('when plugins array is empty', () => {
      beforeEach(() => {
        registerPlugins(mockHljs, []);
      });

      it('does nothing', () => {
        expect(mockHljs.addPlugin).not.toHaveBeenCalled();
      });
    });

    describe('when plugins is null or undefined', () => {
      beforeEach(() => {
        registerPlugins(mockHljs, null);
        registerPlugins(mockHljs, undefined);
      });

      it('does nothing', () => {
        expect(mockHljs.addPlugin).not.toHaveBeenCalled();
      });
    });
  });
});
