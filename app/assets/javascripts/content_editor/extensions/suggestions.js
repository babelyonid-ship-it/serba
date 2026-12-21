import { Node } from '@tiptap/core';
import { VueRenderer } from '@tiptap/vue-2';
import tippy from 'tippy.js';
import Suggestion, { findSuggestionMatch } from '@tiptap/suggestion';
import { PluginKey } from '@tiptap/pm/state';
import { uniqueId } from 'lodash-es';
import { REFERENCE_TYPES } from '~/content_editor/constants/reference_types';
import {
  hasDisallowedEmojiQueryChars,
  isEmojiAutocompleteEnabled,
} from '~/lib/utils/emoji_autocomplete';
import {
  findDuoCodeReviewLevelQuery,
  isDuoCodeReviewLevelEnabled,
} from 'ee_else_ce/content_editor/services/duo_code_review_levels';
import {
  prioritizeCommandsWithFrequent,
  recordFrequentCommandUsage,
} from '~/editor/quick_action_suggestions';
import { MEMBER_COMMAND } from '~/lib/utils/member_commands';
import EmojiSuggestions from '~/emoji/components/emoji_suggestions.vue';
import SuggestionsDropdown from '../components/suggestions_dropdown.vue';
import { COMMANDS } from '../constants';
import CodeBlockHighlight from './code_block_highlight';
import Diagram from './diagram';
import Frontmatter from './frontmatter';
import Code from './code';

const CODE_NODE_TYPES = [CodeBlockHighlight.name, Diagram.name, Frontmatter.name, Code.name];

// No autocompleted name starts with a space, so a space right after a trigger
// character means the author is writing prose, not searching: `Bonjour !` and
// `Statut :` should leave the popup closed. Spaces later in the query still search
// (`:smiling ` narrows the smiling faces, `#login page` finds an issue by title).
function findMatchUnlessQueryStartsWithSpace(config) {
  const match = findSuggestionMatch(config);

  return /^\s/.test(match?.query ?? '') ? null : match;
}

function findEmojiSuggestionMatch(config) {
  const match = findMatchUnlessQueryStartsWithSpace(config);

  return match && hasDisallowedEmojiQueryChars(match.query) ? null : match;
}

const issueReferenceInsertion = ({ params }) => (String(params?.[0]).startsWith('<#') ? '#' : '');

const QUOTED_QUICK_ACTION_REFERENCE_TYPES = {
  [COMMANDS.STATUS]: REFERENCE_TYPES.STATUS,
  [COMMANDS.TYPE]: REFERENCE_TYPES.TYPE,
};

function expandRangeToIncludeText(range, text, tiptapEditor) {
  if (!text) return range;

  const { state } = tiptapEditor;
  const { from, to: originalTo } = range;
  const maxTo = Math.min(from + text.length, state.doc.content.size);
  const docSliceText = state.doc.textBetween(from, maxTo, '\n', '\uFFFC');
  let matchedLen = 0;
  for (; matchedLen < docSliceText.length; matchedLen += 1) {
    if (docSliceText[matchedLen] !== text[matchedLen]) break;
  }
  const expandedTo = Math.max(originalTo, from + matchedLen);
  return { from, to: expandedTo };
}

// Collects usernames already mentioned in the document, in order of first
// appearance. Reads the structured `reference` nodes directly; a `@mention`
// typed inside code never becomes a reference node, so code is excluded for
// free and no text parsing is needed.
function mentionedUsernamesInDoc(doc) {
  const usernames = [];

  doc.descendants((node) => {
    if (node.type.name === 'reference' && node.attrs.referenceType === REFERENCE_TYPES.USER) {
      const text = node.attrs.originalText || node.attrs.text;
      if (text?.startsWith('@')) usernames.push(text.slice(1).toLowerCase());
    }
  });

  return [...new Set(usernames)];
}

