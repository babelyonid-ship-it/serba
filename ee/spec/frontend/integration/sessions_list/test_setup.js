import sessionsListPage from 'test_fixtures/sessions_list/integration/sessions_list.html';
import setWindowLocation from 'helpers/set_window_location_helper';
import { initDuoAgentsPlatformPage } from 'ee/ai/duo_agents_platform/index';
import { AGENT_PLATFORM_PROJECT_PAGE } from 'ee/ai/duo_agents_platform/constants';
import { saveSessionsQueryVariables } from 'ee/ai/duo_agents_platform/utils/sessions_query_state';
import { setFeatureFlags } from 'ee_jest/integration/helpers/setup_utils';
import {
  getText,
  recordedDataset,
  registerBootstrappedApp,
  screen,
  waitForAssertion,
} from 'ee_jest/integration/helpers/test_helpers';

const APP_SELECTOR = '#js-duo-agents-platform-page';

export const mountSessionsListPage = ({
  search = '',
  features = { sessionsMergeRequestFilter: true },
} = {}) => {
  const recorded = recordedDataset(sessionsListPage, APP_SELECTOR);
  const dataset = {
    ...recorded,
    agentsPlatformBaseRoute: new URL(recorded.agentsPlatformBaseRoute).pathname,
  };
  saveSessionsQueryVariables(dataset.projectPath, null);
  setFeatureFlags(features);
  setWindowLocation(`${dataset.agentsPlatformBaseRoute}/agent-sessions${search}`);

  const el = document.createElement('div');
  el.id = APP_SELECTOR.slice(1);
  Object.assign(el.dataset, dataset);
  document.body.appendChild(el);

  return registerBootstrappedApp(
    initDuoAgentsPlatformPage({
      namespace: AGENT_PLATFORM_PROJECT_PAGE,
      namespaceDatasetProperties: ['projectPath', 'projectId', 'rootGroupId'],
    }),
  );
};

export const findSessionTitles = () =>
  screen.queryAllByTestId('item-title').map((title) => getText(title));

export const waitForSessionTitles = (titles) =>
  waitForAssertion(() => {
    expect(findSessionTitles()).toEqual(titles);
  });
