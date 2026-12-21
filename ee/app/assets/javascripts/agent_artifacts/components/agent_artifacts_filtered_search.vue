<script>
import { GlFilteredSearch, GlFilteredSearchToken } from '@gitlab/ui';
import {
  OPERATORS_IS,
  OPERATORS_IS_NOT,
} from '~/vue_shared/components/filtered_search_bar/constants';
import {
  filterToQueryObject,
  prepareTokens,
  urlQueryToFilter,
} from '~/vue_shared/components/filtered_search_bar/filtered_search_utils';
import { setUrlParams, updateHistory } from '~/lib/utils/url_utility';
import { convertToSnakeCase } from '~/lib/utils/text_utility';
import { s__ } from '~/locale';
import { InternalEvents } from '~/tracking';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import {
  AGENT_CLASS_EXTERNAL,
  AGENT_CLASS_INTERNAL_DAP,
  CONNECTED_AGENT_TYPE_OPTIONS,
  TOOL_RISK_OPTIONS,
} from 'ee/ai/governance/constants';
import DateToken from '~/vue_shared/components/filtered_search_bar/tokens/date_token.vue';
import {
  STATUS_HAS_VIOLATION,
  STATUS_NO_VIOLATIONS,
  TRIGGER_EVENT_TYPE_OPTIONS,
} from '../constants';
import ProjectToken from './tokens/project_token.vue';
import TriggeredByToken from './tokens/triggered_by_token.vue';
import ToolNameToken from './tokens/tool_name_token.vue';

// Filter types that the dashboard side panel can pre-set through `initialFilters`.
// Seeding from the URL does not use this list: it accepts any available token type.
const URL_FILTER_TYPES = [
  'triggeredByUserId',
  'projectPath',
  'toolName',
  'toolRisk',
  'startTimeAfter',
  'agentClass',
  'flowType',
  'agentType',
  'violationStatus',
];

// Labels sent with the apply filter event; the per-filter metrics filter on
// them. Both spellings of the agent token count under `agent`. A token type
// that is not listed is tracked under its snake_case name.
const FILTER_TRACKING_LABELS = {
  startTimeAfter: 'created_after',
  startTimeBefore: 'created_before',
  projectPath: 'project',
  triggeredByUserId: 'triggered_by',
  flowType: 'flow_type',
  agentType: 'agent',
  agent: 'agent',
};

const VIOLATION_STATUSES = [STATUS_HAS_VIOLATION, STATUS_NO_VIOLATIONS];
const ISO_DATE_REGEX = /^\d{4}-\d{2}-\d{2}$/;

const isValidIsoDate = (value) => {
  if (typeof value !== 'string' || !ISO_DATE_REGEX.test(value)) return false;

  const [year, month, day] = value.split('-').map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));

  return (
    date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === day
  );
};

// A Status value from a link or typed in that is not one of its options would filter by the opposite.
const isKnownValue = (type, data) => {
  if (type === 'violationStatus') return VIOLATION_STATUSES.includes(data);
  if (type === 'startTimeAfter' || type === 'startTimeBefore') return isValidIsoDate(data);

  return true;
};

const filterTrackingLabel = (type) => FILTER_TRACKING_LABELS[type] || convertToSnakeCase(type);

const filterKey = ({ type, value }) => JSON.stringify([type, value.operator, value.data]);

