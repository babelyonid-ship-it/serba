import {
  getText,
  waitForAssertion,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import { visitUrl } from '~/lib/utils/url_utility';
import { CLAUDE_INTEGRATION_STORAGE_KEY } from 'ee/ai/integrations/graphql/resolvers';
import { getQueryCount, resetAiIntegrationsState } from './handlers';
import {
  CLAUDE_PATH,
  GROUP_PATH,
  INTEGRATIONS_PATH,
  findClaudeAbout,
  findClaudeSetupBoundary,
  findClaudeSetupCancel,
  findClaudeSetupError,
  findClaudeSetupForm,
  findClaudeSetupSubmit,
  findHeading,
  mountClaudeSetupPage,
} from './test_setup';

jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

const storeIntegration = (integration, groupPath = GROUP_PATH) =>
  localStorage.setItem(
    CLAUDE_INTEGRATION_STORAGE_KEY,
    JSON.stringify({ [groupPath]: integration }),
  );
const storedIntegrations = () => JSON.parse(localStorage.getItem(CLAUDE_INTEGRATION_STORAGE_KEY));

const expectVisit = (path) =>
  waitForAssertion(() => {
    expect(visitUrl).toHaveBeenCalledWith(path);
  });

describe('Set up Claude page', () => {
  beforeEach(() => {
    resetAiIntegrationsState();
    visitUrl.mockClear();
  });

  afterEach(() => {
    localStorage.clear();
  });

  describe('when Claude is not enabled', () => {
    setupBeforeEach(async () => {
      mountClaudeSetupPage();
      await waitForElement(findClaudeSetupForm);
    });

    it('shows what the integration is and what the Owner chooses', () => {
      expect(getText(findHeading())).toBe('Set up Claude');
      expect(getText(findClaudeAbout())).toContain('GitLab MCP server');
      expect(getText(findClaudeSetupForm())).toContain('Who can use Claude');
      expect(findClaudeSetupBoundary().value).toBe('ALL');
      expect(getText(findClaudeSetupSubmit())).toBe('Enable Claude');
    });

    it('cancels to the integrations page, storing nothing', () => {
      expect(findClaudeSetupCancel().getAttribute('href')).toBe(INTEGRATIONS_PATH);
      expect(localStorage.getItem(CLAUDE_INTEGRATION_STORAGE_KEY)).toBeNull();
      expect(visitUrl).not.toHaveBeenCalled();
    });

    it('enables Claude for all groups and projects and returns to the integrations page', async () => {
      findClaudeSetupSubmit().click();

      await expectVisit(INTEGRATIONS_PATH);
      expect(visitUrl).toHaveBeenCalledTimes(1);
      expect(storedIntegrations()).toEqual({ [GROUP_PATH]: { enabled: true, boundary: 'ALL' } });
      expect(getQueryCount()).toBe(0);
    });

    it('enables Claude once on a double click', async () => {
      const setItem = jest.spyOn(Storage.prototype, 'setItem');

      findClaudeSetupSubmit().click();
      findClaudeSetupSubmit().click();
      await expectVisit(INTEGRATIONS_PATH);

      expect(setItem).toHaveBeenCalledTimes(1);
      expect(visitUrl).toHaveBeenCalledTimes(1);
    });

    describe('when the browser refuses to store the choice', () => {
      it('stays on the page with an error, then enables Claude on the next attempt', async () => {
        const setItem = jest.spyOn(Storage.prototype, 'setItem').mockImplementationOnce(() => {
          throw new Error('QuotaExceededError');
        });

        findClaudeSetupSubmit().click();

        await waitForElement(findClaudeSetupError);
        expect(getText(findClaudeSetupError())).toBe('Could not enable Claude. Try again.');
        expect(document.activeElement).toBe(findClaudeSetupError());
        expect(visitUrl).not.toHaveBeenCalled();
        expect(localStorage.getItem(CLAUDE_INTEGRATION_STORAGE_KEY)).toBeNull();

        findClaudeSetupSubmit().click();

        await expectVisit(INTEGRATIONS_PATH);
        expect(setItem).toHaveBeenCalledTimes(2);
        expect(storedIntegrations()).toEqual({ [GROUP_PATH]: { enabled: true, boundary: 'ALL' } });
      });
    });
  });

  describe('when the Owner came from the Claude page', () => {
    setupBeforeEach(async () => {
      mountClaudeSetupPage({ returnPath: CLAUDE_PATH });
      await waitForElement(findClaudeSetupForm);
    });

    it('cancels to the Claude page', () => {
      expect(findClaudeSetupCancel().getAttribute('href')).toBe(CLAUDE_PATH);
    });

    it('returns to the Claude page after enabling', async () => {
      findClaudeSetupSubmit().click();

      await expectVisit(CLAUDE_PATH);
      expect(visitUrl).toHaveBeenCalledTimes(1);
    });
  });

  describe('when Claude is already enabled for the group', () => {
    setupBeforeEach(async () => {
      storeIntegration({ enabled: true, boundary: 'ALL' });
      mountClaudeSetupPage();
      await expectVisit(CLAUDE_PATH);
    });

    it('sends the Owner to the Claude page without showing the form', () => {
      expect(visitUrl).toHaveBeenCalledTimes(1);
      expect(findClaudeSetupForm()).toBeNull();
    });
  });

  describe('when Claude is enabled for another group only', () => {
    setupBeforeEach(async () => {
      storeIntegration({ enabled: true, boundary: 'ALL' }, 'other-group');
      mountClaudeSetupPage();
      await waitForElement(findClaudeSetupForm);
    });

    it('sets up this group and keeps the other one', async () => {
      findClaudeSetupSubmit().click();

      await expectVisit(INTEGRATIONS_PATH);
      expect(storedIntegrations()).toEqual({
        'other-group': { enabled: true, boundary: 'ALL' },
        [GROUP_PATH]: { enabled: true, boundary: 'ALL' },
      });
    });
  });
});