function createSuggestionPlugin({
  editor,
  char,
  limit = 5,
  nodeType,
  referenceType,
  cache = true,
  insertionMap = {},
  serializer,
  autocompleteHelper,
  resolveReferenceType,
  dropdownComponent = SuggestionsDropdown,
  matchSuggestion = findMatchUnlessQueryStartsWithSpace,
  ...options
}) {
  let activeReferenceType = referenceType;
  let dismissedAt = null;
  // The props of the suggestion the popup shows, so refined items reach only that popup.
  let shownProps = null;
  // @tiptap/suggestion renders every response with the newest props, whose items stay
  // empty until their own response arrives. Skip those renders so the list does not blank.
  let awaitingItemsFor = null;
  let showRefinedItems;

  const settled = (fetchItems) => async (args) => {
    const awaitedFor = awaitingItemsFor;
    try {
      return await fetchItems(args);
    } finally {
      if (awaitedFor === awaitingItemsFor) awaitingItemsFor = null;
    }
  };

  return Suggestion({
    editor,
    char,
    allowSpaces: true,
    findSuggestionMatch(config) {
      const match = matchSuggestion(config);
      // End the dismissed match even when spaces are valid in its query.
      // A later trigger must start a fresh popup.
      if (match && match.range.from === dismissedAt) return null;

      dismissedAt = null;
      return match;
    },
    pluginKey: new PluginKey(uniqueId('suggestions')),

    command: ({ editor: tiptapEditor, range, props }) => {
      let content;

      if (nodeType === 'link') {
        content = [
          {
            type: 'text',
            text: props.text,
            marks: [{ type: 'link', attrs: props }],
          },
        ];
      } else if (nodeType === 'text') {
        content = [{ type: 'text', text: `${props.text} ` }];
      } else {
        const insertion = insertionMap[props.text];
        const suffix = typeof insertion === 'function' ? insertion(props) : insertion;

        content = [
          { type: nodeType, attrs: props },
          { type: 'text', text: ` ${suffix || ''}` },
        ];
      }

      // Record frequent command usage for slash-commands
      if (char === '/') {
        const name = props?.name || props?.text;
        if (typeof name === 'string' && name.length > 0) {
          recordFrequentCommandUsage(name);
        }
      }

      // Try to expand the range forward to include as much of props.text as possible
      const expandedRange = expandRangeToIncludeText(range, props.text, tiptapEditor);
      tiptapEditor.chain().focus().insertContentAt(expandedRange, content).run();
    },

    items: settled(async ({ query, editor: tiptapEditor }) => {
      // @tiptap/suggestion calls onBeforeStart or onBeforeUpdate right before this.
      const requestedFor = shownProps;
      if (dropdownComponent !== SuggestionsDropdown) return [];
      if (CODE_NODE_TYPES.some((type) => tiptapEditor.isActive(type))) return [];
      const slice = tiptapEditor.state.doc.slice(0, tiptapEditor.state.selection.to);
      const markdownLine = serializer.serialize({ doc: slice.content }).split('\n').pop();
      const prefixCommand = markdownLine.match(/\/\w+/)?.[0];

      activeReferenceType = resolveReferenceType?.(prefixCommand) || referenceType;

      if (
        activeReferenceType === REFERENCE_TYPES.DUO_CODE_REVIEW_LEVEL &&
        findDuoCodeReviewLevelQuery(markdownLine) === null
      ) {
        return [];
      }

      // Like the plain text editor, ask the backend to include users already
      // mentioned in the document, so member quick actions can float them to the top.
      const mentioned =
        activeReferenceType === REFERENCE_TYPES.USER
          ? mentionedUsernamesInDoc(tiptapEditor.state.doc)
          : [];
      const threadParticipants =
        activeReferenceType === REFERENCE_TYPES.USER ? autocompleteHelper.threadParticipants : [];

      const finalize = (data) => {
        // Members keep the backend order (author and participants first), like the
        // plain text editor.
        const keepOrder =
          query ||
          activeReferenceType === REFERENCE_TYPES.DUO_CODE_REVIEW_LEVEL ||
          activeReferenceType === REFERENCE_TYPES.USER;

        return keepOrder ? data : prioritizeCommandsWithFrequent(data);
      };

      return autocompleteHelper
        .getDataSource(activeReferenceType, {
          command: prefixCommand,
          cache,
          limit,
          ...options,
        })
        .search(prefixCommand, query, {
          mentioned,
          threadParticipants,
          onRefine: (refined) => {
            if (requestedFor === shownProps) showRefinedItems?.(finalize(refined));
          },
        })
        .then(finalize);
    }),

    render: () => {
      let component;
      let popup;
      let isHidden = false;

      const getActivePopup = () => popup?.[0];

      showRefinedItems = (items) => {
        if (!isHidden) component?.updateProps({ items });
      };

      const onUpdate = (props) => {
        if (isHidden || props === awaitingItemsFor) return;

        component?.updateProps({
          ...props,
          nodeProps: { referenceType: activeReferenceType },
          loading: false,
        });

        if (!props.clientRect) return;

        getActivePopup()?.setProps({
          getReferenceClientRect: props.clientRect,
        });
      };

      return {
        onBeforeStart: (props) => {
          shownProps = props;
          awaitingItemsFor = props;
          isHidden = false;
          component = new VueRenderer(dropdownComponent, {
            propsData: {
              ...props,
              char,
              nodeType,
              nodeProps: { referenceType: activeReferenceType },
              inputElement: props.editor.view.dom,
              loading: true,
            },
            editor: props.editor,
          });

          if (!props.clientRect) {
            return;
          }

          popup = tippy('body', {
            getReferenceClientRect: props.clientRect,
            appendTo: () => props.editor.view.dom.parentNode || document.body,
            // Matches $gl-new-dropdown-max-width; tippy defaults to 350px
            maxWidth: 456,
            onHide: () => {
              isHidden = true;
              props.editor.view.dom.removeAttribute('aria-activedescendant');
            },
            onShow: () => {
              isHidden = false;
            },
            content: component.element,
            showOnCreate: true,
            interactive: true,
            trigger: 'manual',
            placement: 'bottom-start',
            popperOptions: {
              modifiers: [
                {
                  name: 'flip',
                  enabled: true,
                  options: {
                    fallbackPlacements: ['top-start'],
                  },
                },
                {
                  name: 'preventOverflow',
                  enabled: true,
                  options: {
                    boundary: 'clippingParents',
                  },
                },
              ],
            },
          });
        },

        onBeforeUpdate: (props) => {
          shownProps = props;
          awaitingItemsFor = props;
        },
        onStart: onUpdate,
        onUpdate,

        onKeyDown(props) {
          if (isHidden || !component) return false;

          const { event } = props;

          if (event.key === 'Escape') {
            dismissedAt = props.range?.from;
            event.stopPropagation();
            getActivePopup()?.hide();
            // Recompute the suggestion now, before the next edit can start another match.
            editor.view.dispatch(editor.state.tr);

            return true;
          }

          const handled = component?.ref?.onKeyDown(props) ?? false;

          if (!handled && (event.key === 'Enter' || event.key === 'Tab')) {
            getActivePopup()?.hide();
          }

          return handled;
        },

        onExit() {
          shownProps = null;
          getActivePopup()?.destroy();
          popup = null;
          component?.destroy();
          component = null;
        },
      };
    },
    ...options,
  });
}

