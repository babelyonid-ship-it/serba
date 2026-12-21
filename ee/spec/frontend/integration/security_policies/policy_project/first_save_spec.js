import {
  lastRequestVariables,
  setQueryVariant,
  snapshotRequests,
} from '@gitlab/frontend-tests/integration';
import { screen } from '@testing-library/vue';
import createdBroadcast from 'test_fixtures/graphql/security_policies/integration/subscriptions/security_policy_project_created.json';
import createFailedBroadcast from 'test_fixtures/graphql/security_policies/integration/subscriptions/security_policy_project_create_failed.json';
import { DEFAULT_MR_TITLE } from 'ee/security_orchestration/components/policy_editor/constants';
import {
  ignoreConsoleMessages,
  pushSubscriptionData,
  waitForAppToSubscribe,
} from '../test_support/harness';
import {
  getText,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import createPolicyProjectAsync from '../fixture_variants/create_policy_project_async';
import updatePolicy from '../fixture_variants/update_policy';
import { SYNTHETIC_SAVE_ERROR } from '../test_constants';
import { PROJECT_PATH, mountPolicyEditor } from '../test_setup';

const POLICY_NAME = 'First policy in a new policy project';
const SUBSCRIPTION = 'getSecurityPolicyProject';

const { project: createdProject } = createdBroadcast.data.securityPolicyProjectCreated;
const {
  errors: [createFailedMessage],
} = createFailedBroadcast.data.securityPolicyProjectCreated;

const findSaveButton = () => screen.queryByTestId('save-policy');
const findErrorAlert = () => screen.queryByTestId('error-alert');
const findNameInput = () => screen.queryByTestId('policy-name-text');
const findNoPolicyProjectInfo = () => screen.queryByTestId('no-spp-info');

// `orchestration_policy_data` renders a missing policy project as `nil.to_json`.
const mountWithoutPolicyProject = () =>
  mountPolicyEditor({
    fullPath: PROJECT_PATH,
    policy: null,
    dataset: { assignedPolicyProject: 'null' },
  });

const fillAndSave = async () => {
  await waitAndSetValue(findNameInput, POLICY_NAME);
  (await waitForElement(findSaveButton)).click();
};

describe('Saving the first policy of a project without a policy project', () => {
  setupBeforeEach(async () => {
    mountWithoutPolicyProject();

    await waitForAppToSubscribe(SUBSCRIPTION);
    await waitForElement(findSaveButton);
  });

  it('tells the user a new policy project will be created on save', () => {
    expect(findNoPolicyProjectInfo()).not.toBe(null);
    expect(getText(findSaveButton())).toBe('Create new project with the new policy');
  });

  // A successful save redirects; jsdom refuses and logs it.
  describe('when the policy project is created', () => {
    ignoreConsoleMessages([/Not implemented: navigation/]);

    it('creates the policy project first, then commits to the one the broadcast names', async () => {
      await fillAndSave();

      await waitForAssertion(() => {
        expect(lastRequestVariables('createPolicyProjectAsync')).toEqual({
          fullPath: PROJECT_PATH,
        });
      });
      expect(snapshotRequests().updatePolicy).toBeUndefined();

      pushSubscriptionData(SUBSCRIPTION, createdBroadcast.data);

      await waitForAssertion(() => {
        expect(snapshotRequests().createMergeRequest).toBe(1);
      });

      expect(lastRequestVariables('updatePolicy')).toMatchObject({
        mode: 'APPEND',
        name: POLICY_NAME,
        fullPath: PROJECT_PATH,
      });
      expect(lastRequestVariables('createMergeRequest')).toEqual({
        input: {
          projectPath: createdProject.fullPath,
          sourceBranch: updatePolicy.BASE.data.scanExecutionPolicyCommit.branch,
          targetBranch: createdProject.branch.rootRef,
          title: DEFAULT_MR_TITLE,
          description: '',
          removeSourceBranch: true,
        },
      });
      expect(findErrorAlert()).toBe(null);
    });
  });

  describe('when the worker reports that the policy project could not be created', () => {
    it('renders the broadcast error and commits nothing', async () => {
      await fillAndSave();

      await waitForAssertion(() => {
        expect(lastRequestVariables('createPolicyProjectAsync')).toEqual({
          fullPath: PROJECT_PATH,
        });
      });

      pushSubscriptionData(SUBSCRIPTION, createFailedBroadcast.data);

      await waitForAssertion(() => {
        expect(getText(findErrorAlert())).toContain(createFailedMessage);
      });
      expect(snapshotRequests().updatePolicy).toBeUndefined();
      expect(snapshotRequests().createMergeRequest).toBeUndefined();
    });
  });

  describe('when the create mutation is rejected', () => {
    beforeEach(() => {
      setQueryVariant(createPolicyProjectAsync).forbidden();
    });

    it('renders the rejection, commits nothing and lets the user save again', async () => {
      await fillAndSave();

      await waitForAssertion(() => {
        expect(getText(findErrorAlert())).toContain(SYNTHETIC_SAVE_ERROR);
      });

      expect(lastRequestVariables('createPolicyProjectAsync')).toEqual({ fullPath: PROJECT_PATH });
      expect(snapshotRequests().updatePolicy).toBeUndefined();
      expect(findSaveButton().getAttribute('aria-disabled')).not.toBe('true');
    });
  });
});
