import { GlAlert, GlButton } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { stubComponent } from 'helpers/stub_component';
import AiAuditEvent from 'ee/compliance_violations/components/ai_audit_event.vue';
import AuditEventDetailsPanel from 'ee/agent_artifacts/components/audit_event_details_panel.vue';
import CrudComponent from '~/vue_shared/components/crud_component.vue';

describe('AiAuditEvent', () => {
  let wrapper;

  const aiAuditEvent = {
    id: '71632fbb-5429-4345-9a2f-28c4e156f635',
    eventName: 'ai_tool_invoked',
    createdAt: '2026-12-05T15:43:46Z',
    workflowId: '762',
    ipAddress: '127.0.0.1',
    details: { tool_name: 'run_command', approval_source: 'preapproved_config' },
    author: { id: 'gid://gitlab/User/1', name: 'Administrator' },
    humanAuthor: null,
  };

  const createComponent = async (props = {}) => {
    wrapper = shallowMountExtended(AiAuditEvent, {
      propsData: { aiAuditEvent, projectPath: 'group/project', ...props },
      stubs: { CrudComponent, AuditEventDetailsPanel: stubComponent(AuditEventDetailsPanel) },
    });
    // The details panel is loaded on demand.
    await waitForPromises();
  };

  const findPanel = () => wrapper.findComponent(AuditEventDetailsPanel);
  const findUnavailable = () => wrapper.findComponent(GlAlert);
  const findSessionLink = () => wrapper.findComponent(GlButton);

  describe('with the AI audit event', () => {
    beforeEach(async () => {
      await createComponent();
    });

    it('shows the event, with its name and session, in the AI audit event details panel', () => {
      expect(findPanel().props()).toMatchObject({
        event: aiAuditEvent,
        sessionId: '762',
        source: null,
        fallbackTargetDetails: 'Agent session 762',
        inline: false,
      });
      expect(findUnavailable().exists()).toBe(false);
    });

    it('links to the session in the AI audit events report', () => {
      expect(findSessionLink().attributes('href')).toBe(
        '/group/project/-/automate/governance?tab=agent-artifacts&session=762',
      );
    });
  });

  describe('without the AI audit event', () => {
    beforeEach(async () => {
      await createComponent({ aiAuditEvent: null });
    });

    it('explains that the event is not available', () => {
      expect(findUnavailable().text()).toContain(
        "The AI audit event for this violation isn't available.",
      );
      expect(findPanel().exists()).toBe(false);
    });

    it('does not link to the session, which the user usually cannot open either', () => {
      expect(findSessionLink().exists()).toBe(false);
    });
  });

  describe('when the event has no workflow ID', () => {
    beforeEach(async () => {
      await createComponent({ aiAuditEvent: { ...aiAuditEvent, workflowId: null } });
    });

    it('does not link to a session', () => {
      expect(findSessionLink().exists()).toBe(false);
    });
  });

  describe('for an AI governance session of an external agent', () => {
    const externalEvent = { ...aiAuditEvent, workflowId: null };
    const aiGovernanceSession = {
      id: 'gid://gitlab/Ai::Governance::Session/57',
      sessionId: 'e3bd4e1f-0c1d-4f2a-9a52-2f3f8f6b9d10',
      source: 'MCP',
    };

    describe('when the event carries only the session', () => {
      beforeEach(async () => {
        await createComponent({ aiAuditEvent: externalEvent, aiGovernanceSession });
      });

      it('names the session by its own session ID and source', () => {
        expect(findPanel().props()).toMatchObject({
          event: externalEvent,
          sessionId: aiGovernanceSession.sessionId,
          source: 'MCP',
          fallbackTargetDetails: `Agent session ${aiGovernanceSession.sessionId}`,
        });
      });

      it('links to the session in the AI audit events report by its own session ID', () => {
        expect(findSessionLink().attributes('href')).toBe(
          `/group/project/-/automate/governance?tab=agent-artifacts&session=${aiGovernanceSession.sessionId}`,
        );
      });
    });

    describe('when the event is not available', () => {
      beforeEach(async () => {
        await createComponent({ aiAuditEvent: null, aiGovernanceSession });
      });

      it('does not link to the session', () => {
        expect(findSessionLink().exists()).toBe(false);
      });
    });

    describe('when the event also carries a workflow ID', () => {
      beforeEach(async () => {
        await createComponent({ aiAuditEvent, aiGovernanceSession });
      });

      it('links and names the session by its own session ID', () => {
        expect(findSessionLink().attributes('href')).toBe(
          `/group/project/-/automate/governance?tab=agent-artifacts&session=${aiGovernanceSession.sessionId}`,
        );
        expect(findPanel().props('sessionId')).toBe(aiGovernanceSession.sessionId);
      });
    });
  });
});
