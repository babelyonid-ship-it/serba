<script>
import { GlCollapsibleListbox, GlIcon } from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { s__ } from '~/locale';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import {
  AI_CATALOG_ITEM_TYPE_FILTER_ALL,
  AI_CATALOG_ITEM_TYPE_FILTER_AGENTS,
  AI_CATALOG_ITEM_TYPE_FILTER_FLOWS,
  AI_CATALOG_ITEM_TYPE_FILTER_SKILLS,
} from '../constants';

const ITEM_TYPE_FILTER_OPTIONS = [
  { value: AI_CATALOG_ITEM_TYPE_FILTER_ALL, text: s__('AICatalog|All items') },
  { value: AI_CATALOG_ITEM_TYPE_FILTER_AGENTS, text: s__('AICatalog|Agents'), icon: 'agent-ai' },
  { value: AI_CATALOG_ITEM_TYPE_FILTER_FLOWS, text: s__('AICatalog|Flows'), icon: 'flow-ai' },
  { value: AI_CATALOG_ITEM_TYPE_FILTER_SKILLS, text: s__('AICatalog|Skills'), icon: 'document' },
];

export default {
  name: 'AiCatalogItemTypeDropdown',
  components: {
    GlCollapsibleListbox,
    GlIcon,
  },
  mixins: [glFeatureFlagsMixin()],
  props: {
    value: {
      type: String,
      required: false,
      default: AI_CATALOG_ITEM_TYPE_FILTER_ALL,
    },
  },
  emits: ['select'],
  data() {
    return {
      toggleId: uniqueId('item-type-toggle-'),
    };
  },
  computed: {
    items() {
      return ITEM_TYPE_FILTER_OPTIONS.filter(
        ({ value }) =>
          value !== AI_CATALOG_ITEM_TYPE_FILTER_SKILLS || this.glFeatures.aiCatalogSkills,
      );
    },
    selected() {
      return this.items.some(({ value }) => value === this.value)
        ? this.value
        : AI_CATALOG_ITEM_TYPE_FILTER_ALL;
    },
  },
  methods: {
    onSelect(value) {
      if (value !== this.selected) {
        this.$emit('select', value);
      }
    },
  },
};
</script>

<template>
  <gl-collapsible-listbox
    :toggle-id="toggleId"
    :items="items"
    :selected="selected"
    :header-text="s__('AICatalog|Type')"
    @select="onSelect"
  >
    <template #list-item="{ item }">
      <span class="gl-flex gl-items-center gl-gap-3">
        <gl-icon v-if="item.icon" :name="item.icon" variant="subtle" data-testid="item-type-icon" />
        <span class="gl-grow">{{ item.text }}</span>
      </span>
    </template>
  </gl-collapsible-listbox>
</template>
