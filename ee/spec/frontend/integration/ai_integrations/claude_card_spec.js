import { getText, waitForAssertion } from 'ee_jest/integration/helpers/test_helpers';
import { CLAUDE_INTEGRATION_STORAGE_KEY } from 'ee/ai/integrations/graphql/resolvers';
import { resetAiIntegrationsState } from './handlers';
import {
  CLAUDE_EDIT_PATH,
  CLAUDE_SETUP_PATH,
  CLAUDE_USERS_PATH,
  GROUP_PATH,
  findCard,
  findClaudeActionLinks,
  findClaudeActions,
  findClaudeCard,
  findClaudeEnableButton,
  findClaudeStateBadge,
  mountClaudeIntegrationsPage,
  mountLoadedIntegrationsPage,
} from './test_setup';

describe('Claude card on the AI Integrations page', () => {
  beforeEach(() => {
    resetAiIntegrationsState();
  });

  afterEach(() => {
    localStorage.clear();
  });

  describe('when Claude is not available', () => {
    setupBeforeEach(async () => {
      await mountLoadedIntegrationsPage();
    });

    it('shows only the Compliance API card', () => {
      expect(findCard()).not.toBeNull();
      expect(findClaudeCard()).toBeNull();
    });
  });

  describe('when Claude is available and not enabled', () => {
    setupBeforeEach(async () => {
      await mountClaudeIntegrationsPage();
    });

    it('shows Claude as inactive and offers to enable it on the setup page', () => {
      expect(getText(findClaudeStateBadge())).toBe('Inactive');
      expect(findClaudeEnableButton().getAttribute('href')).toBe(CLAUDE_SETUP_PATH);
      expect(findClaudeActions()).toBeNull();
    });

    it('keeps the Compliance API card beside it', () => {
      expect(findCard()).not.toBeNull();
    });
  });

  describe('when Claude is enabled for the group', () => {
    setupBeforeEach(async () => {
      localStorage.setItem(
        CLAUDE_INTEGRATION_STORAGE_KEY,
        JSON.stringify({ [GROUP_PATH]: { enabled: true } }),
      );
      await mountClaudeIntegrationsPage();
    });

    it('shows Claude as active, without the Enable button', () => {
      expect(getText(findClaudeStateBadge())).toBe('Active');
      expect(findClaudeEnableButton()).toBeNull();
    });

    it('links to the configuration and member access from the menu', async () => {
      const toggle = findClaudeActions().querySelector('button');

      toggle.click();

      await waitForAssertion(() => {
        expect(toggle.getAttribute('aria-expanded')).toBe('true');
      });
      expect(findClaudeActionLinks()).toEqual([
        { text: 'Edit configuration', href: CLAUDE_EDIT_PATH },
        { text: 'Manage member access', href: CLAUDE_USERS_PATH },
      ]);
    });
  });

  describe('when the user cannot manage Claude', () => {
    describe('and Claude is not enabled', () => {
      setupBeforeEach(async () => {
        await mountClaudeIntegrationsPage({ claudeCanManage: false });
      });

      it('shows Claude as inactive, without the Enable button', () => {
        expect(getText(findClaudeStateBadge())).toBe('Inactive');
        expect(findClaudeEnableButton()).toBeNull();
        expect(findClaudeActions()).toBeNull();
      });
    });

    describe('and Claude is enabled for the group', () => {
      setupBeforeEach(async () => {
        localStorage.setItem(
          CLAUDE_INTEGRATION_STORAGE_KEY,
          JSON.stringify({ [GROUP_PATH]: { enabled: true } }),
        );
        await mountClaudeIntegrationsPage({ claudeCanManage: false });
      });

      it('shows Claude as active, without the Enable button', () => {
        expect(getText(findClaudeStateBadge())).toBe('Active');
        expect(findClaudeEnableButton()).toBeNull();
      });

      it('links only to member access from the menu', async () => {
        const toggle = findClaudeActions().querySelector('button');

        toggle.click();

        await waitForAssertion(() => {
          expect(toggle.getAttribute('aria-expanded')).toBe('true');
        });
        expect(findClaudeActionLinks()).toEqual([
          { text: 'Manage member access', href: CLAUDE_USERS_PATH },
        ]);
      });
    });
  });

  describe('when only Claude is available', () => {
    setupBeforeEach(async () => {
      await mountClaudeIntegrationsPage({ complianceApiAvailable: false });
    });

    it('shows only the Claude card', () => {
      expect(findClaudeCard()).not.toBeNull();
      expect(findCard()).toBeNull();
    });
  });
});
