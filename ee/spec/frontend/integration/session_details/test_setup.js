import sessionDetailsPage from 'test_fixtures/session_details/integration/session_details.html';
import setWindowLocation from 'helpers/set_window_location_helper';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { initDuoAgentsPlatformPage } from 'ee/ai/duo_agents_platform/index';
import { AGENT_PLATFORM_PROJECT_PAGE } from 'ee/ai/duo_agents_platform/constants';
import { activateVariant } from 'ee_jest/integration/helpers/setup_utils';
import {
  createPaneledPage,
  getText,
  recordedDataset,
  registerBootstrappedApp,
  screen,
  within,
} from 'ee_jest/integration/helpers/test_helpers';
import { agentFlowVariants } from './handlers';

const APP_SELECTOR = '#js-duo-agents-platform-page';

export const agentFlowSession = (variant = 'BASE') =>
  agentFlowVariants[variant].data.duoWorkflowWorkflows.edges[0].node;

export const mountSessionDetailsPage = (variant = 'BASE') => {
  activateVariant(agentFlowVariants.query, variant);
  const recorded = recordedDataset(sessionDetailsPage, APP_SELECTOR);
  const dataset = {
    ...recorded,
    agentsPlatformBaseRoute: new URL(recorded.agentsPlatformBaseRoute).pathname,
  };
  const sessionId = getIdFromGraphQLId(agentFlowSession(variant).id);
  setWindowLocation(`${dataset.agentsPlatformBaseRoute}/agent-sessions/${sessionId}`);

  const page = createPaneledPage(
    'session-details-page',
    '<div class="js-panel-actions-trailing-portal-target"></div>',
  );
  const el = document.createElement('div');
  el.id = APP_SELECTOR.slice(1);
  Object.assign(el.dataset, dataset);
  page.appendChild(el);

  return registerBootstrappedApp(
    initDuoAgentsPlatformPage({
      namespace: AGENT_PLATFORM_PROJECT_PAGE,
      namespaceDatasetProperties: ['projectPath', 'projectId', 'rootGroupId'],
    }),
  );
};

const isEnabled = (el) =>
  el !== null && !el.disabled && el.getAttribute('aria-disabled') !== 'true';

const findDetailsSidebar = () => screen.queryByTestId('session-details-rail');

const findDetailValue = (container, label) => {
  const row = within(container).queryByTestId(`row-${label}`);
  return row ? within(row).queryByTestId('detail-value') : null;
};

export const findLocationItems = () => {
  const value = findDetailValue(findDetailsSidebar(), 'Project');
  return value ? within(value).queryAllByTestId('location-item') : [];
};

export const findSidebarToggle = () => screen.queryByTestId('detail-layout-sidebar-toggle');

export const isSidebarCollapsed = () =>
  screen
    .queryByTestId('detail-layout-container')
    .classList.contains('gl-detail-layout-sidebar-collapsed');
export const findStatusBadge = () => screen.queryByTestId('status-badge-text');

const findPanelActions = () => document.querySelector('.js-panel-actions-portal-target');
const findSidePanelHeader = () => findStatusBadge()?.closest('header') ?? null;

const findButtonIn = (container, name) =>
  container ? within(container).queryByRole('button', { name }) : null;

export const findCancelSessionButton = () =>
  findButtonIn(findPanelActions(), 'Cancel') ??
  findButtonIn(findSidePanelHeader(), 'Cancel session');
export const findRetrySessionButton = () =>
  findButtonIn(findPanelActions(), 'Retry') ?? findButtonIn(findSidePanelHeader(), 'Retry session');

export const findErrorAlertText = () => {
  const alert = screen.queryByTestId('agent-flow-error-alert');
  return alert ? getText(alert) : null;
};

export const findPlanSection = () => screen.queryByTestId('plan-section');

export const findTodoDescriptions = () => {
  const plan = findPlanSection();
  return plan ? within(plan).queryAllByTestId('todo-description') : [];
};

export const findInProgressTodoSpinner = () => {
  const plan = findPlanSection();
  return plan ? within(plan).queryByRole('status', { name: 'In progress' }) : null;
};

export const expectSessionAction = (findButton, offered) => {
  expect(findStatusBadge()).not.toBeNull();
  expect(findButton() !== null).toBe(offered);
  expect(isEnabled(findButton())).toBe(offered);
};
