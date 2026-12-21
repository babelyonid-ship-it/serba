<script>
import { GlFilteredSearchToken, GlCollapsibleListbox } from '@gitlab/ui';
import FilteredSearchBar from '~/vue_shared/components/filtered_search_bar/filtered_search_bar_root.vue';
import {
  FILTERED_SEARCH_TERM,
  OPERATORS_IS,
} from '~/vue_shared/components/filtered_search_bar/constants';
import {
  prepareTokens,
  processFilters,
} from '~/vue_shared/components/filtered_search_bar/filtered_search_utils';
import { __, s__ } from '~/locale';
import { createAlert } from '~/alert';
import { InternalEvents } from '~/tracking';
import {
  getMergeRequestFilterHint,
  getSessionRetentionCutoff,
  isInvalidMergeRequestIid,
  parseMergeRequestIid,
} from 'ee/ai/duo_agents_platform/utils';
import { MERGE_REQUEST_REQUIRES_PROJECT_TEXT } from 'ee/ai/duo_agents_platform/constants';
import getFlowTypesQuery from 'ee/ai/duo_agents_platform/graphql/queries/get_flow_types.query.graphql';
import getSessionProjectsQuery from 'ee/ai/duo_agents_platform/graphql/queries/get_session_projects.query.graphql';
import getSessionsMergeRequest from 'ee/ai/duo_agents_platform/graphql/queries/get_sessions_merge_request.query.graphql';
import MergeRequestToken from './merge_request_token.vue';
import SessionsScopeTagline from './sessions_scope_tagline.vue';

const filtersToTokens = (filters) =>
  prepareTokens({
    'flow-name': filters.type && { value: filters.type, operator: '=' },
    'flow-project': filters.projectId && { value: filters.projectId, operator: '=' },
    'flow-status-group': filters.statusGroup && { value: filters.statusGroup, operator: '=' },
    'flow-merge-request': filters.mergeRequestIid && {
      value: filters.mergeRequestIid,
      operator: '=',
    },
    [FILTERED_SEARCH_TERM]: filters.search && { value: filters.search },
  });

const APPLY_FILTER_EVENT = 'apply_filter_on_agent_sessions';

const FILTER_TRACKING_LABELS = {
  type: 'flow',
  projectId: 'project',
  statusGroup: 'status',
  mergeRequestIid: 'merge_request',
  search: 'search',
};

const getMergeRequestValue = (processedFilters) =>
  String(processedFilters['flow-merge-request']?.[0]?.value ?? '').trim();

const tokensToFilters = (tokens, { includeMergeRequest = false, requireProject = false } = {}) => {
  const processedFilters = processFilters(tokens);
  const {
    'flow-name': [type] = [],
    'flow-project': [project] = [],
    'flow-status-group': [statusGroup] = [],
    [FILTERED_SEARCH_TERM]: searchTerms = [],
  } = processedFilters;

  const search = searchTerms
    .map(({ value }) => value)
    .join(' ')
    .trim();

  const mergeRequestValue = getMergeRequestValue(processedFilters);
  const parsedMergeRequestIid = parseMergeRequestIid(mergeRequestValue);
  const mergeRequestIid =
    !requireProject || project?.value ? (parsedMergeRequestIid ?? mergeRequestValue) : null;

  return {
    ...(type?.value && { type: type.value }),
    ...(project?.value && { projectId: project.value }),
    ...(statusGroup?.value && { statusGroup: statusGroup.value }),
    ...(includeMergeRequest && mergeRequestIid && { mergeRequestIid }),
    ...(search && { search }),
  };
};

