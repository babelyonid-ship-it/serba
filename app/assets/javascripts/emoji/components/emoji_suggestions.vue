<script>
import { uniqueId } from 'lodash-es';
import { getEmojiInfo } from '~/emoji';
import { ENTER_KEY, TAB_KEY } from '~/lib/utils/keys';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { CATEGORY_ROW_HEIGHT, EMOJI_ROW_HEIGHT } from '../constants';
import { getEmojiCategories, searchEmojiByCategory } from './utils';
import VirtualList from './virtual_list.vue';

export default {
  name: 'EmojiSuggestions',
  components: { VirtualList },
  inheritAttrs: false,
  // Popper measures the dropdown before the emoji list finishes loading.
  areaHeight: VirtualList.areaHeight,
  props: {
    query: { type: String, required: false, default: '' },
    inputElement: { type: HTMLElement, required: false, default: null },
    command: { type: Function, required: true },
  },
  data() {
    return {
      id: this.inputElement?.getAttribute('aria-controls') || uniqueId('emoji-suggestions-'),
      allCategories: {},
      loaded: false,
      selectedIndex: -1,
      // Left and Right move the text cursor until Up or Down moves into the grid.
      navigating: false,
      scrollTop: 0,
    };
  },
  computed: {
    categories() {
      if (!this.loaded) return {};
      if (this.query) return searchEmojiByCategory(this.query);
      return this.allCategories;
    },
    rows() {
      return Object.entries(this.categories).flatMap(([category, { emojis, top }]) =>
        emojis.map((names, index) => ({
          category,
          names,
          top: top + CATEGORY_ROW_HEIGHT + index * EMOJI_ROW_HEIGHT,
        })),
      );
    },
    items() {
      return this.rows.flatMap((row, rowIndex) =>
        row.names.map((name, column) => ({ ...row, name, rowIndex, column })),
      );
    },
    selected() {
      return this.items[this.selectedIndex];
    },
  },
  watch: {
    categories: {
      immediate: true,
      handler() {
        this.selectedIndex = this.query && this.items.length ? 0 : -1;
        this.navigating = false;
        this.scrollTop = 0;
      },
    },
    selected: 'updateActiveDescendant',
  },
  async mounted() {
    this.isMounted = true;
    try {
      const categories = await getEmojiCategories();
      if (!this.isMounted) return;
      this.allCategories = categories;
      this.loaded = true;
    } catch (error) {
      // Leave the popup closed if emoji data fails to load.
      Sentry.captureException(error);
    }
  },
  beforeUnmount() {
    this.isMounted = false;
    this.inputElement?.removeAttribute('aria-activedescendant');
  },
  methods: {
    updateActiveDescendant() {
      if (!this.selected) {
        this.inputElement?.removeAttribute('aria-activedescendant');
        return;
      }

      const { category, name, top } = this.selected;
      this.inputElement?.setAttribute(
        'aria-activedescendant',
        `${this.id}-${encodeURIComponent(category)}-${name}`,
      );
      if (top < this.scrollTop + CATEGORY_ROW_HEIGHT) {
        this.scrollTop = Math.max(0, top - CATEGORY_ROW_HEIGHT);
      } else if (top + EMOJI_ROW_HEIGHT > this.scrollTop + VirtualList.areaHeight) {
        this.scrollTop = top + EMOJI_ROW_HEIGHT - VirtualList.areaHeight;
      }
    },
    selectEmoji({ emoji: name }) {
      const emoji = getEmojiInfo(name, false);
      if (!emoji) return;

      this.command({
        name,
        text: emoji.e || `:${name}:`,
        moji: emoji.e,
        title: emoji.d,
        unicodeVersion: emoji.u,
      });
    },
    // eslint-disable-next-line vue/no-unused-properties -- Called by the suggestion popup controller.
    onKeyDown({ event }) {
      // keyCode 229 indicates an IME composition event in progress.
      if (event.isComposing || event.keyCode === 229 || !this.items.length) return false;

      if ([ENTER_KEY, TAB_KEY].includes(event.key)) {
        if (!this.selected) return false;
        this.selectEmoji({ emoji: this.selected.name });
        return true;
      }

      if (!['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown'].includes(event.key)) return false;

      const horizontal = event.key === 'ArrowLeft' || event.key === 'ArrowRight';
      if (horizontal && !this.navigating) return false;
      this.navigating = true;

      if (!this.selected) {
        this.selectedIndex = event.key === 'ArrowUp' ? this.items.length - 1 : 0;
      } else if (horizontal) {
        const delta = event.key === 'ArrowLeft' ? -1 : 1;
        this.selectedIndex = (this.selectedIndex + delta + this.items.length) % this.items.length;
      } else {
        const delta = event.key === 'ArrowUp' ? -1 : 1;
        const rowIndex = (this.selected.rowIndex + delta + this.rows.length) % this.rows.length;
        const column = Math.min(this.selected.column, this.rows[rowIndex].names.length - 1);
        this.selectedIndex = this.items.findIndex(
          (item) => item.rowIndex === rowIndex && item.column === column,
        );
      }
      return true;
    },
  },
};
</script>

<template>
  <div class="content-editor-suggestions-dropdown" @mousedown.prevent>
    <div
      v-if="items.length > 0"
      :id="id"
      class="emoji-picker emoji-suggestions gl-max-w-full gl-rounded-base gl-bg-dropdown gl-shadow-md"
      :style="{ minHeight: `${$options.areaHeight}px` }"
      role="listbox"
      :aria-label="__('Choose emoji')"
    >
      <virtual-list
        :categories="categories"
        :scroll-top="scrollTop"
        :active-emoji="selected?.name"
        :active-category="selected?.category"
        :id-prefix="id"
        @select-emoji="selectEmoji"
        @scroll="scrollTop = $event.offset"
      />
    </div>
  </div>
</template>
