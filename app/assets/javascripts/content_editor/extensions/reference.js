import { unescape } from 'lodash-es';
import { Node, InputRule } from '@tiptap/core';
import { VueNodeViewRenderer } from '@tiptap/vue-2';
import {
  absolutePositionToRelativePosition,
  relativePositionToAbsolutePosition,
  ySyncPluginKey,
} from 'y-prosemirror';
import { compareRelativePositions } from 'yjs';
import ReferenceWrapper from '../components/wrappers/reference.vue';
import { PARSE_HTML_PRIORITY_HIGHEST } from '../constants';

const referencePattern =
  /(?:^|[\s([{])([\w/]*([#!&%$@~]|\[vulnerability:)[\w./-]*\w(\+?s?\]?))(?:[.,:;!?()[\]{}]?[\s\n])/;

const getAnchor = (element) => {
  if (element.nodeName === 'A') return element;
  return element.querySelector('a');
};

const canResolveReferenceAt = (editor, position, reference) => {
  if (editor.isDestroyed || position === null) return false;

  const { doc } = editor.state;
  if (position < 0 || position + reference.length > doc.content.size) return false;

  const { parent, nodeAfter } = doc.resolve(position);
  return (
    !parent.type.spec.code &&
    nodeAfter?.text?.startsWith(reference) &&
    !nodeAfter.marks.some((mark) => mark.type.name === 'link' || mark.type.spec.code)
  );
};

const trackCollaborativePosition = (state, position) => {
  const sync = ySyncPluginKey.getState(state);
  if (!sync) return null;

  const { doc, type, binding } = sync;
  const relativeAt = (pos) => absolutePositionToRelativePosition(pos, type, binding.mapping);
  const anchor = relativeAt(position);

  return () => {
    const pos = relativePositionToAbsolutePosition(doc, type, anchor, binding.mapping);
    // A deleted Yjs anchor can resolve to the next character, even another identical reference.
    return pos !== null && compareRelativePositions(anchor, relativeAt(pos)) ? pos : null;
  };
};

const stillMatchesReference = (doc, position, reference) => {
  const { parent, parentOffset } = doc.resolve(position);
  // Include the leading separator and up to two trailing characters (punctuation and whitespace).
  const contextEnd = Math.min(parent.content.size, parentOffset + reference.length + 2);
  const context = parent.textBetween(
    Math.max(0, parentOffset - 1),
    contextEnd,
    '',
    (node) => node.type.spec.toText?.({ node }) ?? '\uFFFC',
  );
  // Enter splits the paragraph without leaving a whitespace character in its text.
  const delimiter = contextEnd === parent.content.size ? '\n' : '';
  return `${context}${delimiter}`.match(referencePattern)?.[1] === reference;
};

export default Node.create({
  name: 'reference',

  inline: true,

  group: 'inline',

  atom: true,

  addOptions() {
    return {
      assetResolver: null,
    };
  },

  addAttributes() {
    return {
      className: {
        default: null,
        parseHTML: (element) => getAnchor(element).className,
      },
      referenceType: {
        default: null,
        parseHTML: (element) => getAnchor(element).dataset.referenceType,
      },
      originalText: {
        default: null,
        // `data-original` carries the reference as HTML-escaped text (Banzai ReferenceFilter#data_attributes_for)
        parseHTML: (element) => {
          const { original } = getAnchor(element).dataset;
          return original === undefined ? null : unescape(original);
        },
      },
      href: {
        default: null,
        parseHTML: (element) => getAnchor(element).getAttribute('href'),
      },
      text: {
        default: null,
        parseHTML: (element) => getAnchor(element).textContent,
      },
    };
  },

  addCommands() {
    return {
      insertQuickAction:
        () =>
        ({ commands }) =>
          commands.insertContent('<p>/</p>'),
      unlinkReferencesInSelection:
        () =>
        ({ chain }) => {
          const { serializer } = this.options;
          const { state } = this.editor;
          const { from, to } = state.selection;

          let removedLength = 0;
          let addedLength = 0;
          let c = chain();

          state.doc.nodesBetween(from, to, (node, pos) => {
            if (!node.type.name.includes('reference')) return;

            const start = pos - removedLength + addedLength;
            const end = start + node.nodeSize;
            const slice = state.doc.slice(pos, pos + node.nodeSize);
            const text = serializer.serialize({ doc: slice.content });

            c = c.deleteRange({ from: start, to: end }).insertContentAt(start, text);

            removedLength += node.nodeSize;
            addedLength += text.length;
          });

          return c.setTextSelection({ from, to: to - removedLength + addedLength }).run();
        },
    };
  },

  addInputRules() {
    const { editor } = this;
    const { assetResolver } = this.options;
    const referenceTypes = {
      '#': 'issue',
      '!': 'merge_request',
      '&': 'epic',
      '%': 'milestone',
      $: 'snippet',
      '@': 'user',
      '~': 'label',
      '[vulnerability:': 'vulnerability',
    };
    const nodeTypes = {
      label: editor.schema.nodes.referenceLabel,
      default: editor.schema.nodes.reference,
    };

    return [
      new InputRule({
        find: new RegExp(`${referencePattern.source}$`),
        handler: async ({ match, range }) => {
          const [, referenceId, referenceSymbol, expansionType] = match;
          const referenceType = referenceTypes[referenceSymbol];

          let position = range.from + match[0].indexOf(referenceId);
          // A text input event can supply the reference and its delimiter together.
          if (position + referenceId.length > editor.state.selection.from) await Promise.resolve();
          if (!canResolveReferenceAt(editor, position, referenceId)) return;

          const collaborativePosition = trackCollaborativePosition(editor.state, position);
          const mapPosition = ({ transaction }) => {
            if (position === null) return;
            if (collaborativePosition && transaction.getMeta(ySyncPluginKey)?.isChangeOrigin) {
              position = collaborativePosition();
              return;
            }
            const mapped = transaction.mapping.mapResult(position);
            position = mapped.deleted ? null : mapped.pos;
          };

          editor.on('transaction', mapPosition);
          const { href, text, expandedText, fullyExpandedText, backgroundColor } =
            await assetResolver
              .resolveReference(referenceId)
              .finally(() => editor.off('transaction', mapPosition));

          if (!text || !canResolveReferenceAt(editor, position, referenceId)) return;
          if (!stillMatchesReference(editor.state.doc, position, referenceId)) return;

          let referenceText = text;
          if (expansionType === '+') referenceText = expandedText || text;
          if (expansionType === '+s') referenceText = fullyExpandedText || text;

          const nodeType = nodeTypes[referenceType] || nodeTypes.default;

          editor.view.dispatch(
            editor.state.tr.replaceWith(position, position + referenceId.length, [
              nodeType.create({
                referenceType,
                originalText: referenceId,
                color: backgroundColor,
                href,
                text: referenceText,
              }),
            ]),
          );
        },
      }),
    ];
  },

  parseHTML() {
    return [
      {
        tag: 'a.gfm[data-reference-type]:not([data-link=true])',
        priority: PARSE_HTML_PRIORITY_HIGHEST,
      },
    ];
  },

  renderHTML({ node }) {
    return [
      'gl-reference',
      {
        'data-reference-type': node.attrs.referenceType,
        'data-original-text': node.attrs.originalText,
        href: node.attrs.href,
        text: node.attrs.text,
      },
      node.attrs.text,
    ];
  },

  addNodeView() {
    return new VueNodeViewRenderer(ReferenceWrapper);
  },
});
