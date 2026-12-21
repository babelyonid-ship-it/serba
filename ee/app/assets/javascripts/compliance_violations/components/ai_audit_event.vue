<script>
import { defineAsyncComponent } from 'vue';
import { GlAlert, GlButton } from '@gitlab/ui';
import { s__, sprintf } from '~/locale';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import { projectAutomateGovernancePath } from 'ee/lib/utils/path_helpers/project';

const AGENT_ARTIFACTS_TAB = 'agent-artifacts';

// The AI audit event a violation was raised from, with a link to its agent session.
export default {
  name: 'AiAuditEvent',
  components: {
    // Loaded on demand: the panel imports the AI agent logos, which would otherwise become
    // assets of this page's entry and be loaded as scripts.
    AuditEventDetailsPanel: defineAsyncComponent(
      () => import('ee/agent_artifacts/components/audit_event_details_panel.vue'),
    ),
    CrudComponent,
    GlAlert,
    GlButton,
  },
  props: {
    // Null when the event cannot be loaded (e.g. missing permissions, private session,
    // lookup error, or the event is no longer stored).
    aiAuditEvent: {
      type: Object,
      required: false,
      default: null,
    },
    // The AI governance session of an external agent the event belongs to. Null for GitLab Duo
    // sessions, which the event names by its workflow ID.
    aiGovernanceSession: {
      type: Object,
      required: false,
      default: null,
    },
    projectPath: {
      type: String,
      required: true,
    },
  },
  computed: {
    // Read from the event: without it the user usually can't open the session either. The AI audit
    // events report opens a GitLab Duo session by its workflow ID and an external session by its
    // own session ID; an event can carry both, and the violation's session decides.
    sessionId() {
      if (!this.aiAuditEvent) return null;

      return this.aiGovernanceSession?.sessionId || this.aiAuditEvent.workflowId || null;
    },
    sessionSource() {
      return this.aiGovernanceSession?.source || null;
    },
    targetDetails() {
      if (!this.sessionId) return '';

      return sprintf(s__('ComplianceViolation|Agent session %{sessionId}'), {
        sessionId: this.sessionId,
      });
    },
    sessionPath() {
      if (!this.sessionId) return null;

      return projectAutomateGovernancePath(this.projectPath, {
        tab: AGENT_ARTIFACTS_TAB,
        session: this.sessionId,
      });
    },
  },
};
</script>

<template>
  <crud-component data-testid="ai-audit-event">
    <template #title>
      {{ s__('ComplianceViolation|AI audit event captured') }}
    </template>

    <template v-if="sessionPath" #actions>
      <gl-button :href="sessionPath" size="small" data-testid="ai-audit-event-session-link">
        {{ s__('ComplianceViolation|View agent session') }}
      </gl-button>
    </template>

    <template #default>
      <audit-event-details-panel
        v-if="aiAuditEvent"
        :event="aiAuditEvent"
        :session-id="sessionId || ''"
        :source="sessionSource"
        :fallback-target-details="targetDetails"
      />
      <gl-alert v-else variant="info" :dismissible="false" data-testid="ai-audit-event-unavailable">
        {{ s__("ComplianceViolation|The AI audit event for this violation isn't available.") }}
      </gl-alert>
    </template>
  </crud-component>
</template>