export default {
  name: 'AgentFlowFilteredSearch',
  components: {
    FilteredSearchBar,
    GlCollapsibleListbox,
    SessionsScopeTagline,
  },
  mixins: [InternalEvents.mixin()],
  inject: {
    currentProjectId: { default: '' },
    projectPath: { default: '' },
  },
  props: {
    hasInitialWorkflows: {
      required: true,
      type: Boolean,
    },
    initialSort: {
      required: true,
      type: String,
    },
    initialFilters: {
      required: false,
      type: Object,
      default: () => ({}),
    },
    showTimeRangeFilter: {
      required: false,
      type: Boolean,
      default: true,
    },
    showProjectFilter: {
      required: false,
      type: Boolean,
      default: false,
    },
    showSelectedProjectTagline: {
      required: false,
      type: Boolean,
      default: false,
    },
    showMergeRequestFilter: {
      required: false,
      type: Boolean,
      default: false,
    },
  },
  emits: ['search-variables-updated'],
  data() {
    const initialTokens = filtersToTokens(this.initialFilters);

    return {
      initialFilterValue: initialTokens,
      currentFilters: initialTokens,
      draftFilters: initialTokens,
      currentSort: this.initialSort,
      timeRangeFilter: this.initialFilters.updatedAfter ? 'available' : 'all',
      flowTypes: [],
      sessionProjects: [],
      mergeRequestLookup: null,
    };
  },
  apollo: {
    sessionProjects: {
      query: getSessionProjectsQuery,
      skip() {
        return !this.showProjectFilter;
      },
      update(data) {
        return data.duoWorkflowRecentSessionProjects || [];
      },
      error() {
        createAlert({
          message: __('There was a problem fetching projects.'),
          captureError: true,
        });
      },
    },
    mergeRequestLookup: {
      query: getSessionsMergeRequest,
      variables() {
        return {
          projectPath: this.filteredProject?.fullPath,
          iid: this.processedFiltersForGraphQL.mergeRequestIid,
        };
      },
      skip() {
        return (
          !this.showProjectFilter ||
          !this.filteredProject?.fullPath ||
          !this.processedFiltersForGraphQL.mergeRequestIid ||
          isInvalidMergeRequestIid(this.processedFiltersForGraphQL.mergeRequestIid)
        );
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
    flowTypes: {
      query: getFlowTypesQuery,
      update(data) {
        return (
          data.aiCatalogItems?.nodes
            ?.filter((item) => item.foundationalFlowReference)
            .map((item) => ({
              value: item.foundationalFlowReference,
              title: item.name,
            })) || []
        );
      },
      error(error) {
        createAlert({
          message: error.message || s__('DuoAgentsPlatform|Failed to fetch flow types'),
          captureError: true,
        });
      },
    },
  },
  computed: {
    processedFiltersForGraphQL() {
      return tokensToFilters(this.currentFilters, {
        includeMergeRequest: this.showMergeRequestFilter,
        requireProject: this.showProjectFilter,
      });
    },
    filteredProject() {
      return this.findSessionProject(this.processedFiltersForGraphQL.projectId);
    },
    draftProjectId() {
      return processFilters(this.draftFilters)['flow-project']?.[0]?.value;
    },
    mergeRequestHint() {
      if (!this.showMergeRequestFilter || !this.showProjectFilter) return '';

      const value = getMergeRequestValue(processFilters(this.currentFilters));

      if (!value) return '';
      if (!this.processedFiltersForGraphQL.projectId) {
        return MERGE_REQUEST_REQUIRES_PROJECT_TEXT;
      }

      return getMergeRequestFilterHint({
        value,
        mergeRequestLookup: this.mergeRequestLookup,
        isLoading: this.$apollo.queries.mergeRequestLookup.loading,
      });
    },
    isSearchWindowNoticeVisible() {
      const { search, projectId } = this.processedFiltersForGraphQL;

      return Boolean(search && projectId);
    },
    selectedProject() {
      return this.showSelectedProjectTagline ? this.filteredProject : null;
    },
    selectedTimeRangeText() {
      return this.$options.timeRangeOptions.find((opt) => opt.value === this.timeRangeFilter)?.text;
    },
    flowNameToken() {
      return {
        type: 'flow-name',
        title: s__('DuoAgentsPlatform|Flow'),
        icon: 'flow-ai',
        token: GlFilteredSearchToken,
        operators: OPERATORS_IS,
        unique: true,
        options: this.flowTypes,
      };
    },
    projectOptions() {
      const options = this.sessionProjects.map(({ id, nameWithNamespace }) => ({
        value: id,
        title: nameWithNamespace,
      }));
      const current = options.find(({ value }) => value === this.currentProjectId);

      return current ? [current, ...options.filter((option) => option !== current)] : options;
    },
    projectToken() {
      return {
        type: 'flow-project',
        title: __('Project'),
        icon: 'project',
        token: GlFilteredSearchToken,
        operators: OPERATORS_IS,
        unique: true,
        options: this.projectOptions,
      };
    },
    flowStatusGroupToken() {
      return {
        type: 'flow-status-group',
        title: __('Status'),
        icon: 'status',
        token: GlFilteredSearchToken,
        operators: OPERATORS_IS,
        unique: true,
        options: [
          { value: 'ACTIVE', title: __('Active') },
          { value: 'PAUSED', title: __('Paused') },
          { value: 'AWAITING_INPUT', title: __('Awaiting input') },
          { value: 'COMPLETED', title: __('Finished') },
          { value: 'FAILED', title: __('Failed') },
          { value: 'CANCELED', title: __('Canceled') },
        ],
      };
    },
    mergeRequestToken() {
      return {
        type: 'flow-merge-request',
        title: __('Merge request'),
        icon: 'merge-request',
        token: MergeRequestToken,
        operators: OPERATORS_IS,
        unique: true,
        fullPath: this.showProjectFilter
          ? (this.findSessionProject(this.draftProjectId)?.fullPath ?? '')
          : this.projectPath,
      };
    },
    recentSearchesNamespace() {
      if (this.showProjectFilter) {
        return this.showMergeRequestFilter
          ? 'duo-agents-platform-user-merge-request'
          : 'duo-agents-platform-user';
      }

      return this.showMergeRequestFilter && this.projectPath
        ? `duo-agents-platform-${this.projectPath}`
        : 'duo-agents-platform';
    },
    computedTokens() {
      return [
        ...(this.flowTypes.length > 0 ? [this.flowNameToken] : []),
        ...(this.projectOptions.length > 0 ? [this.projectToken] : []),
        this.flowStatusGroupToken,
        ...(this.showMergeRequestFilter ? [this.mergeRequestToken] : []),
      ];
    },
  },
  methods: {
    getUpdatedAfter() {
      if (this.timeRangeFilter !== 'available') return null;

      return getSessionRetentionCutoff();
    },
    emitSearchVariables() {
      this.$emit('search-variables-updated', {
        sort: this.currentSort,
        filters: this.processedFiltersForGraphQL,
        updatedAfter: this.getUpdatedAfter(),
      });
    },
    findSessionProject(projectId) {
      if (!projectId) return null;

      return this.sessionProjects.find(({ id }) => id === projectId) ?? null;
    },
    handleSort(sortBy) {
      this.currentSort = sortBy;
      this.emitSearchVariables();
    },
    handleFilter(filters) {
      const previousFilters = this.processedFiltersForGraphQL;

      this.currentFilters = filters;
      this.draftFilters = filters;
      this.trackAppliedFilters(previousFilters, this.processedFiltersForGraphQL);
      this.emitSearchVariables();
    },
    handleTimeRangeChange(value) {
      this.timeRangeFilter = value;
      this.trackEvent(APPLY_FILTER_EVENT, { label: 'time_range', property: value });
      this.emitSearchVariables();
    },
    trackAppliedFilters(previousFilters, filters) {
      Object.entries(FILTER_TRACKING_LABELS).forEach(([key, label]) => {
        if (filters[key] && filters[key] !== previousFilters[key]) {
          this.trackEvent(APPLY_FILTER_EVENT, { label });
        }
      });
    },
  },
  availableSortOptions: [
    {
      id: 1,
      title: __('Created date'),
      sortDirection: {
        descending: 'CREATED_DESC',
        ascending: 'CREATED_ASC',
      },
    },
    {
      id: 2,
      title: __('Updated date'),
      sortDirection: {
        descending: 'UPDATED_DESC',
        ascending: 'UPDATED_ASC',
      },
    },
  ],
  timeRangeOptions: [
    { value: 'all', text: __('All') },
    { value: 'available', text: s__('DuoAgentsPlatform|Available') },
  ],
};
</script>

<template>
  <div v-if="hasInitialWorkflows">
    <filtered-search-bar
      :namespace="recentSearchesNamespace"
      :tokens="computedTokens"
      :search-input-placeholder="s__('DuoAgentsPlatform|Search for a session')"
      :sort-options="$options.availableSortOptions"
      :initial-sort-by="initialSort"
      :initial-filter-value="initialFilterValue"
      recent-searches-storage-key="agent-sessions"
      sync-filter-and-sort
      terms-as-tokens
      class="gl-border-t-0 gl-p-4"
      data-testid="agent-sessions-search-container"
      @on-filter="handleFilter"
      @on-input="draftFilters = $event"
      @on-sort="handleSort"
    >
      <template v-if="showTimeRangeFilter" #time-range-filter>
        <gl-collapsible-listbox
          data-testid="time-range-filter"
          :items="$options.timeRangeOptions"
          :selected="timeRangeFilter"
          :toggle-text="selectedTimeRangeText"
          @select="handleTimeRangeChange"
        />
      </template>
    </filtered-search-bar>
    <sessions-scope-tagline
      v-if="selectedProject || isSearchWindowNoticeVisible || mergeRequestHint"
      :project-name="selectedProject ? selectedProject.nameWithNamespace : ''"
      :project-web-path="selectedProject ? selectedProject.webPath : ''"
      :show-search-window-notice="isSearchWindowNoticeVisible"
      :hint="mergeRequestHint"
    />
  </div>
</template>
