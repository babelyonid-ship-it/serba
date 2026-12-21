import { s__ } from '~/locale';
import {
  FLOW_TRIGGER_TYPES,
  FLOW_TRIGGER_TYPE_MERGE_REQUEST_CODE_CONFLICT,
  FLOW_TRIGGER_TYPE_MERGE_REQUEST_READY,
  FLOW_TRIGGER_WEBHOOK_TYPES,
} from 'ee/ai/duo_agents_platform/constants';

// Keyed by the raw `agentType` wire values. Entries without an `icon` render an
// initial-letter avatar instead of a sprite.
export const CLIENT_TYPES = {
  'claude-code': { name: s__('AgentArtifacts|Claude') },
  'claude-ai': { name: s__('AgentArtifacts|Claude.ai') },
  opencode: { name: s__('AgentArtifacts|OpenCode') },
  cursor: { name: s__('AgentArtifacts|Cursor') },
  codex: { name: s__('AgentArtifacts|Codex') },
};

// `tanuki` is the GitLab logo, as the MCP server isn't a Duo session.
export const MCP_CLIENT_TYPE = {
  name: s__('AgentArtifacts|GitLab MCP server'),
  icon: 'tanuki',
};

export const DEFAULT_CLIENT_TYPE = {
  name: s__('AgentArtifacts|GitLab Duo'),
  icon: 'tanuki-ai',
};

// Written into the session by compliance violation detection, with the violation's id in its details.
export const COMPLIANCE_VIOLATION_EVENT_NAME = 'ai_compliance_violation_detected';

// Target type of an AI audit event of an external agent session. Matches
// ComplianceManagement::Projects::AiAuditEventReference::AI_GOVERNANCE_SESSION_TARGET_TYPE.
export const SESSION_TARGET_TYPE = 'Ai::Governance::Session';

// Values of the Status filter token, sent as `hasViolation`.
export const STATUS_HAS_VIOLATION = 'has_violation';
export const STATUS_NO_VIOLATIONS = 'no_violations';

export const TRIGGER_EVENT_TYPE_NONE = 'NONE';

// Labels every `AiGovernanceSessionTriggerEventType` value except NONE, from the trigger
// creation form's constants so the two can't drift.
export const TRIGGER_EVENT_TYPE_LABELS = Object.fromEntries(
  [
    ...FLOW_TRIGGER_TYPES,
    FLOW_TRIGGER_TYPE_MERGE_REQUEST_READY,
    FLOW_TRIGGER_TYPE_MERGE_REQUEST_CODE_CONFLICT,
    ...FLOW_TRIGGER_WEBHOOK_TYPES,
  ].map(({ graphQL, text }) => [graphQL, text]),
);

// Not offered as filters, though sessions with them still show in the details:
// - COMMIT_TO_DEFAULT_BRANCH: users can no longer create these triggers
// - SECURITY_POLICY: users never create these triggers, only the system does
// - webhook types: until the trigger form can create them, https://gitlab.com/gitlab-org/gitlab/-/work_items/642267
export const TRIGGER_EVENT_TYPE_OPTIONS = [
  ...[
    'MENTION',
    'ASSIGN',
    'ASSIGN_REVIEWER',
    'PIPELINE_HOOKS',
    'MERGE_REQUEST',
    'MERGE_REQUEST_READY',
    'MERGE_REQUEST_CODE_CONFLICT',
    'WORK_ITEM',
    'SCHEDULED',
  ].map((value) => ({ value, title: TRIGGER_EVENT_TYPE_LABELS[value] })),
  { value: TRIGGER_EVENT_TYPE_NONE, title: s__('AgentArtifacts|None') },
];
