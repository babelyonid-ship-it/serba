<script>
import { GlDropdownText, GlFilteredSearchSuggestion, GlFilteredSearchToken } from '@gitlab/ui';
import { glListenersMixin } from '~/lib/utils/vue3compat/gl_listeners_mixin';
import { normalizeArchitecture, toArchitecture } from './list_filters';

export default {
  name: 'ArtifactRegistryArchitectureToken',
  components: {
    GlDropdownText,
    GlFilteredSearchSuggestion,
    GlFilteredSearchToken,
  },
  mixins: [glListenersMixin],
  props: {
    active: {
      type: Boolean,
      required: true,
    },
    config: {
      type: Object,
      required: true,
    },
    value: {
      type: Object,
      required: true,
    },
  },
  computed: {
    architectures() {
      return this.config.architectures ?? [];
    },
    suggestions() {
      const typed =
        typeof this.value.data === 'string' ? normalizeArchitecture(this.value.data) : '';

      return this.architectures.filter((architecture) => architecture.includes(typed));
    },
  },
  methods: {
    viewText(data) {
      return toArchitecture(data) ?? data;
    },
  },
};
</script>

<template>
  <gl-filtered-search-token
    :active="active"
    :config="config"
    :value="value"
    v-bind="$attrs"
    v-on="glListeners()"
  >
    <template #view="{ inputValue }">{{ viewText(inputValue) }}</template>
    <template #suggestions>
      <gl-dropdown-text v-if="!architectures.length">{{
        s__('ArtifactRegistry|Enter an architecture, such as x86_64')
      }}</gl-dropdown-text>
      <gl-filtered-search-suggestion
        v-for="architecture in suggestions"
        :key="architecture"
        :value="architecture"
      >
        {{ architecture }}
      </gl-filtered-search-suggestion>
    </template>
  </gl-filtered-search-token>
</template>
