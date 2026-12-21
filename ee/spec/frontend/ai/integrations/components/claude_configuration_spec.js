import { GlCard } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import ClaudeConfiguration from 'ee/ai/integrations/components/claude_configuration.vue';
import ClaudeAboutCard from 'ee/ai/integrations/components/claude_about_card.vue';

describe('ClaudeConfiguration', () => {
  let wrapper;

  const createComponent = (propsData) => {
    wrapper = shallowMountExtended(ClaudeConfiguration, { propsData, stubs: { GlCard } });
  };

  const findAboutCard = () => wrapper.findComponent(ClaudeAboutCard);
  const findAccess = () => wrapper.findByTestId('claude-access');
  const findAllowedUsers = () => wrapper.findByTestId('claude-allowed-users');
  const findBoundary = () => wrapper.findByTestId('claude-boundary');

  describe('when Claude is enabled', () => {
    beforeEach(() => {
      createComponent({ enabled: true, boundary: 'ALL' });
    });

    it('shows the About block', () => {
      expect(findAboutCard().exists()).toBe(true);
    });

    it('names the access block with a second-level heading', () => {
      expect(findAccess().find('h2').text()).toBe('Who can use Claude and what Claude can access');
    });

    it('says that every member can use Claude', () => {
      expect(findAllowedUsers().find('dt').text()).toBe('Allowed users');
      expect(findAllowedUsers().find('dd').text()).toBe('Every member of this group');
    });
  });

  describe.each`
    boundary   | label
    ${'ALL'}   | ${'All groups and projects'}
    ${'ALLOW'} | ${'Allow only selected groups and projects'}
    ${'DENY'}  | ${'Always deny selected groups and projects'}
  `('when Claude is enabled with the boundary $boundary', ({ boundary, label }) => {
    beforeEach(() => {
      createComponent({ enabled: true, boundary });
    });

    it('shows the boundary', () => {
      expect(findBoundary().find('dt').text()).toBe('Boundary');
      expect(findBoundary().find('dd').text()).toBe(label);
    });
  });

  describe.each([null, '', 'SOMETHING_NEW', 'toString'])(
    'when Claude is enabled with the boundary %s',
    (boundary) => {
      beforeEach(() => {
        createComponent({ enabled: true, boundary });
      });

      it('keeps the allowed users and leaves the boundary out', () => {
        expect(findAllowedUsers().exists()).toBe(true);
        expect(findBoundary().exists()).toBe(false);
      });
    },
  );

  describe('when Claude is not enabled', () => {
    beforeEach(() => {
      createComponent({ enabled: false, boundary: 'ALL' });
    });

    it('shows only the About block', () => {
      expect(findAboutCard().exists()).toBe(true);
      expect(findAccess().exists()).toBe(false);
    });
  });
});
