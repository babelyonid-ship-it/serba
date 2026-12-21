<script>
import { uniqBy, uniqueId } from 'lodash-es';
import { GlAvatar, GlIcon, GlLink, GlTableLite } from '@gitlab/ui';
import { visitUrl } from '~/lib/utils/url_utility';
import { InternalEvents } from '~/tracking';
import { __, s__, n__, sprintf } from '~/locale';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { formatAgentDefinition } from 'ee/ai/duo_agents_platform/utils';
import ClientTypeIcon from 'ee/agent_artifacts/components/client_type_icon.vue';
import ViolationsBadge from 'ee/agent_artifacts/components/violations_badge.vue';
import { getClientType, withDemoUsage } from 'ee/agent_artifacts/utils';
import ProjectAvatar from '~/vue_shared/components/project_avatar.vue';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import getAiGovernanceSessionsQuery from 'ee/ai/governance/graphql/queries/get_ai_governance_sessions.query.graphql';
import getProjectAiGovernanceSessionsQuery from 'ee/ai/governance/graphql/queries/get_project_ai_governance_sessions.query.graphql';
import getAiGovernanceSessionsViolationsQuery from 'ee/ai/governance/graphql/queries/get_ai_governance_sessions_violations.query.graphql';
import getProjectAiGovernanceSessionsViolationsQuery from 'ee/ai/governance/graphql/queries/get_project_ai_governance_sessions_violations.query.graphql';
import { AGENT_CLASS_ALL, TIMEFRAME_LAST_SEVEN_DAYS } from 'ee/ai/governance/constants';
import {
  agentLogo,
  agentLogoClass,
  formatSessionSource,
  timeframeLabel,
  timeframeStartTime,
} from 'ee/ai/governance/utils';
import { PANEL_VIEW_SESSION } from '../../side_panel/constants';
import DashboardListCard from './dashboard_list_card.vue';

const LIMIT = 5;
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// A full UUID leaves no room for the agent name, so external rows show its first block.
const shortSessionId = (sessionId) =>
  UUID_PATTERN.test(sessionId) ? String(sessionId).slice(0, 8) : sessionId;

const TABLE_FIELDS = [
  {
    key: 'session',
    label: s__('DuoAgentPlatform|Session'),
    isRowHeader: true,
    tdClass: '!gl-align-middle',
  },
  { key: 'agent', label: s__('AiGovernance|Agent'), tdClass: '!gl-align-middle' },
  { key: 'user', label: __('User'), tdClass: '!gl-align-middle' },
  { key: 'project', label: __('Project'), tdClass: '!gl-align-middle' },
];

const NEEDS_REVIEW_FIELD = {
  key: 'needsReview',
  label: s__('AgentArtifacts|Needs review'),
  tdClass: '!gl-align-middle gl-whitespace-nowrap',
};

