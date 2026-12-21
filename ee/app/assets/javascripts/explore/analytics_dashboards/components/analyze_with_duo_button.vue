<script>
import { stringify } from 'yaml';
import { DASHBOARD_CONTEXT_CATEGORY } from '@gitlab-mfe/context';
import { s__ } from '~/locale';
import { InternalEvents } from '~/tracking';
import { captureException } from '~/sentry/sentry_browser_wrapper';
import { convertToGraphQLId } from '~/graphql_shared/utils';
import { TYPENAME_USER } from '~/graphql_shared/constants';
import {
  dateRangeVariables,
  interpolate,
  panelDateRange,
  previousDateRange,
} from '~/explore/analytics_dashboards/data_sources/glql';
import { parseMap, parseQueryTextWithFrontmatter } from '~/glql/core/parser';
import {
  dateRangeDayCount,
  dateRangeGranularity,
  resolveDateRangeFilter,
} from '~/explore/analytics_dashboards/components/utils';
import { DATE_RANGE_OPTION_LAST_30_DAYS } from '~/explore/analytics_dashboards/components/constants';
import { setDuoChatContext } from 'ee/ai/duo_chat_host';
import OpenAgenticChatButton from 'ee/ai/shared/widgets/open_agentic_chat_button.vue';
import {
  CHART_STYLER_INJECT,
  CHART_STYLE_CLASSIC,
} from '~/explore/analytics_dashboards/components/visualizations/chart_styles';

// eslint-disable-next-line @gitlab/require-i18n-strings
const DATA_ANALYST_AGENT = { name: 'Data Analyst' };

const BUTTON_OPTIONS = { variant: 'confirm' };
// The modern theme draws a brand ring around a neutral button instead of a filled one.
const THEMED_BUTTON_OPTIONS = { class: 'duo-analyze-button' };

const TRACKING_EVENT_CLICK = 'click_analyze_with_duo_on_analytics_dashboard';

/* eslint-disable @gitlab/require-i18n-strings */
// Same union and subgroup semantics as the bindings the dashboard scopes its panels with.
// A lone path takes `=`, which standard mode accepts as well. Mixed fields keep `in`, since
// `group = "a" and project in (...)` narrows to the group's projects instead of a union.
// With workforce units, a lone path keeps `in`: only standard mode needs `=`, and it has no workforce units.
const scopeClause = ({ groups, projects, organization }, { withUnits = false } = {}) => {
  // A blank value is the current organization, the same as the panels' binding.
  if (organization) return 'organization = ""';

  const fields = Object.entries({ group: groups, project: projects }).filter(
    ([, paths]) => paths.length,
  );
  const allPaths = fields.flatMap(([, paths]) => paths);

  if (allPaths.length === 1 && !withUnits) {
    return `${fields[0][0]} = ${JSON.stringify(allPaths[0])}`;
  }

  return fields
    .map(
      ([field, paths]) => `${field} in (${paths.map((path) => JSON.stringify(path)).join(', ')})`,
    )
    .join(' and ');
};

// The units are GraphQL IDs, which include their sub-units, as the panels' `workforceUnit` binding does.
const workforceUnitClause = (unitIds) =>
  `workforceUnit in (${unitIds.map((id) => JSON.stringify(id)).join(', ')})`;

// A panel with `dateField` gets the date range as a binding, not in its query text. The agent
// reruns the query text, so the range is written in, as the panel runs it.
const dateRangeClause = (field, { startDate, endDate }) =>
  `${field} >= ${JSON.stringify(startDate)} and ${field} <= ${JSON.stringify(endDate)}`;

