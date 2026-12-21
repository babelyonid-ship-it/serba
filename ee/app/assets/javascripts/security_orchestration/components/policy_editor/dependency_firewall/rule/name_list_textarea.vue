<script>
import { debounce, isEqual } from 'lodash-es';
import { GlFormInput, GlFormTextarea } from '@gitlab/ui';
import { DEFAULT_DEBOUNCE_AND_THROTTLE_MS } from '~/lib/utils/constants';

const parseItems = (text) => [
  ...new Set(
    text
      .split(/[\n,]+/)
      .map((line) => line.trim())
      .filter(Boolean),
  ),
];

export default {
  name: 'NameListTextarea',
  components: { GlFormInput, GlFormTextarea },
  props: {
    items: {
      type: Array,
      required: false,
      default: () => [],
    },
    placeholder: {
      type: String,
      required: true,
    },
    singleLine: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['input'],
  data() {
    return {
      text: this.joinItems(this.items),
    };
  },
  watch: {
    items(items) {
      if (isEqual(items, this.lastItems)) return;

      this.debouncedEmitChange.cancel();
      this.lastItems = items;
      this.text = this.joinItems(items);
    },
  },
  created() {
    this.lastItems = this.items;
    this.debouncedEmitChange = debounce(this.emitChange, DEFAULT_DEBOUNCE_AND_THROTTLE_MS);
  },
  unmounted() {
    this.debouncedEmitChange.cancel();
  },
  methods: {
    handleInput(text) {
      this.text = text;
      this.debouncedEmitChange(text);
    },
    joinItems(items) {
      return (Array.isArray(items) ? items : []).join(this.singleLine ? ', ' : '\n');
    },
    emitChange(text) {
      const parsed = parseItems(text);
      this.lastItems = parsed;
      this.$emit('input', parsed);
    },
  },
};
</script>

<template>
  <gl-form-input v-if="singleLine" :value="text" :placeholder="placeholder" @input="handleInput" />
  <gl-form-textarea
    v-else
    no-resize
    :value="text"
    :placeholder="placeholder"
    @input="handleInput"
  />
</template>
