// Re-exported, not copied: these share state with the global integration test_setup.js teardown.

// https://gitlab.com/gitlab-org/frontend/toolkit/tests/-/work_items/29
export { registerBootstrappedApp } from 'ee_jest/integration/helpers/test_helpers';
// https://gitlab.com/gitlab-org/frontend/toolkit/tests/-/work_items/26
export { default as setWindowLocation } from 'helpers/set_window_location_helper';
// https://gitlab.com/gitlab-org/frontend/toolkit/tests/-/work_items/30
export { ignoreConsoleMessages } from 'helpers/console_watcher';
