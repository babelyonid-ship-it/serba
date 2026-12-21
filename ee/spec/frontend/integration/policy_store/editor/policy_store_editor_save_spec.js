import { lastRequestVariables, snapshotRequests } from '@gitlab/frontend-tests/integration';
import { screen } from '@testing-library/vue';
import {
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  whenEnabled,
} from '../test_support/dom_helpers';
import { ignoreConsoleMessages } from '../test_support/harness';
import {
  GROUP_POLICY_ID,
  ORGANIZATION_ID,
  ORGANIZATION_POLICY_ID,
  RECORDED_GROUP_PATH,
  mountPolicyStoreEditor,
} from '../test_setup';

// The key `visitUrlWithAlerts` from @gitlab/frontend-utils queues alerts under; the package exports no reader.
const queuedAlerts = () => JSON.parse(sessionStorage.getItem('vueGlobalAlerts') || '[]');

const ORGANIZATION_GID = `gid://gitlab/Organizations::Organization/${ORGANIZATION_ID}`;
// The rule the generator stores on both policies; the editor sends a custom rule's Rego as `value`.
const CUSTOM_RULE = { type: 'custom', value: 'package governance' };

const findNameInput = () => screen.queryByTestId('policy-name');
const findReviewStepButton = () =>
  screen
    .queryAllByTestId('wizard-step-button')
    .find((button) => !button.disabled && getText(button).includes('Review impact')) ?? null;
const findSaveButton = () => screen.queryByTestId('save-policy-button');

// Spelled out from the generator's `before_all` policies, so a field the serializer drops fails.
describe.each([
  {
    level: 'group',
    resource: { fullPath: RECORDED_GROUP_PATH, policyId: GROUP_POLICY_ID },
    name: 'Audit new projects',
    expectedVariables: {
      groupPath: RECORDED_GROUP_PATH,
      policyId: GROUP_POLICY_ID,
      description: '',
      mode: 'audit',
      triggerType: 'project.after_create',
      rules: [CUSTOM_RULE],
      actions: [{ type: 'log_audit_trail', value: {} }],
    },
  },
  {
    level: 'organization',
    resource: { organizationId: ORGANIZATION_ID, policyId: ORGANIZATION_POLICY_ID },
    name: 'Require approval for deployments',
    expectedVariables: {
      organizationId: ORGANIZATION_GID,
      policyId: ORGANIZATION_POLICY_ID,
      description: '',
      mode: 'enforce',
      triggerType: 'deployment_requested',
      rules: [CUSTOM_RULE],
      actions: [{ type: 'require_approval', value: {} }],
    },
  },
])('Saving an edited policy at the $level', ({ resource, name, expectedVariables }) => {
  const newName = `${name} (renamed)`;

  // A successful save navigates; jsdom refuses and logs it. Ignoring the message keeps the
  // production `visitUrl` in the chain instead of mocking away part of the flow.
  ignoreConsoleMessages([/Not implemented: navigation/]);

  beforeEach(() => {
    // The harness does not reset storage, and the save queues its alert there.
    sessionStorage.clear();
  });

  setupBeforeEach(async () => {
    mountPolicyStoreEditor(resource);

    await waitForAssertion(() => {
      expect(findNameInput()?.value).toBe(name);
    });
  });

  it('sends the renamed policy without touching its scope, and queues the success alert', async () => {
    await waitAndSetValue(findNameInput, newName);
    await waitAndClick(whenEnabled(findReviewStepButton));
    await waitAndClick(whenEnabled(findSaveButton));

    await waitForAssertion(() => {
      expect(snapshotRequests().governPolicyUpdate).toBe(1);
    });

    const variables = lastRequestVariables('governPolicyUpdate');

    expect(variables).toEqual({ ...expectedVariables, name: newName });

    await waitForAssertion(() => {
      expect(queuedAlerts()).toEqual([
        expect.objectContaining({
          message: `Policy ${newName} was updated.`,
          variant: 'success',
        }),
      ]);
    });
  });
});
