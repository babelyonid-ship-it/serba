import { graphql } from 'msw';
import { server } from 'ee_jest/integration/server';

// Re-exported, not copied: the app and subscription helpers share state with the global
// integration test_setup.js teardown.

// https://gitlab.com/gitlab-org/frontend/toolkit/tests/-/work_items/29
export {
  registerBootstrappedApp,
  simulatePageReload,
} from 'ee_jest/integration/helpers/test_helpers';
// https://gitlab.com/gitlab-org/frontend/toolkit/tests/-/work_items/7
export {
  waitForAppToSubscribe,
  pushSubscriptionData,
} from 'ee_jest/integration/helpers/test_helpers';

// These rely on globals the monolith Jest setup provides: a per-test `window.gon`,
// `global.jsdom` and `global.jestConsoleWatcher`.
// https://gitlab.com/gitlab-org/frontend/toolkit/tests/-/work_items/31
export { setFeatureFlags } from 'ee_jest/integration/helpers/setup_utils';
// https://gitlab.com/gitlab-org/frontend/toolkit/tests/-/work_items/26
export { default as setWindowLocation } from 'helpers/set_window_location_helper';
export { TEST_HOST } from 'helpers/test_constants';
// https://gitlab.com/gitlab-org/frontend/toolkit/tests/-/work_items/30
export { ignoreConsoleMessages } from 'helpers/console_watcher';
// The MSW server the global integration setup starts, for a spec's own `server.use` overrides.
export { server };

// Leaves every permissions request unanswered, so the page stays in its loading state.
export const holdPermissionRequests = () => {
  server.use(graphql.query('securityPolicyPermissions', () => new Promise(() => {})));
};

const operationNames = async (request) => {
  if (request.method === 'GET') return [new URL(request.url).searchParams.get('operationName')];

  const body = await request.json().catch(() => null);
  return [].concat(body ?? []).map((operation) => operation?.operationName);
};

// For specs whose loading and loaded states render alike: resolves after MSW has answered
// `operationName` and the page has had a macrotask to apply the response.
export const waitForMockedResponse = (operationName) =>
  new Promise((resolve) => {
    const listener = async ({ request }) => {
      if (!(await operationNames(request.clone())).includes(operationName)) return;

      server.events.removeListener('response:mocked', listener);
      setTimeout(resolve);
    };

    server.events.on('response:mocked', listener);
  });
