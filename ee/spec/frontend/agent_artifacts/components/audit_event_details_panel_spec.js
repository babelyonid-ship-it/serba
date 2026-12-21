import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import AuditEventDetailsPanel from 'ee/agent_artifacts/components/audit_event_details_panel.vue';
import SummarySection from 'ee/agent_artifacts/components/summary_section.vue';
import DetailsSection from 'ee/agent_artifacts/components/details_section.vue';
import ViolationsSection from 'ee/agent_artifacts/components/violations_section.vue';

describe('AuditEventDetailsPanel', () => {
  let wrapper;

  const mockEvent = {
    eventName: 'tool_execution',
    workflowId: '1908',
    details: { input_prompt: 'hello' },
  };

  const createComponent = (props = {}, provide = {}) => {
    wrapper = shallowMountExtended(AuditEventDetailsPanel, {
      propsData: {
        event: mockEvent,
        flowName: 'false_positive_detection/v1',
        sessionId: '1908',
        ...props,
      },
      provide: { glFeatures: { aiGovernanceViolations: true }, ...provide },
    });
  };

  const findPanel = () => wrapper.findByTestId('audit-event-details-panel');
  const findTitle = () => wrapper.findByTestId('audit-event-title');
  const findSummarySection = () => wrapper.findComponent(SummarySection);
  const findDetailsSection = () => wrapper.findComponent(DetailsSection);
  const findDownloadSlot = () => wrapper.findByTestId('download-slot-content');

  beforeEach(() => {
    createComponent();
  });

  it('renders the panel', () => {
    expect(findPanel().exists()).toBe(true);
  });

  it('renders the formatted event name as the title', () => {
    expect(findTitle().text()).toBe('Tool execution');
  });

  describe('violations', () => {
    const findViolationsSection = () => wrapper.findComponent(ViolationsSection);
    const violations = [
      {
        id: 'gid://gitlab/ComplianceManagement::Projects::ComplianceViolation/1',
        status: 'DETECTED',
        project: { id: 'gid://gitlab/Project/1', fullPath: 'group/project' },
        complianceControl: { id: '1', name: 'delete_tools_require_approval' },
      },
    ];

    it('renders the violations of the event', () => {
      createComponent({ event: { ...mockEvent, complianceViolations: violations } });

      expect(findViolationsSection().props('violations')).toEqual(violations);
    });

    it.each`
      description                  | complianceViolations
      ${'without violations'}      | ${[]}
      ${'without the field'}       | ${undefined}
      ${'with a null field value'} | ${null}
    `('does not render the section $description', ({ complianceViolations }) => {
      createComponent({ event: { ...mockEvent, complianceViolations } });

      expect(findViolationsSection().exists()).toBe(false);
    });
  });

  it('renders the SummarySection with the event', () => {
    expect(findSummarySection().exists()).toBe(true);
    expect(findSummarySection().props('event')).toEqual(mockEvent);
  });

  describe('target', () => {
    it.each([
      ['unset', null, 'Ai::DuoWorkflows::Workflow'],
      ['GITLAB_DUO', 'GITLAB_DUO', 'Ai::DuoWorkflows::Workflow'],
      ['CLAUDE_CODE_GLAB', 'CLAUDE_CODE_GLAB', 'Ai::Governance::Session'],
      ['CLAUDE_CODE_COMPLIANCE_API', 'CLAUDE_CODE_COMPLIANCE_API', 'Ai::Governance::Session'],
    ])('passes the target type for a source of %s', (_, source, targetType) => {
      createComponent({ source });

      expect(findSummarySection().props('targetType')).toBe(targetType);
    });

    it('builds the target details from the flow name and session id', () => {
      expect(findSummarySection().props('targetDetails')).toBe(
        'false_positive_detection/v1 session 1908',
      );
    });

    it('builds the target details for an external session from the session, not the event', () => {
      createComponent({
        event: { ...mockEvent, workflowId: null },
        flowName: 'Claude (glab)',
        sessionId: 'abc-123',
        source: 'CLAUDE_CODE_GLAB',
      });

      expect(findSummarySection().props('targetDetails')).toBe('Claude (glab) session abc-123');
    });

    describe.each([
      ['flow name', { flowName: '' }],
      ['session id', { sessionId: '' }],
    ])('when the %s is missing', (_, props) => {
      beforeEach(() => {
        createComponent(props);
      });

      it('leaves the target details blank', () => {
        expect(findSummarySection().props('targetDetails')).toBe('');
      });
    });

    describe('when there is no flow name', () => {
      it('uses the fallback target details', () => {
        createComponent({ flowName: '', fallbackTargetDetails: 'Agent session 1908' });

        expect(findSummarySection().props('targetDetails')).toBe('Agent session 1908');
      });
    });
  });

  it('renders the DetailsSection with the event details', () => {
    expect(findDetailsSection().exists()).toBe(true);
    expect(findDetailsSection().props('details')).toEqual(mockEvent.details);
  });

  it('spaces the sections for a view of their own', () => {
    expect(findSummarySection().classes()).toContain('gl-mt-6');
    expect(findDetailsSection().classes()).toContain('gl-mt-6');
  });

  describe('when inline under the event row', () => {
    beforeEach(() => {
      wrapper = shallowMountExtended(AuditEventDetailsPanel, {
        propsData: { event: mockEvent, sessionId: '1908', inline: true },
        slots: { 'download-action': '<span data-testid="download-slot-content">Download</span>' },
      });
    });

    it('leaves out the title, which the row already shows', () => {
      expect(findTitle().exists()).toBe(false);
    });

    it('still renders the download action', () => {
      expect(findDownloadSlot().exists()).toBe(true);
    });

    it('renders the summary and details closer together', () => {
      expect(findSummarySection().classes()).toContain('gl-mt-3');
      expect(findDetailsSection().classes()).toContain('gl-mt-3');
      expect(findDetailsSection().props('details')).toEqual(mockEvent.details);
    });
  });

  it('renders the download action slot alongside the title', () => {
    wrapper = shallowMountExtended(AuditEventDetailsPanel, {
      propsData: { event: mockEvent, flowName: 'false_positive_detection/v1', sessionId: '1908' },
      slots: { 'download-action': '<span data-testid="download-slot-content">Download</span>' },
    });

    expect(findDownloadSlot().exists()).toBe(true);
  });

  describe('View violation', () => {
    const violationEvent = {
      eventName: 'ai_compliance_violation_detected',
      details: { compliance_violation_id: 42, compliance_control: 'delete_tools_require_approval' },
    };
    const findViolationButton = () => wrapper.findByTestId('view-violation-button');

    it('links a violation event to its compliance violation in the session project', () => {
      createComponent({ event: violationEvent, projectFullPath: 'gitlab-org/demo' });

      expect(findViolationButton().attributes('href')).toBe(
        '/gitlab-org/demo/-/security/compliance_violations/42',
      );
      expect(findViolationButton().text()).toBe('View violation');
    });

    describe('Create policy', () => {
      const findPolicyButton = () => wrapper.findByTestId('create-policy-button');
      const props = { event: violationEvent, projectFullPath: 'gitlab-org/demo' };

      it('links to the policy store the page provides', () => {
        createComponent(props, { policyStorePath: '/groups/gitlab-org/-/security/policy_store' });

        expect(findPolicyButton().attributes('href')).toBe(
          '/groups/gitlab-org/-/security/policy_store',
        );
        expect(findPolicyButton().text()).toBe('Create policy');
      });

      it.each`
        description                                     | provide
        ${'when the user cannot open the policy store'} | ${{}}
        ${'with the violations flag off'}               | ${{ policyStorePath: '/groups/gitlab-org/-/security/policy_store', glFeatures: { aiGovernanceViolations: false } }}
      `('is not shown $description', ({ provide }) => {
        createComponent(props, provide);

        expect(findPolicyButton().exists()).toBe(false);
      });
    });

    it.each`
      description                       | props
      ${'another event'}                | ${{ event: mockEvent, projectFullPath: 'gitlab-org/demo' }}
      ${'a session without a project'}  | ${{ event: violationEvent }}
      ${'an event without a violation'} | ${{ event: { ...violationEvent, details: {} }, projectFullPath: 'gitlab-org/demo' }}
    `('is not shown for $description', ({ props }) => {
      createComponent(props, { policyStorePath: '/groups/gitlab-org/-/security/policy_store' });

      expect(findViolationButton().exists()).toBe(false);
      expect(wrapper.findByTestId('create-policy-button').exists()).toBe(false);
    });
  });
});
