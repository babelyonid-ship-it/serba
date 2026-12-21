import { GlCard } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import ClaudeAboutCard from 'ee/ai/integrations/components/claude_about_card.vue';

describe('ClaudeAboutCard', () => {
  let wrapper;

  beforeEach(() => {
    wrapper = shallowMountExtended(ClaudeAboutCard, { stubs: { GlCard } });
  });

  it('names the block with a second-level heading', () => {
    expect(wrapper.findByRole('heading', { level: 2 }).text()).toBe('About Claude integration');
  });

  it('says how Claude connects, and nothing else', () => {
    expect(wrapper.findAll('dt').wrappers.map((dt) => dt.text())).toEqual(['Connection method']);
    expect(wrapper.find('dd').text()).toBe('GitLab MCP server');
  });
});
