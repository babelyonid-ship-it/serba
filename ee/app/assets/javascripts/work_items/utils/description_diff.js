import { escape } from 'lodash-es';

const CHANGED_CLASS_REGEX = /\b(addition|deletion)\b/;

export const DIFF_GAP = '…';

/**
 * Keeps only the lines of a description diff that hold an addition or a deletion, and marks
 * each run of skipped lines, before, between or after them, with `DIFF_GAP`.
 *
 * The diff is a flat list of `<span class="idiff">` segments, as built by
 * `Gitlab::Diff::CharDiff#to_html`, so a segment can span several lines.
 *
 * @param {string} diffHtml The `DescriptionVersion.diff` HTML.
 * @returns {string} The changed lines as diff HTML, or `diffHtml` when no line changed.
 */
export const getChangedDiffLines = (diffHtml) => {
  const { body } = new DOMParser().parseFromString(diffHtml, 'text/html');
  const lines = [[]];

  body.childNodes.forEach((node) => {
    const className = node.nodeType === Node.ELEMENT_NODE ? node.className : '';

    node.textContent.split('\n').forEach((text, index) => {
      if (index > 0) lines.push([]);
      if (text) lines.at(-1).push({ text, className });
    });
  });

  const changedIndexes = lines.flatMap((segments, index) =>
    segments.some(({ className }) => CHANGED_CLASS_REGEX.test(className)) ? [index] : [],
  );

  if (!changedIndexes.length) return diffHtml;

  // Blank lines at either end are not worth a gap of their own.
  const textIndexes = lines.flatMap((segments, index) => (segments.length ? [index] : []));
  const html = changedIndexes.flatMap((lineIndex, position) => {
    const lineHtml = lines[lineIndex]
      .map(({ text, className }) => `<span class="${escape(className)}">${escape(text)}</span>`)
      .join('');
    const followsGap =
      position > 0 ? lineIndex - changedIndexes[position - 1] > 1 : lineIndex > textIndexes[0];

    return followsGap ? [DIFF_GAP, lineHtml] : [lineHtml];
  });

  if (changedIndexes.at(-1) < textIndexes.at(-1)) html.push(DIFF_GAP);

  return html.join('\n');
};
