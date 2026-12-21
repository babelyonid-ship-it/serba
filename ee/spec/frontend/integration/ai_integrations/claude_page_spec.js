import { getText, waitForAssertion } from 'ee_jest/integration/helpers/test_helpers';
import { CLAUDE_INTEGRATION_STORAGE_KEY } from 'ee/ai/integrations/graphql/resolvers';
import { resetAiIntegrationsState } from './handlers';
import {
  CLAUDE_EDIT_PATH,
  CLAUDE_SETUP_FROM_PAGE_PATH,
  GROUP_PATH,
  findClaudeAbout,
  findClaudeAccess,
  findClaudeBoundary,
  findClaudePageActions,
  findClaudePageEnableButton,
  findClaudePageStateBadge,
  findSelectedTab,
  findTabLinks,
  mountClaudePage,
} from './test_setup';

const storeIntegration = (integration, groupPath = GROUP_PATH) =>
  localStorage.setItem(
    CLAUDE_INTEGRATION_STORAGE_KEY,
    JSON.stringify({ [groupPath]: integration }),
  );

describe('Claude page', () => {
  beforeEach(() => {
    resetAiIntegrationsState();
  });

  afterEach(() => {
    localStorage.clear();
  });

  describe('when Claude is enabled for the group', () => {
    setupBeforeEach(async () => {
      storeIntegration({ enabled: true });
      await mountClaudePage();
    });

    it('shows Claude as active, with how it is set up', () => {
      expect(getText(findClaudePageStateBadge())).toBe('Active');
      expect(getText(findClaudeAbout())).toContain('GitLab MCP server');
      expect(getText(findClaudeAccess())).toContain('Every member of this group');
      expect(getText(findClaudeBoundary())).toContain('All groups and projects');
    });

    it('opens on the configuration, beside a tab for member access', () => {
      expect(findTabLinks().map((tab) => getText(tab))).toEqual(['Configuration', 'Member access']);
      expect(findSelectedTab()).toBe('Configuration');
    });

    it('links to the configuration form from the menu', async () => {
      const toggle = findClaudePageActions().querySelector('button');

      toggle.click();

      await waitForAssertion(() => {
        expect(toggle.getAttribute('aria-expanded')).toBe('true');
      });
      expect(
        [
          ...findClaudePageActions().querySelectorAll('[data-testid="disclosure-dropdown-item"] a'),
        ].map((link) => ({ text: getText(link), href: link.getAttribute('href') })),
      ).toEqual([{ text: 'Edit configuration', href: CLAUDE_EDIT_PATH }]);
    });

    it('keeps the chosen tab in the URL', async () => {
      findTabLinks()[1].click();

      await waitForAssertion(() => {
        expect(findSelectedTab()).toBe('Member access');
      });
      expect(window.location.search).toBe('?tab=connected-users');
    });
  });

  describe('when the page is opened on member access', () => {
    setupBeforeEach(async () => {
      storeIntegration({ enabled: true });
      await mountClaudePage({ search: '?tab=connected-users' });
    });

    it('opens on member access, with the state still in the header', async () => {
      await waitForAssertion(() => {
        expect(findSelectedTab()).toBe('Member access');
      });
      expect(getText(findClaudePageStateBadge())).toBe('Active');
    });
  });

  describe.each(['?tab=', '?tab=unknown', '?tab[]=connected-users'])(
    'when the page is opened with %s',
    (search) => {
      setupBeforeEach(async () => {
        storeIntegration({ enabled: true });
        await mountClaudePage({ search });
      });

      it('opens on the configuration', () => {
        expect(findSelectedTab()).toBe('Configuration');
      });
    },
  );

  describe('when Claude is not enabled', () => {
    setupBeforeEach(async () => {
      await mountClaudePage();
    });

    it('shows Claude as inactive, with only what the integration is', () => {
      expect(getText(findClaudePageStateBadge())).toBe('Inactive');
      expect(findClaudeAbout()).not.toBeNull();
      expect(findClaudeAccess()).toBeNull();
    });

    it('offers to enable it on the setup page, without a menu', () => {
      expect(findClaudePageEnableButton().getAttribute('href')).toBe(CLAUDE_SETUP_FROM_PAGE_PATH);
      expect(findClaudePageActions()).toBeNull();
    });
  });

  describe('when Claude is enabled for another group only', () => {
    setupBeforeEach(async () => {
      storeIntegration({ enabled: true }, 'other-group');
      await mountClaudePage();
    });

    it('shows Claude as inactive', () => {
      expect(getText(findClaudePageStateBadge())).toBe('Inactive');
    });
  });

  describe('when the user cannot manage Claude', () => {
    describe('and Claude is enabled for the group', () => {
      setupBeforeEach(async () => {
        storeIntegration({ enabled: true });
        await mountClaudePage({ canManage: false });
      });

      it('shows the state and the configuration, without a menu', () => {
        expect(getText(findClaudePageStateBadge())).toBe('Active');
        expect(findClaudeAccess()).not.toBeNull();
        expect(findClaudePageActions()).toBeNull();
      });
    });

    describe('and Claude is not enabled', () => {
      setupBeforeEach(async () => {
        await mountClaudePage({ canManage: false });
      });

      it('shows Claude as inactive, without the Enable button', () => {
        expect(getText(findClaudePageStateBadge())).toBe('Inactive');
        expect(findClaudePageEnableButton()).toBeNull();
      });
    });
  });
});
