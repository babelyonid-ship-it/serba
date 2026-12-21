import { lastRequestVariables, setQueryVariant } from '@gitlab/frontend-tests/integration';
import { parse } from 'yaml';
import allPolicyTypes from 'test_fixtures/graphql/security_policies/integration/project_security_policies_all_policy_types.query.graphql.json';
import {
  APPROVAL_POLICY_TYPE,
  PIPELINE_EXECUTION_POLICY_TYPE,
  SCAN_EXECUTION_POLICY_TYPE,
  VULNERABILITY_MANAGEMENT_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import {
  getText,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import updatePolicy from '../fixture_variants/update_policy';
import { SYNTHETIC_SAVE_ERROR } from '../test_constants';
import {
  EXISTING_APPROVAL_POLICY,
  EXISTING_SCAN_EXECUTION_POLICY,
  expectNoMergeRequestOpened,
  mountPolicyEditor,
  PROJECT_PATH,
} from '../test_setup';

// `test_setup.js` keys existing policies to the base recording, which has neither type.
const policyFromRecording = (name) => {
  const node = allPolicyTypes.data.namespace.securityPolicies.nodes.find(
    (policy) => policy.name === name,
  );

  if (!node) {
    throw new Error(
      `No policy named "${name}" in the project_security_policies_all_policy_types fixture. Regenerate it from ee/spec/frontend/fixtures/security_policies_integration.rb, whose policy names this helper depends on.`,
    );
  }

  return parse(node.yaml);
};

const EXISTING_PIPELINE_EXECUTION_POLICY = policyFromRecording('Inject compliance pipeline');
const EXISTING_VULNERABILITY_MANAGEMENT_POLICY = policyFromRecording(
  'Resolve no longer detected vulnerabilities',
);

// Spelled out rather than derived from the recording, so a change the editor makes on the way
// back out shows up as a diff here. The CI project is a factory sequence, so it is read back.
const [{ project: CI_PROJECT_PATH }] = EXISTING_PIPELINE_EXECUTION_POLICY.content.include;

const PIPELINE_EXECUTION_YAML = `name: Inject compliance pipeline
description: This policy enforces execution of custom CI in the pipeline
enabled: true
policy_scope: {}
pipeline_config_strategy: inject_ci
content:
  include:
    - project: ${CI_PROJECT_PATH}
      file: .gitlab-ci.yml
metadata: {}
suffix: null
skip_ci:
  allowed: false
no_pipeline:
  allowed: false
type: pipeline_execution_policy
`;

const VULNERABILITY_MANAGEMENT_YAML = `name: Resolve no longer detected vulnerabilities
description: This policy enforces resolving of no longer detected low SAST vulnerabilities
enabled: true
policy_scope: {}
rules:
  - type: no_longer_detected
    scanners:
      - sast
    severity_levels:
      - low
actions:
  - type: auto_resolve
type: vulnerability_management_policy
`;

const findSaveButton = () => document.querySelector('[data-testid="save-policy"]');
const findDeleteButton = () => document.querySelector('[data-testid="delete-policy"]');
const findErrorAlert = () => document.querySelector('[data-testid="error-alert"]');
// BModal swallows clicks until the `show` class lands, as `waitForModalConfirm` notes.
// Found by class, not role: a role query computes styles on every poll and slows the wait.
const findDeleteConfirmButton = () => {
  const modal = document.querySelector('#delete-modal.show');
  const button = modal?.querySelector('.js-modal-action-secondary');

  return button && getText(button) === 'Delete policy' ? button : null;
};

// Enabled once the editor has looked up the CI file's project, which mounts its ref selectors.
const findCiFilePathInput = () => document.querySelector('#file-path:not([disabled])');
const findLoadingIcon = () => document.querySelector('.gl-spinner');

// The editor keeps querying after `findLoaded` renders. Waiting for its spinners here keeps
// that rendering out of the test body's waits, where it projects as a slow wait.
const waitForEditorToLoad = async (findLoaded) => {
  await waitForElement(findLoaded);
  await waitForAssertion(() => {
    expect(findLoadingIcon()).toBe(null);
  });
};

const deletePolicy = async () => {
  await waitAndClick(findDeleteButton);
  await waitAndClick(findDeleteConfirmButton);
};

describe('Existing policies', () => {
  beforeEach(() => {
    // Stubbed to fail so the flow stops at the save mutation.
    setQueryVariant(updatePolicy).error();
  });

  describe.each`
    policyType                              | policy                                      | expectedYaml                     | findLoaded
    ${PIPELINE_EXECUTION_POLICY_TYPE}       | ${EXISTING_PIPELINE_EXECUTION_POLICY}       | ${PIPELINE_EXECUTION_YAML}       | ${findCiFilePathInput}
    ${VULNERABILITY_MANAGEMENT_POLICY_TYPE} | ${EXISTING_VULNERABILITY_MANAGEMENT_POLICY} | ${VULNERABILITY_MANAGEMENT_YAML} | ${findSaveButton}
  `('$policyType', ({ policyType, policy, expectedYaml, findLoaded }) => {
    setupBeforeEach(async () => {
      mountPolicyEditor({ policyType, policy });

      await waitForEditorToLoad(findLoaded);
    });

    it('replaces the unchanged policy', async () => {
      // Pins edit mode: a create page would compose APPEND instead.
      expect(getText(findSaveButton())).toBe('Update via merge request');

      findSaveButton().click();

      await waitForAssertion(() => {
        expect(lastRequestVariables('updatePolicy')).toEqual({
          mode: 'REPLACE',
          name: policy.name,
          fullPath: PROJECT_PATH,
          policyYaml: expectedYaml,
        });
      });

      const alert = await waitForElement(findErrorAlert);
      expect(getText(alert)).toContain(SYNTHETIC_SAVE_ERROR);
      expectNoMergeRequestOpened();
    });

    it('removes the policy', async () => {
      await deletePolicy();

      await waitForAssertion(() => {
        expect(lastRequestVariables('updatePolicy')).toMatchObject({
          mode: 'REMOVE',
          name: policy.name,
          fullPath: PROJECT_PATH,
        });
      });

      await waitForElement(findErrorAlert);
      expectNoMergeRequestOpened();
    });
  });

  describe.each`
    policyType                    | policy
    ${APPROVAL_POLICY_TYPE}       | ${EXISTING_APPROVAL_POLICY}
    ${SCAN_EXECUTION_POLICY_TYPE} | ${EXISTING_SCAN_EXECUTION_POLICY}
  `('$policyType', ({ policyType, policy }) => {
    setupBeforeEach(async () => {
      mountPolicyEditor({ policyType });

      await waitForEditorToLoad(findDeleteButton);
    });

    it('removes the policy', async () => {
      await deletePolicy();

      await waitForAssertion(() => {
        expect(lastRequestVariables('updatePolicy')).toMatchObject({
          mode: 'REMOVE',
          name: policy.name,
          fullPath: PROJECT_PATH,
        });
      });

      await waitForElement(findErrorAlert);
      expectNoMergeRequestOpened();
    });
  });
});
