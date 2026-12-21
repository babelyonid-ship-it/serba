import { GlEmptyState, GlLink, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import AgentFlowNoActivity from 'ee/ai/duo_agents_platform/components/common/agent_flow_no_activity.vue';

describe('AgentFlowNoActivity', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(AgentFlowNoActivity, {
      propsData: props,
      stubs: { GlEmptyState, GlSprintf },
    });
  };

  const findEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findLearnMoreLink = () => wrapper.findComponent(GlLink);

  it('renders a No activity empty state with the activity illustration', () => {
    createComponent();

    expect(findEmptyState().props()).toMatchObject({
      title: 'No activity',
      svgPath: expect.stringContaining('empty-activity-md'),
    });
  });

  it('leaves out the retention message by default', () => {
    createComponent();

    expect(findEmptyState().text()).not.toContain('Activity deleted');
    expect(findLearnMoreLink().exists()).toBe(false);
  });

  describe('with the retention message', () => {
    beforeEach(() => {
      createComponent({ showRetentionMessage: true });
    });

    it('explains that the activity was deleted', () => {
      expect(findEmptyState().text()).toContain('Activity deleted after 30 days of inactivity');
    });

    it('links to the session retention docs in a new tab', () => {
      expect(findLearnMoreLink().text()).toBe('Learn more.');
      expect(findLearnMoreLink().attributes()).toMatchObject({
        href: expect.stringContaining('sessions'),
        target: '_blank',
      });
    });
  });
});
