import { formatNumber, n__, s__, sprintf } from '~/locale';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { formatDate } from '~/lib/utils/datetime_utility';
import { humanize } from '~/lib/utils/text_utility';
import { formatAgentDefinition } from 'ee/ai/duo_agents_platform/utils';
import { formatSessionSource } from 'ee/ai/governance/utils';
import { projectSecurityComplianceViolationPath } from 'ee/lib/utils/path_helpers/project';
import {
  CLIENT_TYPES,
  COMPLIANCE_VIOLATION_EVENT_NAME,
  DEFAULT_CLIENT_TYPE,
  MCP_CLIENT_TYPE,
  TRIGGER_EVENT_TYPE_LABELS,
} from './constants';

export const EM_DASH = '—';

/**
 * Returns the display name of a session. External sessions can have no flow
 * type, so their source names them instead.
 *
 * @param {Object} item - A session item.
 * @returns {string}
 */
export function formatSessionName(item) {
  const sourceLabel = formatSessionSource(item);

  if (!item?.flowType && sourceLabel) {
    return sourceLabel;
  }

  return formatAgentDefinition(item?.flowType);
}

/**
 * Converts a snake_case audit event name into a human-readable title.
 *
 * Examples:
 *   'ai_agent_session_ended'   => 'Agent session ended'
 *   'ai_llm_input_sent'        => 'Llm input sent'
 *   'ai_tool_invoked'          => 'Tool invoked'
 *
 * @param {string} name - The raw event name from the API.
 * @returns {string}
 */
export function formatEventName(name) {
  if (!name) return '';
  return name
    .replace(/^ai_/, '')
    .replace(/_/g, ' ')
    .replace(/^./, (c) => c.toUpperCase());
}

/**
 * Returns the local clock time of an event, as in "13:29:41". Seconds are kept, as a
 * session's events are often seconds apart.
 *
 * @param {string} time - The event's `createdAt`.
 * @returns {string}
 */
export const formatEventTime = (time) => {
  const date = new Date(time);

  return Number.isNaN(date.getTime()) ? time : formatDate(date, 'HH:MM:ss');
};

/**
 * Returns the client type object for a session artifact item.
 *
 * `agentType` is null for sessions run on the GitLab Duo Agent Platform and a
 * raw value like `claude-code` for external agents. Unknown values are
 * humanised so the report never misattributes a session to GitLab Duo.
 * MCP sessions without a recognised agent type are the GitLab MCP server itself.
 *
 * @param {Object} item - A session artifact item.
 * @returns {{ name: string, icon?: string }}
 */
export function getClientType(item) {
  if (item.source === 'MCP' && (!item.agentType || item.agentType === 'unknown')) {
    return MCP_CLIENT_TYPE;
  }

  if (!item.agentType) {
    return DEFAULT_CLIENT_TYPE;
  }

  return CLIENT_TYPES[item.agentType] || { name: humanize(item.agentType, '-') };
}

/**
 * Returns the label of a session's trigger event type, or null for sessions without one
 * (null or NONE) and for values this client doesn't know.
 *
 * @param {string|null|undefined} value - An AiGovernanceSessionTriggerEventType value.
 * @returns {string|null}
 */
export const formatTriggerEventType = (value) => TRIGGER_EVENT_TYPE_LABELS[value] ?? null;

const LINK_TYPE_CREATED = 'CREATED';
const STARTED_FROM_LINK_TYPES = ['SOURCE', 'TRIGGERED'];

// Rendered as text, so the author name must not be HTML-escaped.
const formatNoteTitle = (note) =>
  note.author?.name
    ? sprintf(s__('AgentArtifacts|Comment by %{author}'), { author: note.author.name }, false)
    : s__('AgentArtifacts|Comment');

const toLinkEntries = (connection, kind, toEntry) =>
  (connection?.nodes ?? [])
    .map((link) => ({ linkType: link.linkType, item: link[kind] }))
    .filter(({ item }) => Boolean(item))
    .map(({ linkType, item }) => ({ linkType, kind, ...toEntry(item) }));

