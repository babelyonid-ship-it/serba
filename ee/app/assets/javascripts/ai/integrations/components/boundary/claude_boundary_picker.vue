<script>
import { GlAlert } from '@gitlab/ui';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { MINIMUM_SEARCH_LENGTH } from '~/graphql_shared/constants';
import { s__, sprintf } from '~/locale';
import { DEBOUNCE_DELAY } from '~/vue_shared/components/filtered_search_bar/constants';
import GranularNamespaceSelector from '~/vue_shared/access_tokens/components/granular_namespace_selector.vue';
import { CLAUDE_BOUNDARY_ALLOW, CLAUDE_BOUNDARY_DENY } from '../../constants';
import getClaudeBoundarySearchQuery from '../../graphql/boundary/claude_boundary_search.query.graphql';
import { CLAUDE_BOUNDARY_LIMIT, CLAUDE_BOUNDARY_PICKER_TITLES } from './constants';

export default {
  name: 'ClaudeBoundaryPicker',
  components: {
    GlAlert,
    GranularNamespaceSelector,
  },
  props: {
    value: {
      type: Array,
      required: false,
      default: () => [],
    },
    groupFullPath: {
      type: String,
      required: true,
    },
    mode: {
      type: String,
      required: true,
      validator: (mode) => [CLAUDE_BOUNDARY_ALLOW, CLAUDE_BOUNDARY_DENY].includes(mode),
    },
    error: {
      type: String,
      required: false,
      default: '',
    },
  },
  emits: ['input'],
  data() {
    return {
      results: { groups: [], projects: [] },
      searchTerm: '',
      hasSearchError: false,
    };
  },
  apollo: {
    results: {
      query: getClaudeBoundarySearchQuery,
      variables() {
        return { fullPath: this.groupFullPath, search: this.searchTerm };
      },
      skip() {
        const { length } = this.searchTerm;

        return length > 0 && length < MINIMUM_SEARCH_LENGTH;
      },
      // The top-level group is not offered: a boundary is made of what is inside it.
      update(data) {
        return {
          groups: data.group?.descendantGroups?.nodes ?? [],
          projects: data.group?.projects?.nodes ?? [],
        };
      },
      result({ data }) {
        // vue-apollo also calls this for a failed request, without data.
        if (data) this.hasSearchError = false;
      },
      error(error) {
        // The results of an earlier search would read as matches for this one.
        this.results = { groups: [], projects: [] };
        this.hasSearchError = true;
        Sentry.captureException(error);
      },
      debounce: DEBOUNCE_DELAY,
    },
  },
  computed: {
    isLoading() {
      return Boolean(this.$apollo.queries.results.loading);
    },
    title() {
      return CLAUDE_BOUNDARY_PICKER_TITLES[this.mode];
    },
    isAtLimit() {
      return this.value.length >= CLAUDE_BOUNDARY_LIMIT;
    },
    searchHint() {
      // Also inside the open list, where an empty result would read as "nothing matches".
      if (this.hasSearchError) return this.$options.i18n.searchError;

      return this.isAtLimit
        ? sprintf(s__('AiGovernance|You can select up to %{limit} groups and projects.'), {
            limit: CLAUDE_BOUNDARY_LIMIT,
          })
        : '';
    },
  },
  methods: {
    onInput(items) {
      // Removing stays possible at the limit; only a pick that goes past it is dropped.
      if (items.length > CLAUDE_BOUNDARY_LIMIT && items.length > this.value.length) return;

      this.$emit('input', items);
    },
  },
  i18n: {
    searchError: s__('AiGovernance|Could not load groups and projects. Try again.'),
  },
};
</script>

<template>
  <div>
    <granular-namespace-selector
      :value="value"
      :groups="results.groups"
      :projects="results.projects"
      :is-loading="isLoading"
      :error="error"
      :title="title"
      :search-hint="searchHint"
      @input="onInput"
      @search="searchTerm = $event"
    />
    <!-- Inline like the errors of the form the picker is for, not a page-level alert. -->
    <gl-alert
      v-if="hasSearchError"
      variant="danger"
      :dismissible="false"
      class="gl-mt-3"
      data-testid="claude-boundary-search-error"
    >
      {{ $options.i18n.searchError }}
    </gl-alert>
  </div>
</template>