// GLQL joins filters only with `and`, so the date range and scope can follow the panel's own filters.
const withFilters = (glql, clauses) => {
  const apply = (block) => {
    const queryText = typeof block?.query === 'string' ? block.query.trim() : '';
    if (!queryText) {
      throw new Error('GLQL panel has no query to filter');
    }

    const query = [queryText, ...clauses].join(' and ');
    // The agent can send this block to the GLQL API, which reads it as YAML 1.1.
    return stringify({ ...block, query }, { version: '1.1', singleQuote: true, lineWidth: 0 });
  };

  // Like the GLQL API's Psych, merge `<<` keys into the block.
  // Frontmatter is two YAML documents, and a bare query that isn't valid YAML
  // (for example `type = Issue and label = "priority: high" and milestone = "Sprint: 1"`)
  // also fails to parse, so those fall through to the frontmatter split below.
  const block = parseMap(glql);
  if (typeof block?.query === 'string') return apply(block);

  const { frontmatter, query } = parseQueryTextWithFrontmatter(glql);
  const config = frontmatter ? parseMap(frontmatter) : {};
  if (frontmatter && !config) {
    throw new Error('GLQL panel frontmatter must be YAML key-value pairs');
  }

  return apply({ ...config, query });
};

// A date range and the period of the same length before it, as the agent reads them.
const dateRangeContext = (dateRange) => {
  const current = dateRangeVariables(dateRange);
  const previous = dateRangeVariables(previousDateRange(dateRange));

  return {
    start_date: current.startDate,
    end_date: current.endDate,
    previous: { start_date: previous.startDate, end_date: previous.endDate },
  };
};

const CONTEXT_INSTRUCTIONS =
  'You are helping the user analyse the current dashboard. ' +
  'Use the panel queries above as your primary data source when answering questions if possible. ' +
  "When drilling into a number a panel shows, reuse that panel's filters verbatim, change only the aggregation, and mention which panel query you used. " +
  "Each panel's description, when present, defines what that panel counts. " +
  'If the question is not answerable by any of the queries, build your own query and communicate it to the user. ' +
  "Keep the panel queries' group, project, or organization filter in any query you build, so the results match the dashboard. " +
  'If none of your tools can return the data the question needs, say that it is not available. Do not estimate it, derive it from unrelated data, or present a number for it. ' +
  'To compare a total with the previous period, run the same panel query again with the dates in `date_range.previous`. ' +
  'Metrics such as `previousPeriodUsersCount` and `returningUsersCount` compare each date bucket with the one before it, so they need a date dimension. To compare whole periods, use buckets as long as the date range, with `origin` set to the start of the previous period. ' +
  'If a query returns an error, fix it and run it again, or say that the number is not available. Only report numbers that a query in this conversation returned, or that you calculated from them, and do not reuse a number from a different metric, filter, or date range. ' +
  'If a result is cut off by a row limit, say that the list is incomplete. ' +
  'To count items such as projects or users, use a count metric such as `projectsCount` or `usersCount`. Do not count the rows of a breakdown, which can repeat an item or include rows with no value for it. ' +
  'When ranking by a field, leave out rows with no value for it unless the user asks for them, such as sessions started outside a project. Still return as many entries as the user asked for. ' +
  'If the question states something about the data, check it against the data first, and correct it if the data shows otherwise. ' +
  'Sort ranked results the way the question asks, and do not describe a list as sorted unless it is.';

const WORKFORCE_UNIT_INSTRUCTIONS =
  "Keep the panel queries' `workforceUnit` filter in any query you build, so the results match the units the user selected.";

// Only for a dashboard with no date range filter, where each panel names its own dates.
const PANEL_DATE_RANGE_INSTRUCTIONS =
  "The dashboard has no date range filter, so its `date_range` has no dates and each panel has its own `date_range`. Compare a panel's total with the previous period using the dates in that panel's `date_range.previous`. " +
  'A query you build covers the dates of the panel closest to the question.';

const LEGACY_PANEL_INSTRUCTIONS =
  'The panels named in `legacy_panels` are on the dashboard, but their queries are not available to you, so you cannot read what they show. ' +
  "If a question is about one of them, say so. You can still answer it from the panel queries or a query you build, but say that the numbers may differ from the panel's.";