export default {
  name: 'AuditTrailCard',
  components: {
    ClientTypeIcon,
    DashboardListCard,
    ProjectAvatar,
    TimeAgoTooltip,
    ViolationsBadge,
    GlAvatar,
    GlIcon,
    GlLink,
    GlTableLite,
  },
  mixins: [glFeatureFlagsMixin(), InternalEvents.mixin()],
  inject: {
    // Set by the dashboard when the GA layout is on, to show the GA card titles.
    aiGovernanceGaLayout: { default: false },
    clickHouseEnabled: { default: false },
    groupFullPath: { default: null },
    projectFullPath: { default: null },
    openGovernancePanel: { default: null },
  },
  props: {
    agentClass: {
      type: String,
      required: false,
      default: AGENT_CLASS_ALL,
    },
    // Read only in the GA layout, where the card follows the dashboard date range.
    timeframe: {
      type: String,
      required: false,
      default: TIMEFRAME_LAST_SEVEN_DAYS,
    },
  },
  apollo: {
    sessionArtifacts: {
      query() {
        if (this.violationsEnabled) {
          return this.isProjectMode
            ? getProjectAiGovernanceSessionsViolationsQuery
            : getAiGovernanceSessionsViolationsQuery;
        }

        return this.isProjectMode
          ? getProjectAiGovernanceSessionsQuery
          : getAiGovernanceSessionsQuery;
      },
      variables() {
        return this.sessionVariables;
      },
      update(data) {
        const container = data.project ?? data.group;
        return container?.aiGovernanceSessions?.nodes || [];
      },
      error() {
        this.hasError = true;
      },
    },
    // Sessions with a violation can be older than the most recent ones, so they are read on their
    // own and shown first.
    violationSessionArtifacts: {
      query() {
        return this.isProjectMode
          ? getProjectAiGovernanceSessionsViolationsQuery
          : getAiGovernanceSessionsViolationsQuery;
      },
      variables() {
        return { ...this.sessionVariables, hasViolation: true };
      },
      skip() {
        return !this.violationsFirst;
      },
      update(data) {
        return (data.project ?? data.group)?.aiGovernanceSessions?.nodes || [];
      },
      // The recent sessions still load, so the card falls back to them.
      error() {
        this.violationSessionArtifacts = [];
      },
    },
  },
  data() {
    return {
      rowHintId: uniqueId('audit-trail-row-hint-'),
      sessionArtifacts: [],
      violationSessionArtifacts: [],
      hasError: false,
    };
  },
  computed: {
    cardTitle() {
      const toReview = this.violationsFirst
        ? this.sessionNodes.some((node) => node.violationsCount > 0)
        : true;

      return this.aiGovernanceGaLayout && toReview
        ? s__('AiGovernance|Agent sessions to review')
        : s__('AiGovernance|Recent agent sessions');
    },
    isProjectMode() {
      return Boolean(this.projectFullPath);
    },
    tableFields() {
      const fields = this.isProjectMode
        ? TABLE_FIELDS.filter(({ key }) => key !== 'project')
        : TABLE_FIELDS;

      return this.violationsEnabled ? [...fields, NEEDS_REVIEW_FIELD] : fields;
    },
    connectedAgentsFilterEnabled() {
      return Boolean(this.glFeatures.aiGovernanceConnectedAgentsFilter);
    },
    violationsEnabled() {
      return Boolean(this.glFeatures.aiGovernanceViolations);
    },
    // The hasViolation filter needs ClickHouse, and only the GA layout shows the badge and title.
    violationsFirst() {
      return this.violationsEnabled && this.aiGovernanceGaLayout && this.clickHouseEnabled;
    },
    followsTimeframe() {
      return Boolean(this.aiGovernanceGaLayout);
    },
    subtitle() {
      return this.followsTimeframe ? timeframeLabel(this.timeframe) : '';
    },
    sessionVariables() {
      // `INTERNAL_DAP` is narrower than no filter at all, so only send the
      // class once the filter flag is on.
      const base = this.connectedAgentsFilterEnabled
        ? { first: LIMIT, agentClass: this.agentClass }
        : { first: LIMIT };
      // Only the side panel's session view reads these.
      if (this.openGovernancePanel) {
        base.withDetails = true;
        base.includeUsage = Boolean(this.glFeatures.aiGovernanceSessionUsage);
      }
      if (this.followsTimeframe) {
        base.sessionStartedAfter = timeframeStartTime(this.timeframe);
        base.withDetails = true;
      }

      return this.isProjectMode
        ? { ...base, projectFullPath: this.projectFullPath }
        : { ...base, groupFullPath: this.groupFullPath };
    },
    loading() {
      return (
        this.$apollo.queries.sessionArtifacts.loading ||
        this.$apollo.queries.violationSessionArtifacts.loading
      );
    },
    demoUsageEnabled() {
      return Boolean(
        this.glFeatures.aiGovernanceSessionUsage && this.glFeatures.aiGovernanceDemoUsage,
      );
    },
    sessionNodes() {
      const recent = this.sessionArtifacts || [];
      const nodes = this.violationsFirst
        ? uniqBy([...(this.violationSessionArtifacts || []), ...recent], 'id').slice(0, LIMIT)
        : recent;

      return this.demoUsageEnabled ? nodes.map((node) => withDemoUsage(node)) : nodes;
    },
    sessions() {
      return this.sessionNodes.map((node) => {
        const id = getIdFromGraphQLId(node.id);
        const sourceLabel = formatSessionSource(node);
        const { flowType } = node;
        // External sessions carry no flow type, so their source names them.
        const name = !flowType && sourceLabel ? sourceLabel : formatAgentDefinition(flowType);
        const isExternal = node.source !== 'GITLAB_DUO' && name === sourceLabel;
        // The audit events tab opens its drawer by `sessionId`, for every source.
        const drawerId = node.sessionId;

        return {
          id,
          node,
          logo: agentLogo(node.agentType),
          logoClass: agentLogoClass(node.agentType),
          // The session's own DAP page is scoped to whoever ran it, so it 404s
          // for anyone else. Link to the audit events tab instead and let it
          // open the session in the drawer.
          href: drawerId ? `?tab=agent-artifacts&session=${drawerId}` : '?tab=agent-artifacts',
          createdAt: node.sessionStartedAt,
          title: isExternal
            ? sprintf(s__('AiGovernance|Session #%{id} done by %{agent}'), {
                id: shortSessionId(node.sessionId ?? id),
                agent: name,
              })
            : sprintf(s__('AiGovernance|Session #%{id} · %{name}'), {
                id: node.sessionId ?? id,
                name,
              }),
          // When the source already names the row, do not repeat it underneath.
          subtitle: this.subtitleFor(node, name === sourceLabel ? null : sourceLabel),
          sessionLabel: `#${shortSessionId(node.sessionId ?? id)}`,
          clientType: getClientType(node),
          user: node.triggeredBy
            ? { ...node.triggeredBy, entityId: getIdFromGraphQLId(node.triggeredBy.id) }
            : null,
          project: node.project ?? null,
          violationsCount: node.violationsCount ?? null,
        };
      });
    },
    isEmpty() {
      return !this.loading && !this.hasError && this.sessions.length === 0;
    },
    errorText() {
      return this.hasError ? s__('AiGovernance|Failed to load audit logs.') : '';
    },
  },
  methods: {
    // The panel opens the session itself, with no list in between.
    openSession(event, session) {
      if (!this.openGovernancePanel || event.metaKey || event.ctrlKey || event.shiftKey) {
        return false;
      }

      event.preventDefault();
      this.openGovernancePanel(PANEL_VIEW_SESSION, { session: session.node });
      return true;
    },
    onRowClicked(item, _index, event) {
      this.trackEvent('click_card_link_on_ai_governance_dashboard', {
        label: 'audit_trail',
        property: 'row',
      });

      if (!this.openSession(event, item)) {
        visitUrl(item.href, event.metaKey || event.ctrlKey || event.shiftKey);
      }
    },
    subtitleFor(node, sourceLabel) {
      const events = n__(
        'AiGovernance|%d audit event',
        'AiGovernance|%d audit events',
        node.auditEventsCount ?? 0,
      );

      return sourceLabel ? `${events} · ${sourceLabel}` : events;
    },
  },
  // Links to the "Audit events" tab on the same governance page.
  viewAllHref: '?tab=agent-artifacts',
};
</script>

