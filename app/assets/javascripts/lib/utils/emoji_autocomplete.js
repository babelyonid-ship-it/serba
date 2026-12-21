// Emoji autocomplete can be turned off per-user via the Behavior preference.
export const isEmojiAutocompleteEnabled = () => window.gon?.emoji_autocomplete_enabled !== false;

// Disallow line breaks and punctuation (such as `:)`, `:-)`, `:(`, `:/`) so
// emoticons and new lines close the picker instead of keeping it open.
const DISALLOWED_EMOJI_QUERY_CHARS = `\\r\\n:()\\\\/|<>"'.,;!?=*^~@#$%&[\\]{}`;

const DISALLOWED_EMOJI_QUERY_PATTERN = new RegExp(`[${DISALLOWED_EMOJI_QUERY_CHARS}]`);

export const hasDisallowedEmojiQueryChars = (query) =>
  DISALLOWED_EMOJI_QUERY_PATTERN.test(query ?? '');
