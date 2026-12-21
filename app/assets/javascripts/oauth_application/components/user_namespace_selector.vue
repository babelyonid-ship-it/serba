<script>
import { createAlert } from '~/alert';
import { MINIMUM_SEARCH_LENGTH, TYPENAME_USER } from '~/graphql_shared/constants';
import { convertToGraphQLId } from '~/graphql_shared/utils';
import { s__ } from '~/locale';
import getUserGroupsAndProjects from '~/personal_access_tokens/graphql/get_user_groups_and_projects.query.graphql';
import { DEBOUNCE_DELAY } from '~/vue_shared/components/filtered_search_bar/constants';
import GranularNamespaceSelector from '~/vue_shared/access_tokens/components/granular_namespace_selector.vue';

export default {
  name: 'UserNamespaceSelector',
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
    groupsAndProjects: {
      query: getUserGroupsAndProjects,
      variables() {
        return {
          id: convertToGraphQLId(TYPENAME_USER, gon.current_user_id),
          search: this.searchTerm,
          // Leaves out the exact-path lookup, which reaches groups and projects the user is not a member of
          fullPath: '',
          hasSearch: false,
        };
      },
      skip() {
        const { length } = this.searchTerm;
        return length > 0 && length < MINIMUM_SEARCH_LENGTH;
      },
      update(data) {
        return {
          groups: data?.user?.groups?.nodes || [],
          projects: data?.projects?.nodes || [],
        };
      },
      error(error) {
        createAlert({
          message: s__('OAuthApplication|Error loading groups and projects. Please refresh page.'),
          captureError: true,
          error,
        });
      },
      debounce: DEBOUNCE_DELAY,
    },
  },
  data() {
    return {
      groupsAndProjects: { groups: [], projects: [] },
      searchTerm: '',
    };
  },
  computed: {
    isLoading() {
      return Boolean(this.$apollo.queries.groupsAndProjects.loading);
    },
  },
};
</script>

<template>
  <granular-namespace-selector
    :value="value"
    :groups="groupsAndProjects.groups"
    :projects="groupsAndProjects.projects"
    :is-loading="isLoading"
    :error="error"
    @input="$emit('input', $event)"
    @search="searchTerm = $event"
  />
</template>
