<script>
import { GlCollapsibleListbox } from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { SETUP_TOOLS } from '../../../constants';

export default {
  name: 'ArtifactRegistrySetupToolSelector',
  components: {
    GlCollapsibleListbox,
  },
  props: {
    format: {
      type: String,
      required: true,
    },
    selected: {
      type: String,
      required: true,
    },
    tools: {
      type: Array,
      required: false,
      default: null,
    },
  },
  emits: ['select'],
  data() {
    return {
      labelId: uniqueId('setup-tool-label-'),
    };
  },
  computed: {
    options() {
      return this.tools ?? SETUP_TOOLS[this.format] ?? [];
    },
  },
};
</script>

<template>
  <div v-if="options.length">
    <span :id="labelId" class="gl-sr-only">{{ s__('ArtifactRegistry|Build tool') }}</span>
    <gl-collapsible-listbox
      size="small"
      :items="options"
      :selected="selected"
      :toggle-aria-labelled-by="labelId"
      @select="$emit('select', $event)"
    />
  </div>
</template>
