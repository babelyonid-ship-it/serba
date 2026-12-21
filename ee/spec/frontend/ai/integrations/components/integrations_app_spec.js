import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import IntegrationsApp from 'ee/ai/integrations/components/integrations_app.vue';
import AnthropicComplianceCard from 'ee/ai/integrations/components/anthropic_compliance_card.vue';
import ClaudeCard from 'ee/ai/integrations/components/claude_card.vue';

describe('IntegrationsApp', () => {
  let wrapper;

  const propsData = {
    groupFullPath: 'my-group',
    auditEventsPath: '/groups/my-group/-/automate/governance?tab=agent-artifacts',
    keyPagePath: '/groups/my-group/-/automate/integrations/anthropic-compliance',
    canManage: true,
    complianceApiAvailable: true,
    claudeAvailable: true,
    claudeCanManage: false,
    claudeSetupPath: '/groups/my-group/-/automate/integrations/claude/setup',
    claudeEditPath: '/groups/my-group/-/automate/integrations/claude/edit',
    claudeUsersPath: '/groups/my-group/-/automate/integrations/claude?tab=connected-users',
  };

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(IntegrationsApp, { propsData: { ...propsData, ...props } });
  };

  const findComplianceCard = () => wrapper.findComponent(AnthropicComplianceCard);
  const findClaudeCard = () => wrapper.findComponent(ClaudeCard);

  it('renders the page heading', () => {
    createComponent();

    expect(wrapper.findComponent(PageHeading).props('heading')).toBe('Integrations');
  });

  it('renders the Compliance API card with the group, paths, and permissions', () => {
    createComponent();

    expect(findComplianceCard().props()).toEqual({
      groupFullPath: 'my-group',
      auditEventsPath: propsData.auditEventsPath,
      keyPagePath: propsData.keyPagePath,
      canManage: true,
    });
  });

  it('renders the Claude card with the group, paths, and its own permission', () => {
    createComponent();

    expect(findClaudeCard().props()).toEqual({
      groupFullPath: 'my-group',
      canManage: false,
      setupPath: propsData.claudeSetupPath,
      editPath: propsData.claudeEditPath,
      usersPath: propsData.claudeUsersPath,
    });
  });

  describe('when the Compliance API is not available', () => {
    it('renders only the Claude card', () => {
      createComponent({ complianceApiAvailable: false });

      expect(findComplianceCard().exists()).toBe(false);
      expect(findClaudeCard().exists()).toBe(true);
    });
  });

  describe('when Claude is not available', () => {
    it('renders only the Compliance API card', () => {
      createComponent({ claudeAvailable: false });

      expect(findClaudeCard().exists()).toBe(false);
      expect(findComplianceCard().exists()).toBe(true);
    });
  });
});
