import {
  hasDisallowedEmojiQueryChars,
  isEmojiAutocompleteEnabled,
} from '~/lib/utils/emoji_autocomplete';

describe('emoji_autocomplete utils', () => {
  describe('isEmojiAutocompleteEnabled', () => {
    afterEach(() => {
      delete window.gon.emoji_autocomplete_enabled;
    });

    it('returns true by default', () => {
      expect(isEmojiAutocompleteEnabled()).toBe(true);
    });

    describe('when disabled in gon', () => {
      beforeEach(() => {
        window.gon.emoji_autocomplete_enabled = false;
      });

      it('returns false', () => {
        expect(isEmojiAutocompleteEnabled()).toBe(false);
      });
    });
  });

  describe('hasDisallowedEmojiQueryChars', () => {
    it.each(['', 'smile', 'smiling face', '+1', '-1', 'thumbs_up', 'e-mail', '100'])(
      'returns false for valid query "%s"',
      (query) => {
        expect(hasDisallowedEmojiQueryChars(query)).toBe(false);
      },
    );

    it.each([
      ')',
      '-(',
      '/',
      '\\',
      ':',
      '\n',
      '\r',
      '.',
      ',',
      '?',
      '!',
      '@',
      '#',
      '[',
      ']',
      '{',
      '}',
    ])('returns true for disallowed character "%s"', (query) => {
      expect(hasDisallowedEmojiQueryChars(query)).toBe(true);
    });
  });
});
