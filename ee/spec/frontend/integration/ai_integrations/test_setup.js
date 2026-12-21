import setWindowLocation from 'helpers/set_window_location_helper';
import {
  initAiIntegrationsApp,
  initAnthropicComplianceKeyApp,
  initClaudeIntegrationApp,
  initClaudeSetupApp,
} from 'ee/ai/integrations/index';
import {
  getText,
  registerBootstrappedApp,
  screen,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import { getQueryCount } from './handlers';

export const GROUP_PATH = 'my-group';
export const INTEGRATIONS_PATH = `/groups/${GROUP_PATH}/-/automate/integrations`;
export const KEY_PAGE_PATH = `${INTEGRATIONS_PATH}/anthropic-compliance`;
export const AUDIT_EVENTS_PATH = `/groups/${GROUP_PATH}/-/automate/governance?tab=agent-artifacts`;
export const CLAUDE_PATH = `${INTEGRATIONS_PATH}/claude`;
export const CLAUDE_SETUP_PATH = `${CLAUDE_PATH}/setup`;
export const CLAUDE_SETUP_FROM_PAGE_PATH = `${CLAUDE_SETUP_PATH}?from=claude`;
export const CLAUDE_EDIT_PATH = `${CLAUDE_PATH}/edit`;
export const CLAUDE_USERS_PATH = `${CLAUDE_PATH}?tab=connected-users`;

const mountApp = ({ id, dataset, init }) => {
  const el = document.createElement('div');
  el.id = id;
  Object.assign(el.dataset, dataset);
  document.body.appendChild(el);

  return registerBootstrappedApp(init());
};

export const mountIntegrationsPage = ({
  canManage = true,
  auditEventsPath = AUDIT_EVENTS_PATH,
  complianceApiAvailable = true,
  claudeAvailable = false,
  claudeCanManage = true,
} = {}) =>
  mountApp({
    id: 'js-ai-integrations',
    dataset: {
      groupFullPath: GROUP_PATH,
      auditEventsPath,
      keyPagePath: KEY_PAGE_PATH,
      canManage: String(canManage),
      complianceApiAvailable: String(complianceApiAvailable),
      claudeAvailable: String(claudeAvailable),
      claudeCanManage: String(claudeCanManage),
      claudeSetupPath: CLAUDE_SETUP_PATH,
      claudeEditPath: CLAUDE_EDIT_PATH,
      claudeUsersPath: CLAUDE_USERS_PATH,
    },
    init: initAiIntegrationsApp,
  });

export const mountKeyPage = () =>
  mountApp({
    id: 'js-anthropic-compliance-key',
    dataset: { groupFullPath: GROUP_PATH, integrationsPath: INTEGRATIONS_PATH },
    init: initAnthropicComplianceKeyApp,
  });

export const findCard = () => screen.queryByTestId('anthropic-compliance-integration');
export const findStateBadge = () => screen.queryByTestId('anthropic-compliance-state');
export const findEnableButton = () => screen.queryByTestId('anthropic-compliance-enable');
export const findAuditEventsLink = () =>
  screen.queryByTestId('anthropic-compliance-audit-events-link');
export const findActions = () => screen.queryByTestId('anthropic-compliance-actions');
export const findDisabledReason = () =>
  screen.queryByTestId('anthropic-compliance-disabled-reason');
export const findDisabledReasonAction = () =>
  screen.queryByTestId('anthropic-compliance-disabled-reason-action');

export const findClaudeCard = () => screen.queryByTestId('claude-integration');
export const findClaudeStateBadge = () => screen.queryByTestId('claude-integration-state');
export const findClaudeEnableButton = () => screen.queryByTestId('claude-integration-enable');
export const findClaudeActions = () => screen.queryByTestId('claude-integration-actions');

export const findClaudeActionLinks = () =>
  [...findClaudeActions().querySelectorAll('[data-testid="disclosure-dropdown-item"] a')].map(
    (link) => ({ text: getText(link), href: link.getAttribute('href') }),
  );

// The Claude state is read in the browser, so no request marks the card as loaded.
export const mountClaudeIntegrationsPage = async (options) => {
  mountIntegrationsPage({ claudeAvailable: true, ...options });
  await waitForAssertion(() => {
    expect(findClaudeCard()).not.toBeNull();
    expect(findClaudeCard().querySelector('.gl-spinner-container')).toBeNull();
  });
};

export const findClaudePageStateBadge = () => screen.queryByTestId('claude-page-state');
export const findClaudePageActions = () => screen.queryByTestId('claude-page-actions');
export const findClaudePageEnableButton = () => screen.queryByTestId('claude-page-enable');
export const findClaudeAbout = () => screen.queryByTestId('claude-about');
export const findClaudeAccess = () => screen.queryByTestId('claude-access');
export const findClaudeBoundary = () => screen.queryByTestId('claude-boundary');
export const findTabLinks = () => [...document.querySelectorAll('[role="tab"]')];
export const findSelectedTab = () =>
  getText(findTabLinks().find((tab) => tab.getAttribute('aria-selected') === 'true'));

// The Claude state is read in the browser, so the badge is what marks the page as loaded.
// Mounting is setup: call it from `setupBeforeEach`.
export const mountClaudePage = async ({ canManage = true, search = '' } = {}) => {
  setWindowLocation(`${CLAUDE_PATH}${search}`);
  mountApp({
    id: 'js-ai-claude-integration',
    dataset: {
      groupFullPath: GROUP_PATH,
      canManage: String(canManage),
      setupPath: CLAUDE_SETUP_FROM_PAGE_PATH,
      editPath: CLAUDE_EDIT_PATH,
    },
    init: initClaudeIntegrationApp,
  });
  await waitForElement(findClaudePageStateBadge);
};

export const findClaudeSetupForm = () => screen.queryByTestId('claude-configuration-form');
export const findClaudeSetupBoundary = () => screen.queryByTestId('claude-configuration-boundary');
export const findClaudeSetupSubmit = () => screen.queryByTestId('claude-configuration-submit');
export const findClaudeSetupCancel = () => screen.queryByTestId('claude-configuration-cancel');
export const findClaudeSetupError = () => screen.queryByTestId('claude-configuration-error');

// Does not wait for the form: a group with Claude already on never shows it.
// Mounting is setup: call it from `setupBeforeEach`.
export const mountClaudeSetupPage = ({ returnPath = INTEGRATIONS_PATH } = {}) => {
  setWindowLocation(CLAUDE_SETUP_PATH);
  mountApp({
    id: 'js-ai-claude-setup',
    dataset: { groupFullPath: GROUP_PATH, returnPath, claudePath: CLAUDE_PATH },
    init: initClaudeSetupApp,
  });
};

// The card shows a spinner until the integration query has answered.
export const waitForCardToLoad = () =>
  waitForAssertion(() => {
    expect(getQueryCount()).toBeGreaterThan(0);
    expect(findCard()).not.toBeNull();
    expect(findCard().querySelector('.gl-spinner-container')).toBeNull();
  });

// Mounting is setup: call it from `setupBeforeEach`.
export const mountLoadedIntegrationsPage = async (options) => {
  mountIntegrationsPage(options);
  await waitForCardToLoad();
};

export const openActions = async () => {
  const toggle = findActions().querySelector('button');

  toggle.click();

  await waitForAssertion(() => {
    expect(toggle.getAttribute('aria-expanded')).toBe('true');
  });
};

const ACTION_ITEM = '[data-testid="disclosure-dropdown-item"]';

export const clickAction = (text) => {
  const item = [...findActions().querySelectorAll(ACTION_ITEM)].find((el) => getText(el) === text);

  (item.querySelector('button, a') ?? item).click();
};

// Our GlModal has no `confirm-ok-button` test id, so `waitForModalConfirm` cannot find it.
// The `show` class marks the modal as clickable.
export const confirmRemoval = () =>
  waitAndClick(() => document.querySelector('.modal.show .js-modal-action-primary'));

export const findHeading = () => screen.queryByTestId('page-heading');
export const findKeyInput = () => screen.queryByLabelText('API key');
export const findSubmitButton = () => screen.queryByTestId('anthropic-compliance-key-submit');
export const findKeyError = () => screen.queryByTestId('anthropic-compliance-key-error');
export const findSavedKeyNote = () => screen.queryByTestId('anthropic-compliance-key-saved');

// Mounting is setup: call it from `setupBeforeEach`.
export const mountLoadedKeyPage = async () => {
  mountKeyPage();
  await waitForElement(findKeyInput);
};