/**
 * Groups the merge request, note, work item, and pipeline links of an AI governance
 * session into the items it was started from and the items it created.
 * Links to items the current user can't read have a `null` item and are left out.
 * `hasMore` is true when any connection has more links than were fetched.
 *
 * @param {Object} session - An AiGovernanceSession node with its link connections.
 * @returns {{ startedFrom: Array<Object>, created: Array<Object>, hasMore: boolean }}
 */
export function groupSessionLinks(session) {
  const entries = [
    ...toLinkEntries(session?.mergeRequestLinks, 'mergeRequest', (mergeRequest) => ({
      id: mergeRequest.id,
      title: mergeRequest.title,
      reference: mergeRequest.reference,
      url: mergeRequest.webPath,
    })),
    ...toLinkEntries(session?.workItemLinks, 'workItem', (workItem) => ({
      id: workItem.id,
      title: workItem.title,
      reference: workItem.reference,
      url: workItem.webPath,
      workItemType: {
        name: workItem.workItemType?.name,
        iconName: workItem.workItemType?.iconName,
      },
    })),
    ...toLinkEntries(session?.noteLinks, 'note', (note) => ({
      id: note.id,
      title: formatNoteTitle(note),
      reference: null,
      url: note.url,
    })),
    ...toLinkEntries(session?.pipelineLinks, 'pipeline', (pipeline) => ({
      id: pipeline.id,
      title: sprintf(
        s__('AgentArtifacts|Pipeline #%{id}'),
        { id: getIdFromGraphQLId(pipeline.id) },
        false,
      ),
      reference: null,
      url: pipeline.path,
    })),
  ];

  const withLinkType = (matches) =>
    entries.filter(({ linkType }) => matches(linkType)).map(({ linkType, ...entry }) => entry);

  return {
    startedFrom: withLinkType((linkType) => STARTED_FROM_LINK_TYPES.includes(linkType)),
    created: withLinkType((linkType) => linkType === LINK_TYPE_CREATED),
    hasMore: [
      session?.mergeRequestLinks,
      session?.workItemLinks,
      session?.noteLinks,
      session?.pipelineLinks,
    ].some((connection) => connection?.pageInfo?.hasNextPage === true),
  };
}

/**
 * Moves focus into a side panel. The panel is focusable only until focus leaves it again,
 * as in the redirect_scroll_keys_to_panel directive, so a click inside never lands on it.
 *
 * @param {HTMLElement} element - The panel's root element.
 */
export function focusPanel(element) {
  if (!element) return;

  if (!element.hasAttribute('tabindex')) {
    element.setAttribute('tabindex', '-1');
    element.addEventListener('blur', () => element.removeAttribute('tabindex'), { once: true });
  }

  element.focus();
}

/**
 * Formats a session's usage with its unit, as in "12.5 credits". Anything other than
 * available usage renders as an em dash; `usageEmptyTooltip` says why.
 *
 * @param {Object|null|undefined} usage - An AiGovernanceSessionUsage node.
 * @returns {string}
 */
export function formatUsage(usage) {
  // Simulated usage of an external agent session (`ai_governance_demo_usage`) reports tokens, not credits.
  if (usage?.status === 'AVAILABLE' && usage.credits == null && usage.tokens != null) {
    return sprintf(
      n__('AgentArtifacts|%{tokens} token', 'AgentArtifacts|%{tokens} tokens', usage.tokens),
      { tokens: formatNumber(usage.tokens) },
      false,
    );
  }

  if (usage?.status !== 'AVAILABLE' || usage.credits == null) {
    return EM_DASH;
  }

  // Round to the 3 decimals formatNumber shows, so the plural matches the number shown.
  const credits = Math.round(usage.credits * 1000) / 1000;

  return sprintf(
    n__('AgentArtifacts|%{credits} credit', 'AgentArtifacts|%{credits} credits', credits),
    { credits: formatNumber(credits) },
    false,
  );
}

// Simulated usage for demos, see `withDemoUsage`. Credits per run of a flow, roughly as billed.
const DEMO_CREDITS_BY_FLOW = { resolve_sast_vulnerability: 4 };
const DEMO_DEFAULT_CREDITS = 3;
const DEMO_TOKENS = 150000;
const DEMO_MODEL = 'claude-sonnet-4';

