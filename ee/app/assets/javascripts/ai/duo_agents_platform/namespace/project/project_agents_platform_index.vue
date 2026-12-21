<script>
import { omit } from 'lodash-es';
import { s__ } from '~/locale';
import { createAlert } from '~/alert';
import { fetchPolicies } from '~/lib/graphql';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import getProjectAgentFlows from 'ee/ai/duo_agents_platform/graphql/queries/get_agent_flows.query.graphql';
import getSessionsMergeRequest from 'ee/ai/duo_agents_platform/graphql/queries/get_sessions_merge_request.query.graphql';
import DuoAgentsPlatformIndex from 'ee/ai/duo_agents_platform/pages/index/duo_agents_platform_index.vue';
import {
  DEFAULT_AGENT_PLATFORM_PAGINATION_VARIABLES,
  MERGE_REQUEST_IID_QUERY_PARAM,
} from 'ee/ai/duo_agents_platform/constants';
import {
  getMergeRequestFilterHint,
  isInvalidMergeRequestIid,
  mergeRequestIidFromQuery,
} from 'ee/ai/duo_agents_platform/utils';
import {
  saveSessionsQueryVariables,
  getSessionsQueryVariables,
} from 'ee/ai/duo_agents_platform/utils/sessions_query_state';

const restoreQueryState = (stored, urlMergeRequestIid) => {
  if (!urlMergeRequestIid) {
    const filters = stored?.filters ?? {};
    return {
      ...stored,
      filters: isInvalidMergeRequestIid(filters.mergeRequestIid)
        ? omit(filters, 'mergeRequestIid')
        : filters,
    };
  }

  return stored?.filters?.mergeRequestIid === urlMergeRequestIid
    ? stored
    : { filters: { mergeRequestIid: urlMergeRequestIid } };
};

export default {
  name: 'ProjectAgentsPlatformIndex',
  components: { DuoAgentsPlatformIndex },
  mixins: [glFeatureFlagsMixin()],
  inject: ['projectPath'],
  data() {
    const urlMergeRequestIid = this.glFeatures.sessionsMergeRequestFilter
      ? mergeRequestIidFromQuery(this.$route?.query)
      : null;
    const saved = restoreQueryState(
      getSessionsQueryVariables(this.projectPath),
      urlMergeRequestIid,
    );

    return {
      workflows: [],
      workflowsPageInfo: {},
      currentSort: saved.sort ?? 'UPDATED_DESC',
      hasInitialWorkflows: Boolean(urlMergeRequestIid),
      paginationVariables: saved.pagination ?? { ...DEFAULT_AGENT_PLATFORM_PAGINATION_VARIABLES },
      filterVariables: saved.filters,
      initialFilters: saved.filters,
      mergeRequestLookup: null,
    };
  },
  apollo: {
    workflows: {
      query: getProjectAgentFlows,
      fetchPolicy: fetchPolicies.CACHE_AND_NETWORK,
      variables() {
        return {
          projectPath: this.projectPath,
          ...this.paginationVariables,
          type: 'non_foundational_chat_agents',
          sort: this.currentSort,
          ...this.filterVariables,
          ...(this.hasInvalidMergeRequestIid && { mergeRequestIid: undefined }),
        };
      },
      skip() {
        return this.hasInvalidMergeRequestIid;
      },
      context: {
        featureCategory: 'duo_agent_platform',
      },
      update(data) {
        return data?.project?.duoWorkflowWorkflows?.edges?.map((w) => w.node) || [];
      },
      result({ data }) {
        this.workflowsPageInfo = data?.project?.duoWorkflowWorkflows?.pageInfo || {};

        const workflows = data?.project?.duoWorkflowWorkflows?.edges?.map((w) => w.node) || [];
        if (workflows.length > 0) {
          this.hasInitialWorkflows = true;
        }
      },
      error(error) {
        createAlert({
          message: error.message || s__('DuoAgentsPlatform|Failed to fetch workflows'),
          captureError: true,
        });
      },
    },
    mergeRequestLookup: {
      query: getSessionsMergeRequest,
      variables() {
        return { projectPath: this.projectPath, iid: this.filterVariables.mergeRequestIid };
      },
      skip() {
        return !this.filterVariables.mergeRequestIid || this.hasInvalidMergeRequestIid;
      },
      context: {
        featureCategory: 'duo_agent_platform',
      },
      update(data) {
        return { found: Boolean(data?.project?.mergeRequest) };
      },
      error() {
        this.mergeRequestLookup = null;
      },
    },
  },
  computed: {
    hasInvalidMergeRequestIid() {
      return isInvalidMergeRequestIid(this.filterVariables.mergeRequestIid);
    },
    isLoadingWorkflows() {
      return this.$apollo.queries.workflows.loading;
    },
    filterHint() {
      return getMergeRequestFilterHint({
        value: this.filterVariables.mergeRequestIid,
        mergeRequestLookup: this.mergeRequestLookup,
        isLoading: this.$apollo.queries.mergeRequestLookup.loading,
      });
    },
  },
  methods: {
    handleQueryVariablesUpdate({ sort, pagination, filters, updatedAfter }) {
      this.currentSort = sort;
      this.paginationVariables = pagination;
      this.filterVariables = {
        ...filters,
        ...(updatedAfter && { updatedAfter }),
      };
      if (this.hasInvalidMergeRequestIid) {
        this.workflows = [];
        this.workflowsPageInfo = {};
      }
      saveSessionsQueryVariables(this.projectPath, {
        sort,
        pagination,
        filters: this.filterVariables,
      });
      this.removeStaleMergeRequestIidParam(filters.mergeRequestIid);
    },
    removeStaleMergeRequestIidParam(mergeRequestIid) {
      const urlMergeRequestIid = mergeRequestIidFromQuery(this.$route?.query);

      if (!urlMergeRequestIid || urlMergeRequestIid === mergeRequestIid) return;

      this.$router.replace({ query: omit(this.$route.query, MERGE_REQUEST_IID_QUERY_PARAM) });
    },
  },
};
</script>
<template>
  <duo-agents-platform-index
    :has-initial-workflows="hasInitialWorkflows"
    :initial-sort="currentSort"
    :initial-filters="initialFilters"
    :is-loading-workflows="isLoadingWorkflows"
    :workflows="workflows"
    :workflows-page-info="workflowsPageInfo"
    :scoped-project-path="projectPath"
    :filter-hint="filterHint"
    :show-merge-request-filter="Boolean(glFeatures.sessionsMergeRequestFilter)"
    @query-variables-updated="handleQueryVariablesUpdate"
  />
</template>