// Legacy panel titles can name the scope, which only their own data source fills in. A single
// group or project is named by its path, so the agent can match it to the user's question.
const legacyTitleVariables = ({ groups, projects, organization }) => {
  if (!organization && groups.length + projects.length === 1) {
    return groups.length
      ? { namespaceName: groups[0], namespaceType: 'group' }
      : { namespaceName: projects[0], namespaceType: 'project' };
  }

  return { namespaceName: 'selected', namespaceType: 'scope' };
};
/* eslint-enable @gitlab/require-i18n-strings */

export default {
  name: 'AnalyzeWithDuoButton',
  components: {
    OpenAgenticChatButton,
  },
  mixins: [InternalEvents.mixin()],
  inject: {
    styler: CHART_STYLER_INJECT,
  },
  props: {
    filters: {
      type: Object,
      required: false,
      default: () => ({}),
    },
    panels: {
      type: Array,
      required: false,
      default: () => [],
    },
    configPrompts: {
      type: Array,
      required: false,
      default: () => [],
    },
  },
  computed: {
    buttonOptions() {
      return this.styler.name === CHART_STYLE_CLASSIC ? BUTTON_OPTIONS : THEMED_BUTTON_OPTIONS;
    },
    resourceId() {
      const { current_user_id: userId } = window.gon ?? {};

      return userId ? convertToGraphQLId(TYPENAME_USER, userId) : null;
    },
    dateRange() {
      return resolveDateRangeFilter(this.filters, DATE_RANGE_OPTION_LAST_30_DAYS);
    },
    scopePaths() {
      const { groups = [], projects = [], organization = false } = this.filters;

      // Only named when set, so the agent's context keeps its shape for a group or project scope.
      return { groups, projects, ...(organization && { organization }) };
    },
    hasScope() {
      const { groups, projects, organization } = this.scopePaths;

      return Boolean(groups.length || projects.length || organization);
    },
    hasWorkforceUnits() {
      return Boolean(this.filters.workforceUnits?.length);
    },
    scopeFilter() {
      return this.hasScope
        ? scopeClause(this.scopePaths, { withUnits: this.hasWorkforceUnits })
        : null;
    },
    unitFilter() {
      return this.hasWorkforceUnits ? workforceUnitClause(this.filters.workforceUnits) : null;
    },
    scopeType() {
      const { groups, projects, organization } = this.scopePaths;

      if (organization) return 'organization';
      if (groups.length && projects.length) return 'mixed';

      return projects.length ? 'project' : 'group';
    },
    glqlPanels() {
      return this.panels
        .map(({ title, tooltip, visualization }) => ({
          title,
          description: tooltip?.description,
          glql: visualization?.data?.query?.glql,
          dateField: visualization?.data?.query?.dateField,
          extendToPreviousPeriod: visualization?.data?.query?.extendToPreviousPeriod,
          dateRange: panelDateRange(this.filters, visualization?.data?.query?.dateRange),
        }))
        .filter(({ glql }) => Boolean(glql));
    },
    hasDashboardDateRange() {
      return Boolean(this.filters.dateRangeOption);
    },
    splitGlqlPanels() {
      const resolved = [];
      const unscoped = [];

      this.glqlPanels.forEach((panel) => {
        const resolvedPanel = this.resolvePanel(panel);

        if (resolvedPanel) resolved.push(resolvedPanel);
        else unscoped.push(panel);
      });

      return { resolved, unscoped };
    },
    resolvedPanels() {
      return this.splitGlqlPanels.resolved;
    },
    // Panels the agent can't rerun: those with no GLQL query, such as custom visualizations not
    // yet migrated to GLQL, and GLQL panels that couldn't be scoped. It is told they exist
    // instead of guessing at their numbers.
    // A description is shared when the panel has one, so the agent can say what the panel
    // measures and pick a closer query of its own.
    legacyPanels() {
      const titleVariables = legacyTitleVariables(this.scopePaths);

      return [
        ...this.panels
          .filter(({ section, visualization }) => !section && !visualization?.data?.query?.glql)
          .map(({ title, tooltip }) => ({ title, description: tooltip?.description })),
        ...this.splitGlqlPanels.unscoped,
      ]
        .map(({ title = '', description }) => ({
          title: interpolate(title, titleVariables),
          ...(description && { description: interpolate(description, titleVariables) }),
        }))
        .filter(({ title }) => Boolean(title));
    },
    welcomeMessage() {
      return this.legacyPanels.length
        ? s__(
            "AnalyticsDashboards|Ask me about the data on this dashboard. Some panels can't be analyzed yet.",
          )
        : s__('AnalyticsDashboards|Ask me about the data on this dashboard.');
    },
    additionalInstructions() {
      return [
        CONTEXT_INSTRUCTIONS,
        !this.hasDashboardDateRange && PANEL_DATE_RANGE_INSTRUCTIONS,
        this.hasWorkforceUnits && WORKFORCE_UNIT_INSTRUCTIONS,
        this.legacyPanels.length && LEGACY_PANEL_INSTRUCTIONS,
      ]
        .filter(Boolean)
        .join(' ');
    },
    hasContext() {
      return Boolean(
        this.resourceId && this.hasScope && this.resolvedPanels.length && this.configPrompts.length,
      );
    },
    dashboardContext() {
      if (!this.hasContext) return null;

      return {
        dashboard_scope: this.scopePaths,
        date_range: this.hasDashboardDateRange
          ? { option: this.filters.dateRangeOption, ...dateRangeContext(this.dateRange) }
          : { option: null },
        panels: this.resolvedPanels,
        ...(this.legacyPanels.length && { legacy_panels: this.legacyPanels }),
        additional_instructions: this.additionalInstructions,
      };
    },
  },
  watch: {
    dashboardContext: 'setChatContext',
  },
  // In mounted, not created: when this component is replaced, Vue destroys the old instance
  // between the new one's created and mounted, and the old one clears the context.
  mounted() {
    this.setChatContext();
  },
  beforeUnmount() {
    setDuoChatContext(DASHBOARD_CONTEXT_CATEGORY, null);
  },
  methods: {
    // A GLQL panel with its query resolved, or `null` when it can't be scoped.
    resolvePanel({ glql, dateField, extendToPreviousPeriod, dateRange, ...panel }) {
      const dateVariables = dateRangeVariables(dateRange, extendToPreviousPeriod);
      // The same placeholders the GLQL data source fills before a panel runs
      const interpolated = interpolate(glql, {
        ...dateVariables,
        dynamicGranularity: dateRangeGranularity(dateRange),
        rangeDays: dateRangeDayCount(dateRange),
      });
      const clauses = [
        dateField && dateRangeClause(dateField, dateVariables),
        this.scopeFilter,
        this.unitFilter,
      ].filter(Boolean);
      // Without a dashboard date range, panels can cover different dates, so each one names
      // its own and the agent doesn't have to work out a previous period.
      const resolved = {
        ...panel,
        ...(!this.hasDashboardDateRange && { date_range: dateRangeContext(dateRange) }),
      };

      if (!clauses.length) return { ...resolved, glql: interpolated };

      try {
        return { ...resolved, glql: withFilters(interpolated, clauses) };
      } catch (error) {
        captureException(error, { extra: { panel: panel.title } });
        return null;
      }
    },
    setChatContext() {
      setDuoChatContext(DASHBOARD_CONTEXT_CATEGORY, this.dashboardContext);
    },
    trackClick() {
      this.trackEvent(TRACKING_EVENT_CLICK, {
        label: this.scopeType,
        value: this.resolvedPanels.length,
      });
    },
  },
  DATA_ANALYST_AGENT,
};
</script>
<template>
  <open-agentic-chat-button
    v-if="hasContext"
    :button-text="s__('AnalyticsDashboards|Analyze with Duo')"
    :resource-id="resourceId"
    :agent="$options.DATA_ANALYST_AGENT"
    :welcome-message="welcomeMessage"
    :predefined-prompts="configPrompts"
    :predefined-prompt-tracking-labels="configPrompts"
    :button-options="buttonOptions"
    icon="tanuki-ai"
    @click="trackClick"
  />
</template>
