import { escape } from 'lodash-es';
import { BIDI_CHARS, BIDI_CHARS_CLASS_LIST, BIDI_CHAR_TOOLTIP } from '../constants';

/**
 * Highlight.js plugin for wrapping BIDI chars.
 * This ensures potentially dangerous BIDI characters are highlighted.
 *
 * Plugin API: https://github.com/highlightjs/highlight.js/blob/main/docs/plugin-api.rst
 *
 * @param {Object} Result - an object that represents the highlighted result from Highlight.js
 * @param {String} tooltip - the tooltip text, translated outside of the web worker
 */

function wrapBidiChar(bidiChar, tooltip) {
  return `<span class="${BIDI_CHARS_CLASS_LIST}" title="${escape(tooltip)}">${bidiChar}</span>`;
}

export default (result, tooltip = BIDI_CHAR_TOOLTIP) => {
  let { value } = result;
  BIDI_CHARS.forEach((bidiChar) => {
    if (value.includes(bidiChar)) {
      value = value.replace(bidiChar, wrapBidiChar(bidiChar, tooltip));
    }
  });

  // eslint-disable-next-line no-param-reassign
  result.value = value; // Highlight.js expects the result param to be mutated for plugins to work
};
