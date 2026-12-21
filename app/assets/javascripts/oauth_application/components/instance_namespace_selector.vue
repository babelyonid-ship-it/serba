<script>
import { createAlert } from '~/alert';
import { MINIMUM_SEARCH_LENGTH } from '~/graphql_shared/constants';
import { s__ } from '~/locale';
import { DEBOUNCE_DELAY } from '~/vue_shared/components/filtered_search_bar/constants';
import GranularNamespaceSelector from '~/vue_shared/access_tokens/components/granular_namespace_selector.vue';
import instanceGroupSearchQuery from '../graphql/instance_group_search.query.graphql';
import instanceProjectSearchQuery from '../graphql/instance_project_search.query.graphql';

// Separate requests, so a slow search for one type cannot hide the results of the other
const searchQuery = (query, connection) => ({
  query,
  variables() {
    return { search: this.searchTerm };
  },
  skip() {
    const { length } = this.searchTerm;
    return length > 0 && length < MINIMUM_SEARCH_LENGTH;
  },
  update(data) {
    return data?.[connection]?.nodes || [];
  },
  error(error) {
    createAlert({
      message: s__('OAuthApplication|Error loading groups and projects. Please refresh page.'),
      captureError: true,
      error,
    });
  },
  debounce: DEBOUNCE_DELAY,
});

export default {
  name: 'InstanceNamespaceSelector',
  components: {
    GranularNamespaceSelector,
  },
  props: {
    value: {
      type: Array,
      required: false,
      default: () => [],
    },
    error: {
      type: String,
      required: false,
      default: '',
    },
  },
  emits: ['input'],
  apollo: {
    groups: searchQuery(instanceGroupSearchQuery, 'groups'),
    projects: searchQuery(instanceProjectSearchQuery, 'projects'),
  },
  data() {
    return {
      groups: [],
      projects: [],
      searchTerm: '',
    };
  },
  computed: {
    isLoading() {
      return Boolean(this.$apollo.queries.groups.loading || this.$apollo.queries.projects.loading);
    },
  },
};
</script>

<template>
  <granular-namespace-selector
    :value="value"
    :groups="groups"
    :projects="projects"
    :is-loading="isLoading"
    :error="error"
    :title="s__('OAuthApplication|Groups and projects')"
    @input="$emit('input', $event)"
    @search="searchTerm = $event"
  />
</template>
