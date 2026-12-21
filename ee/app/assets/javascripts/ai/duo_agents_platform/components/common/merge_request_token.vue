<script>
import { GlDropdownText, GlFilteredSearchSuggestion } from '@gitlab/ui';
import { createAlert } from '~/alert';
import { s__ } from '~/locale';
import BaseToken from '~/vue_shared/components/filtered_search_bar/tokens/base_token.vue';
import { glListenersMixin } from '~/lib/utils/vue3compat/gl_listeners_mixin';
import { parseMergeRequestIid } from 'ee/ai/duo_agents_platform/utils';
import { MERGE_REQUEST_REQUIRES_PROJECT_TEXT } from 'ee/ai/duo_agents_platform/constants';
import searchSessionsMergeRequests from 'ee/ai/duo_agents_platform/graphql/queries/search_sessions_merge_requests.query.graphql';

export default {
  name: 'MergeRequestToken',
  components: {
    BaseToken,
    GlDropdownText,
    GlFilteredSearchSuggestion,
  },
  mixins: [glListenersMixin],
  props: {
    config: {
      type: Object,
      required: true,
    },
    value: {
      type: Object,
      required: true,
    },
    active: {
      type: Boolean,
      required: true,
    },
  },
  data() {
    return {
      mergeRequests: [],
      loading: false,
    };
  },
  MERGE_REQUEST_REQUIRES_PROJECT_TEXT,
  watch: {
    'config.fullPath': function refetchForProject() {
      this.mergeRequests = [];
      this.fetchMergeRequests(this.value.data);
    },
  },
  methods: {
    async fetchMergeRequests(search = '') {
      const { fullPath } = this.config;
      const isStale = () => fullPath !== this.config.fullPath;

      if (!fullPath) {
        this.loading = false;
        return;
      }

      const iid = parseMergeRequestIid(search);
      const searchText = iid ? '' : search.trim();

      this.loading = true;

      try {
        const { data } = await this.$apollo.query({
          query: searchSessionsMergeRequests,
          variables: {
            projectPath: fullPath,
            search: searchText || undefined,
            in: searchText ? ['TITLE'] : undefined,
            iids: iid ? [iid] : undefined,
          },
          context: { featureCategory: 'duo_agent_platform' },
        });

        if (isStale()) return;

        this.mergeRequests = data.project?.mergeRequests?.nodes ?? [];
      } catch (error) {
        if (isStale()) return;

        createAlert({
          message: s__('DuoAgentPlatform|There was a problem fetching merge requests.'),
          captureError: true,
          error,
        });
      } finally {
        if (!isStale()) this.loading = false;
      }
    },
    getActiveMergeRequest(mergeRequests, data) {
      const iid = parseMergeRequestIid(data);

      return iid ? mergeRequests.find((mergeRequest) => mergeRequest.iid === iid) : undefined;
    },
  },
};
</script>

<template>
  <base-token
    :config="config"
    :value="value"
    :active="active"
    :suggestions-loading="loading"
    :suggestions="mergeRequests"
    :get-active-token-value="getActiveMergeRequest"
    v-bind="$attrs"
    @fetch-suggestions="fetchMergeRequests"
    v-on="glListeners()"
  >
    <template #view="{ viewTokenProps: { inputValue, activeTokenValue } }">
      {{ activeTokenValue ? activeTokenValue.title : inputValue }}
    </template>
    <template #suggestions-list="{ suggestions }">
      <gl-filtered-search-suggestion
        v-for="mergeRequest in suggestions"
        :key="mergeRequest.id"
        :value="mergeRequest.iid"
      >
        <span class="gl-text-subtle">!{{ mergeRequest.iid }}</span>
        {{ mergeRequest.title }}
      </gl-filtered-search-suggestion>
    </template>
    <template v-if="!config.fullPath" #footer>
      <gl-dropdown-text data-testid="merge-request-requires-project">
        {{ $options.MERGE_REQUEST_REQUIRES_PROJECT_TEXT }}
      </gl-dropdown-text>
    </template>
  </base-token>
</template>