<template>
  <dashboard-list-card
    :title="cardTitle"
    :subtitle="subtitle"
    :view-all-text="s__('AiGovernance|View all audit logs')"
    :view-all-href="$options.viewAllHref"
    :view-all-label="s__('AiGovernance|View in audit log')"
    :loading="loading"
    :error-text="errorText"
    :is-empty="isEmpty"
    :empty-text="s__('AiGovernance|No recent agent sessions.')"
    :footnote="s__('AiGovernance|Shows the last 180 days, not filtered by date range.')"
    tracking-label="audit_trail"
  >
    <template v-if="aiGovernanceGaLayout" #table>
      <gl-table-lite
        :items="sessions"
        :fields="tableFields"
        primary-key="id"
        stacked="md"
        class="gl-mb-0"
        hover
        tbody-tr-class="gl-cursor-pointer"
        :tbody-tr-attr="{ 'aria-describedby': rowHintId }"
        data-testid="audit-trail-table"
        @row-clicked="onRowClicked"
      >
        <template #cell(session)="{ item }">
          <span class="gl-flex">
            <gl-link
              :href="item.href"
              tabindex="-1"
              data-testid="audit-trail-session-link"
              data-event-tracking="click_card_link_on_ai_governance_dashboard"
              data-event-label="audit_trail"
              data-event-property="row"
              @click="openSession($event, item)"
              >{{ item.sessionLabel }}</gl-link
            >
          </span>
        </template>
        <template #cell(agent)="{ item }">
          <span class="gl-flex gl-items-center gl-gap-2" data-testid="audit-trail-agent">
            <client-type-icon
              :client-type="item.clientType"
              :logo="item.logo"
              :logo-class="item.logoClass"
            />
            <span class="gl-font-bold">{{ item.clientType.name }}</span>
          </span>
        </template>
        <template #cell(user)="{ item }">
          <span
            v-if="item.user"
            class="gl-flex gl-items-center gl-gap-2"
            data-testid="audit-trail-user"
          >
            <gl-avatar
              :src="item.user.avatarUrl"
              :entity-id="item.user.entityId"
              :entity-name="item.user.name"
              :size="24"
              :alt="''"
            />
            <span class="gl-font-bold">{{ item.user.name }}</span>
          </span>
          <span v-else class="gl-flex">
            <span aria-hidden="true" class="gl-text-subtle">—</span>
            <span class="gl-sr-only">{{ __('None') }}</span>
          </span>
        </template>
        <template #cell(project)="{ item }">
          <span
            v-if="item.project"
            class="gl-flex gl-items-center gl-gap-2"
            data-testid="audit-trail-project"
          >
            <project-avatar
              :project-id="item.project.id"
              :project-name="item.project.name"
              :size="16"
              :alt="''"
            />
            <span class="gl-font-bold">{{ item.project.name }}</span>
          </span>
          <span v-else class="gl-flex">
            <span aria-hidden="true" class="gl-text-subtle">—</span>
            <span class="gl-sr-only">{{ __('None') }}</span>
          </span>
        </template>
        <template #cell(needsReview)="{ item }">
          <violations-badge :count="item.violationsCount" />
        </template>
      </gl-table-lite>
      <span :id="rowHintId" hidden>{{ s__('AiGovernance|Opens the details') }}</span>
    </template>

    <li
      v-for="session in sessions"
      :key="session.id"
      class="gl-border-b gl-border-section last:gl-border-b-0"
    >
      <gl-link
        :href="session.href"
        class="gl-flex gl-items-center gl-justify-between gl-gap-3 gl-p-4 gl-text-default hover:gl-bg-strong hover:gl-no-underline"
        data-testid="audit-trail-row"
        data-event-tracking="click_card_link_on_ai_governance_dashboard"
        data-event-label="audit_trail"
        data-event-property="row"
        @click="openSession($event, session)"
      >
        <span class="gl-flex gl-min-w-0 gl-items-center gl-gap-3">
          <img
            v-if="session.logo"
            :src="session.logo"
            :class="session.logoClass"
            :alt="''"
            width="16"
            height="16"
            class="gl-shrink-0 gl-object-contain"
            data-testid="audit-trail-logo"
          />
          <gl-icon v-else name="documents" class="gl-shrink-0 gl-text-subtle" />
          <span class="gl-min-w-0">
            <span class="gl-block gl-truncate gl-font-bold">{{ session.title }}</span>
            <span class="gl-block gl-truncate gl-text-sm gl-text-subtle">
              {{ session.subtitle }}
            </span>
          </span>
        </span>
        <span class="gl-flex gl-shrink-0 gl-items-center gl-gap-2 gl-text-sm gl-text-subtle">
          <time-ago-tooltip :time="session.createdAt" />
          <gl-icon name="chevron-right" data-testid="audit-trail-chevron" />
        </span>
      </gl-link>
    </li>
  </dashboard-list-card>
</template>