// A stable number for a string, so a session gets the same simulated usage on every load.
const hashString = (value) => {
  let hash = 0;

  for (let i = 0; i < value.length; i += 1) {
    hash = (hash * 31 + value.charCodeAt(i)) % 1000003;
  }

  /* eslint-disable no-bitwise -- Spreads the seeds of neighboring ids, which differ by 1, across the range. */
  hash = Math.imul(hash ^ (hash >>> 16), 0x85ebca6b);
  hash = Math.imul(hash ^ (hash >>> 13), 0xc2b2ae35);

  return (hash ^ (hash >>> 16)) >>> 0;
};
/* eslint-enable no-bitwise */

/**
 * Fills in simulated usage for demos (`ai_governance_demo_usage`), never read from billing. A GitLab Duo
 * session reports credits, near the known cost of its flow, and a session of an external agent reports
 * tokens. Both vary around the base, up to 15% for credits and 50% for tokens, derived from the session
 * id. Usage that billing already reported stays as it is.
 *
 * @param {Object} session - An AiGovernanceSession node.
 * @returns {Object} The session, with simulated `usage` when it had none available.
 */
export function withDemoUsage(session) {
  if (!session || session.usage?.status === 'AVAILABLE') return session;

  const isExternal = session.source !== 'GITLAB_DUO' || Boolean(session.agentType);
  if (!isExternal && !session.sessionId) return session;

  const seed = hashString(String(session.id));
  const usage = {
    __typename: 'AiGovernanceSessionUsage',
    status: 'AVAILABLE',
    unavailableReason: null,
    credits: null,
    tokens: null,
    primaryModel: null,
    updatedAt: session.sessionStartedAt ?? null,
  };

  if (isExternal) {
    usage.tokens = Math.round((DEMO_TOKENS * (0.5 + (seed % 101) / 100)) / 100) * 100;
  } else {
    const flow = String(session.flowType ?? '').split('/')[0];
    const base = DEMO_CREDITS_BY_FLOW[flow] ?? DEMO_DEFAULT_CREDITS;

    usage.credits = Math.round(base * (0.85 + (seed % 31) / 100) * 10) / 10;
    usage.primaryModel = DEMO_MODEL;
  }

  return { ...session, usage };
}

/**
 * Explains an em dash in the usage column. External agents run through GitLab Duo are
 * billed per model call without a session, so billing never reports credits for them.
 *
 * @param {Object} session - An AiGovernanceSession node with `usage`.
 * @returns {string}
 */
export function usageEmptyTooltip({ usage, source, agentType }) {
  if (source !== 'GITLAB_DUO') {
    return s__('AgentArtifacts|Only GitLab Duo sessions use GitLab Credits.');
  }

  // Billing never reports external agents' credits per session, so the API says pending and then
  // not billed. Both are misleading for them.
  if (agentType) {
    return s__(
      "AgentArtifacts|Billed to the user. GitLab doesn't record these credits per session yet.",
    );
  }

  if (usage?.status === 'PENDING') {
    return s__(
      "AgentArtifacts|Billing hasn't reported credits for this session yet. It updates about every 6 hours.",
    );
  }

  if (usage?.unavailableReason === 'ANALYTICS_OFF') {
    return s__('AgentArtifacts|Usage requires ClickHouse for analytics.');
  }

  if (usage?.unavailableReason === 'NO_RECENT_SYNC') {
    return s__("AgentArtifacts|Billing hasn't reported any GitLab Credits in the last 90 days.");
  }

  return s__(
    "AgentArtifacts|No billed credits recorded for this session. Promotional and beta usage isn't billed per session.",
  );
}

// The compliance violation an `ai_compliance_violation_detected` event points to, or null.
export const violationPath = (event, projectFullPath) => {
  const violationId = event?.details?.compliance_violation_id;

  if (event?.eventName !== COMPLIANCE_VIOLATION_EVENT_NAME || !violationId || !projectFullPath) {
    return null;
  }

  return projectSecurityComplianceViolationPath(projectFullPath, violationId);
};