export default Node.create({
  name: 'suggestions',

  addOptions() {
    return {
      autocompleteHelper: {},
      serializer: null,
    };
  },

  renderHTML() {
    return ['div'];
  },

  addProseMirrorPlugins() {
    const { serializer, autocompleteHelper } = this.options;

    // eslint-disable-next-line max-params
    const createPlugin = (char, nodeType, referenceType, options = {}) =>
      createSuggestionPlugin({
        editor: this.editor,
        char,
        nodeType,
        referenceType,
        serializer,
        autocompleteHelper,
        ...options,
      });

    return [
      createPlugin('@', 'reference', REFERENCE_TYPES.USER, { limit: 10, filterOnBackend: true }),
      createPlugin('#', 'reference', REFERENCE_TYPES.ISSUE, { filterOnBackend: true }),
      createPlugin('[issue:', 'reference', REFERENCE_TYPES.ISSUE_ALTERNATIVE, {
        filterOnBackend: true,
      }),
      createPlugin('[work_item:', 'reference', REFERENCE_TYPES.WORK_ITEM, {
        filterOnBackend: true,
      }),
      createPlugin('$', 'reference', REFERENCE_TYPES.SNIPPET),
      createPlugin('~', 'referenceLabel', REFERENCE_TYPES.LABEL, { limit: 100 }),
      createPlugin('&', 'reference', REFERENCE_TYPES.EPIC),
      createPlugin('[epic:', 'reference', REFERENCE_TYPES.EPIC_ALTERNATIVE),
      createPlugin('!', 'reference', REFERENCE_TYPES.MERGE_REQUEST),
      createPlugin('[vulnerability:', 'reference', REFERENCE_TYPES.VULNERABILITY, {
        filterOnBackend: true,
      }),
      createPlugin('*iteration:', 'reference', REFERENCE_TYPES.ITERATION),
      createPlugin('"', 'reference', REFERENCE_TYPES.STATUS, {
        limit: 100,
        resolveReferenceType: (prefixCommand) => QUOTED_QUICK_ACTION_REFERENCE_TYPES[prefixCommand],
      }),
      createPlugin('%', 'reference', REFERENCE_TYPES.MILESTONE),
      ...(isDuoCodeReviewLevelEnabled()
        ? [createPlugin('-', 'text', REFERENCE_TYPES.DUO_CODE_REVIEW_LEVEL)]
        : []),
      ...(isEmojiAutocompleteEnabled()
        ? [
            createPlugin(':', 'emoji', REFERENCE_TYPES.EMOJI, {
              dropdownComponent: EmojiSuggestions,
              allow: ({ editor }) => !CODE_NODE_TYPES.some((type) => editor.isActive(type)),
              matchSuggestion: findEmojiSuggestionMatch,
            }),
          ]
        : []),
      createPlugin('[[', 'link', REFERENCE_TYPES.WIKI),
      createPlugin('/', 'reference', REFERENCE_TYPES.COMMAND, {
        cache: false,
        limit: 100,
        startOfLine: true,
        insertionMap: {
          [COMMANDS.LABEL]: '~',
          [COMMANDS.UNLABEL]: '~',
          [COMMANDS.RELABEL]: '~',
          ...Object.fromEntries(Object.values(MEMBER_COMMAND).map((command) => [command, '@'])),
          [COMMANDS.MILESTONE]: '%',
          // Merge requests take `!` references, so only offer `#` when the hint expects an item.
          [COMMANDS.UNLINK]: issueReferenceInsertion,
          [COMMANDS.RELATE]: issueReferenceInsertion,
          [COMMANDS.ITERATION]: '*iteration:',
          [COMMANDS.STATUS]: '"',
          [COMMANDS.TYPE]: '"',
        },
      }),
    ];
  },
});
