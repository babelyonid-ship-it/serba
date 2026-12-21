import {
  lastRequestVariables,
  setQueryVariant,
  snapshotRequests,
} from '@gitlab/frontend-tests/integration';
import { screen } from '@testing-library/vue';
import { PIPELINE_EXECUTION_POLICY_TYPE } from 'ee/security_orchestration/components/constants';
import { ignoreConsoleMessages } from '../test_support/harness';
import {
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import updatePolicy from '../fixture_variants/update_policy';
import { SYNTHETIC_SAVE_ERROR, SYNTHETIC_SECONDARY_SAVE_ERROR } from '../test_constants';
import { expectNoMergeRequestOpened, mountPolicyEditor, PROJECT_PATH } from '../test_setup';

const POLICY_NAME = 'Nightly compliance pipeline';
const START_TIME = '09:00';
const TRIGGERED_CONDITIONS_TEXT = /Configure your conditions in the pipeline execution file/;

// Spelled out rather than derived from DEFAULT_SCHEDULE, which would make the assertion true
// by construction. A weekly cadence starts on Monday with a one-day window; keys follow the
// order they were entered in.
const SCHEDULED_YAML = `name: ${POLICY_NAME}
description: ''
enabled: true
content:
  include:
    - project: ''
skip_ci:
  allowed: false
schedules:
  - type: weekly
    start_time: '${START_TIME}'
    time_window:
      value: 86400
      distribution: random
    branches:
      - main
      - develop
    days:
      - Monday
type: pipeline_execution_schedule_policy
`;

const INJECTED_YAML = `name: ${POLICY_NAME}
description: ''
enabled: true
content:
  include:
    - project: ''
skip_ci:
  allowed: false
pipeline_config_strategy: inject_policy
variables_override:
  allowed: false
  exceptions: []
type: pipeline_execution_policy
`;

const findSaveButton = () => document.querySelector('[data-testid="save-policy"]');
const findErrorAlert = () => document.querySelector('[data-testid="error-alert"]');
const findNameInput = () => document.querySelector('[data-testid="policy-name-text"]');
const findStrategyToggle = () =>
  document.querySelector('[data-testid="strategy-selector-dropdown"] button');
const findListboxOption = (value) =>
  document.querySelector(`[data-testid="listbox-item-${value}"]`);
const findBranchesInput = () => document.querySelector('[data-testid="branches-input"]');
// The cadence listbox has no test id, and its toggle drops the aria-label, so it is found
// through its own option.
const findToggleOf = (value) =>
  findListboxOption(value)?.closest('.gl-new-dropdown')?.querySelector('.gl-new-dropdown-toggle') ??
  null;
const findTriggeredConditionsText = () => screen.queryByText(TRIGGERED_CONDITIONS_TEXT);

const selectStrategy = async (value) => {
  await waitAndClick(findStrategyToggle);
  await waitAndClick(() => findListboxOption(value));
};

const fillInSchedule = async () => {
  await waitAndSetValue(findBranchesInput, 'main, develop');
  await waitAndClick(() => findToggleOf('weekly'));
  await waitAndClick(() => findListboxOption('weekly'));
  await waitAndClick(() => findToggleOf(START_TIME));
  await waitAndClick(() => findListboxOption(START_TIME));
};

describe('Creating a scheduled pipeline execution policy', () => {
  const fullPath = PROJECT_PATH;

  const mountCreatePage = async () => {
    mountPolicyEditor({ fullPath, policy: null, policyType: PIPELINE_EXECUTION_POLICY_TYPE });
    await waitAndSetValue(findNameInput, POLICY_NAME);
  };

  describe('when the save succeeds', () => {
    // A successful save redirects; jsdom refuses and logs it.
    ignoreConsoleMessages([/Not implemented: navigation/]);

    const saveAndWaitForMergeRequest = async () => {
      findSaveButton().click();

      await waitForAssertion(() => {
        expect(snapshotRequests().createMergeRequest).toBe(1);
      });
    };

    it('swaps the triggered conditions for the schedule form, and commits the schedule entered there', async () => {
      await mountCreatePage();

      expect(findTriggeredConditionsText()).not.toBe(null);
      expect(findBranchesInput()).toBe(null);

      await selectStrategy('schedule');

      await waitForElement(findBranchesInput);
      expect(findTriggeredConditionsText()).toBe(null);

      await fillInSchedule();
      await saveAndWaitForMergeRequest();

      expect(lastRequestVariables('updatePolicy')).toEqual({
        mode: 'APPEND',
        name: POLICY_NAME,
        fullPath,
        policyYaml: SCHEDULED_YAML,
      });
      expect(findErrorAlert()).toBe(null);
    });

    it('drops the schedule once the strategy is switched back to inject', async () => {
      await mountCreatePage();

      await selectStrategy('schedule');
      await waitForElement(findBranchesInput);
      await selectStrategy('inject_policy');

      await waitForElement(findTriggeredConditionsText);
      await saveAndWaitForMergeRequest();

      expect(lastRequestVariables('updatePolicy')).toEqual({
        mode: 'APPEND',
        name: POLICY_NAME,
        fullPath,
        policyYaml: INJECTED_YAML,
      });
    });
  });

  describe('when the save is rejected', () => {
    beforeEach(() => {
      setQueryVariant(updatePolicy).error();
    });

    it('rejects the scheduled policy it composed, renders every message, and opens no merge request', async () => {
      await mountCreatePage();

      await selectStrategy('schedule');
      await fillInSchedule();

      expect(findErrorAlert()).toBe(null);

      findSaveButton().click();

      const alert = await waitForElement(findErrorAlert);

      expect(getText(alert)).toContain(SYNTHETIC_SAVE_ERROR);
      expect(getText(alert)).toContain(SYNTHETIC_SECONDARY_SAVE_ERROR);
      expect(lastRequestVariables('updatePolicy').policyYaml).toBe(SCHEDULED_YAML);

      expectNoMergeRequestOpened();
    });
  });
});
