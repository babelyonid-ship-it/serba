import { GlBadge } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import EventViolationBadge from 'ee/agent_artifacts/components/event_violation_badge.vue';

const violationEvent = { id: 'event-1', eventName: 'ai_compliance_violation_detected' };
const flaggedToolEvent = {
  id: 'event-2',
  eventName: 'ai_tool_invoked',
  complianceViolations: [
    { id: 'gid://gitlab/ComplianceManagement::Projects::ComplianceViolation/1' },
  ],
};
const toolEvent = { id: 'event-3', eventName: 'ai_tool_invoked', complianceViolations: [] };
const plainEvent = { id: 'event-4', eventName: 'ai_agent_session_started' };

describe('EventViolationBadge', () => {
  let wrapper;

  const createComponent = ({ event, aiGovernanceViolations = true }) => {
    wrapper = shallowMountExtended(EventViolationBadge, {
      propsData: { event },
      provide: { glFeatures: { aiGovernanceViolations } },
      stubs: { GlBadge },
    });
  };

  const findBadge = () => wrapper.findComponent(GlBadge);

  it('shows a danger Violation badge on the tool call that raised a violation', () => {
    createComponent({ event: flaggedToolEvent });

    expect(findBadge().text()).toBe('Violation');
    expect(findBadge().props()).toMatchObject({ variant: 'danger', icon: 'warning' });
  });

  it.each`
    description                            | event
    ${'the compliance violation event'}    | ${violationEvent}
    ${'a tool call without a violation'}   | ${toolEvent}
    ${'an event with no violations field'} | ${plainEvent}
  `('shows nothing on $description', ({ event }) => {
    createComponent({ event });

    expect(findBadge().exists()).toBe(false);
  });

  describe('with the violations flag off', () => {
    beforeEach(() => {
      createComponent({ event: flaggedToolEvent, aiGovernanceViolations: false });
    });

    it('shows nothing', () => {
      expect(findBadge().exists()).toBe(false);
    });
  });
});
