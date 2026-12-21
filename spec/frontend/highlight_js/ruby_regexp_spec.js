import hljs from 'highlight.js/lib/core';
import ruby from 'highlight.js/lib/languages/ruby';

describe('highlight.js Ruby regexp highlighting with the patches/highlight.js patch applied', () => {
  const highlight = (code) => hljs.highlight(code, { language: 'ruby' }).value;

  beforeAll(() => {
    hljs.registerLanguage('ruby', ruby);
  });

  it('highlights a %r{} literal with nested braces as one regexp span', () => {
    expect(highlight('format: { without: %r{(\\.{2}|\\A/)},')).toContain(
      '<span class="hljs-regexp">%r{(\\.{2}|\\A/)}</span>',
    );
  });

  it('keeps a /.../ regexp with an unmatched { on its own line', () => {
    const [firstLine, secondLine] = highlight('x = /^ext\\s*{\\s*/\nputs "hi"').split('\n');

    expect(firstLine).toBe('x = <span class="hljs-regexp">/^ext\\s*{\\s*/</span>');
    expect(secondLine).not.toContain('</span></span>');
    expect(secondLine).toContain('<span class="hljs-string">&quot;hi&quot;</span>');
  });

  it('highlights #{} inside [...] of a /.../ regexp as hljs-subst', () => {
    expect(highlight('x = /[#{foo}]/')).toContain('<span class="hljs-subst">#{foo}</span>');
  });
});