export default {
  name: 'AgentArtifactsFilteredSearch',
  components: {
    GlFilteredSearch,
  },
  mixins: [glFeatureFlagsMixin(), InternalEvents.mixin()],
  inject: {
    groupId: { default: null },
    groupFullPath: { default: null },
    projectFullPath: { default: null },
    clickHouseEnabled: { default: false },
  },
  props: {
    // Filters to open with, keyed by token type, instead of the URL's. The dashboard
    // side panel passes them, since the page URL belongs to the dashboard.
    initialFilters: {
      type: Object,
      required: false,
      default: null,
    },
  },
  emits: ['filter'],
  data() {
    return {
      filterValue: [],
    };
  },
  computed: {
    isProjectMode() {
      return Boolean(this.projectFullPath);
    },
    tokens() {
      return [
        {
          type: 'startTimeAfter',
          icon: 'calendar',
          title: s__('AgentArtifacts|Created after'),
          token: DateToken,
          unique: true,
          operators: OPERATORS_IS,
        },
        {
          type: 'startTimeBefore',
          icon: 'calendar',
          title: s__('AgentArtifacts|Created before'),
          token: DateToken,
          unique: true,
          operators: OPERATORS_IS,
        },
        !this.isProjectMode &&
          this.groupId && {
            type: 'projectPath',
            icon: 'project',
            title: s__('AgentArtifacts|Project'),
            token: ProjectToken,
            unique: true,
            operators: OPERATORS_IS_NOT,
          },
        {
          type: 'triggeredByUserId',
          icon: 'user',
          title: s__('AgentArtifacts|Triggered by'),
          token: TriggeredByToken,
          unique: true,
          operators: OPERATORS_IS_NOT,
          fullPath: this.projectFullPath || this.groupFullPath,
          isProject: this.isProjectMode,
          valueField: 'id',
          defaultUsers: [],
        },
        // Filtering by tool needs ClickHouse.
        this.glFeatures.aiGovernanceAuditEventsFilters &&
          this.clickHouseEnabled && {
            type: 'toolName',
            icon: 'api',
            title: s__('AgentArtifacts|Tool'),
            token: ToolNameToken,
            unique: true,
            operators: OPERATORS_IS,
          },
        // Sessions with a call of that action type, from the same tool-call events.
        this.glFeatures.aiGovernanceAuditEventsFilters &&
          this.glFeatures.aiGovernanceToolRiskFilter &&
          this.clickHouseEnabled && {
            type: 'toolRisk',
            icon: 'shield',
            title: s__('AgentArtifacts|Tool action'),
            token: GlFilteredSearchToken,
            unique: true,
            operators: OPERATORS_IS,
            options: TOOL_RISK_OPTIONS,
          },
        {
          type: 'agentClass',
          icon: 'tanuki-ai',
          title: s__('AgentArtifacts|Agent class'),
          token: GlFilteredSearchToken,
          unique: true,
          operators: OPERATORS_IS,
          options: [
            { value: AGENT_CLASS_INTERNAL_DAP, title: s__('AiGovernance|DAP') },
            { value: AGENT_CLASS_EXTERNAL, title: s__('AiGovernance|Connected') },
          ],
        },
        {
          type: 'flowType',
          icon: 'flow-ai',
          title: s__('AgentArtifacts|Flow type'),
          token: GlFilteredSearchToken,
          unique: true,
          operators: OPERATORS_IS_NOT,
        },
        {
          type: 'triggerEventType',
          icon: 'bolt',
          title: s__('AgentArtifacts|Trigger event'),
          token: GlFilteredSearchToken,
          unique: true,
          operators: OPERATORS_IS_NOT,
          options: TRIGGER_EVENT_TYPE_OPTIONS,
        },
        this.glFeatures.aiGovernanceAuditEventsFilters && {
          type: 'agentType',
          icon: 'connected',
          title: s__('AgentArtifacts|Agent'),
          token: GlFilteredSearchToken,
          unique: true,
          operators: OPERATORS_IS,
          options: CONNECTED_AGENT_TYPE_OPTIONS,
        },
        this.glFeatures.aiGovernanceViolations &&
          this.clickHouseEnabled && {
            type: 'violationStatus',
            icon: 'warning',
            title: s__('AgentArtifacts|Status'),
            token: GlFilteredSearchToken,
            unique: true,
            operators: OPERATORS_IS,
            options: [
              { value: STATUS_HAS_VIOLATION, title: s__('AgentArtifacts|Has violation') },
              { value: STATUS_NO_VIOLATIONS, title: s__('AgentArtifacts|No violations') },
            ],
          },
      ].filter(Boolean);
    },
    tokenTypes() {
      return this.tokens.map(({ type }) => type);
    },
    syncsWithUrl() {
      return !this.initialFilters;
    },
  },
  created() {
    // Seed the filter from initialFilters or the URL params, so links from the dashboard
    // cards open with the filter already applied. Only seed types that exist as a token
    // in the current mode (projectPath has no token in project mode), so we never
    // create an orphan filter chip.
    let seeded;

    if (this.initialFilters) {
      const availableTypes = new Set(this.tokenTypes);
      seeded = URL_FILTER_TYPES.filter(
        (type) =>
          this.initialFilters[type] &&
          availableTypes.has(type) &&
          isKnownValue(type, this.initialFilters[type]),
      ).map((type) => ({
        type,
        value: { data: this.initialFilters[type], operator: '=' },
      }));
    } else {
      const seen = new Set();
      const operatorsByType = new Map(
        this.tokens.map(({ type, operators }) => [type, operators.map(({ value }) => value)]),
      );
      seeded = prepareTokens(
        urlQueryToFilter(window.location.search, { filterNamesAllowList: this.tokenTypes }),
      ).filter(({ type, value }) => {
        if (
          seen.has(type) ||
          !value?.data ||
          !operatorsByType.get(type)?.includes(value.operator) ||
          !isKnownValue(type, value.data)
        ) {
          return false;
        }
        seen.add(type);
        return true;
      });
    }

    // Filters already counted: a search tracks only the ones added or changed since the
    // last one, and filters from the URL never count because the user did not apply them.
    this.trackedFilterKeys = new Set(seeded.map(filterKey));

    if (!seeded.length) return;

    this.filterValue = seeded;
    // Emit after the initial render so the sibling table is mounted and applies
    // the filter; emitting during created() runs before the table can react, so
    // the results would not update. Not tracked: the user applied nothing.
    this.$nextTick(() => this.emitFilter());
  },
  beforeUnmount() {
    this.syncUrl([]);
  },
  methods: {
    syncUrl(applied) {
      if (!this.syncsWithUrl) return;

      const appliedByType = new Map(
        applied.map(({ type, value: { data, operator } }) => [type, { value: data, operator }]),
      );
      const filters = Object.fromEntries(
        this.tokenTypes.map((type) => [type, appliedByType.get(type) ?? null]),
      );

      updateHistory({
        url: setUrlParams(filterToQueryObject(filters)),
        replace: true,
      });
    },
    handleSubmit() {
      // Blurring completes the active token; free-text tokens have no suggestion to
      // select, so Enter alone would leave them editable.
      this.$refs.filteredSearch.$el
        .querySelector('.gl-filtered-search-token-segment-input')
        ?.blur();

      const applied = this.appliedFilters();

      applied
        .filter((filter) => !this.trackedFilterKeys.has(filterKey(filter)))
        .forEach(({ type }) => {
          this.trackEvent('apply_filter_on_ai_audit_events_report', {
            label: filterTrackingLabel(type),
          });
        });
      this.trackedFilterKeys = new Set(applied.map(filterKey));

      this.syncUrl(applied);
      this.emitFilter();
    },
    handleClear() {
      this.trackedFilterKeys = new Set();
      this.syncUrl([]);
      this.$emit('filter', {});
    },
    appliedFilters() {
      return this.filterValue.filter(
        ({ value }) => value?.data && (value.operator === '=' || value.operator === '!='),
      );
    },
    emitFilter() {
      const variables = {};
      const notFilters = {};

      this.appliedFilters().forEach(({ type, value: { data, operator } }) => {
        if (type === 'violationStatus') {
          if (isKnownValue(type, data)) variables.hasViolation = data === STATUS_HAS_VIOLATION;
        } else if (operator === '=') {
          variables[type] = data;
        } else {
          notFilters[type] = data;
        }
      });

      if (Object.keys(notFilters).length > 0) {
        variables.not = notFilters;
      }

      this.$emit('filter', variables);
    },
  },
};
</script>

<template>
  <gl-filtered-search
    ref="filteredSearch"
    v-model="filterValue"
    :placeholder="s__('AgentArtifacts|Filter sessions')"
    :available-tokens="tokens"
    terms-as-tokens
    @submit="handleSubmit"
    @clear="handleClear"
  />
</template>
