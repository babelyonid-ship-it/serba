import {
  lastRequestVariables,
  setQueryVariant,
  snapshotRequests,
} from '@gitlab/frontend-tests/integration';
import { screen } from '@testing-library/vue';
import { DEPENDENCY_FIREWALL_POLICY_TYPE } from 'ee/security_orchestration/components/constants';
import { DEFAULT_MR_TITLE } from 'ee/security_orchestration/components/policy_editor/constants';
import { ignoreConsoleMessages, setFeatureFlags } from '../test_support/harness';
import {
  findButtonContainingText,
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import updatePolicy from '../fixture_variants/update_policy';
import { SYNTHETIC_SAVE_ERROR, SYNTHETIC_SECONDARY_SAVE_ERROR } from '../test_constants';
import {
  expectNoMergeRequestOpened,
  GROUP_PATH,
  mountPolicyEditor,
  POLICY_PROJECT_BRANCH,
  POLICY_PROJECT_PATH,
} from '../test_setup';

const POLICY_NAME = 'Block malicious packages';

// Spelled out rather than derived from DEFAULT_DEPENDENCY_FIREWALL_POLICY, which would make
// the assertion true by construction.
const ENFORCED_MALICIOUS_YAML = `name: ${POLICY_NAME}
description: ''
enabled: true
enforcement_type: enforced
policy_scope:
  projects:
    excluding: []
rules:
  - type: malicious
    denied:
      - is_malicious: true
type: dependency_firewall_policy
`;

const findSaveButton = () => document.querySelector('[data-testid="save-policy"]');
const findErrorAlert = () => document.querySelector('[data-testid="error-alert"]');
const findNameInput = () => document.querySelector('[data-testid="policy-name-text"]');
const findDetailsCard = () => findNameInput()?.closest('.gl-card') ?? null;
const findEnforceOption = () => findButtonContainingText('Enforce', findDetailsCard());
// Only the rule cards put a checkbox in their header.
const findRuleCards = () => [...document.querySelectorAll('.gl-card-header .custom-checkbox')];
const findRuleCardLabels = () => findRuleCards().map((card) => getText(card));
const findRuleCardCheckbox = (label) =>
  findRuleCards()
    .find((card) => getText(card) === label)
    ?.querySelector('input') ?? null;

const fillInPolicy = async () => {
  await waitAndSetValue(findNameInput, POLICY_NAME);
  await waitAndClick(() => findRuleCardCheckbox('Malicious packages'));
  await waitAndClick(findEnforceOption);
};

describe('Creating a dependency firewall policy', () => {
  // The controllers gate this type on the group's dependency firewall access.
  const fullPath = GROUP_PATH;

  const mountCreatePage = () =>
    mountPolicyEditor({ fullPath, policy: null, policyType: DEPENDENCY_FIREWALL_POLICY_TYPE });

  describe.each`
    dependencyFirewallPackageVersion | labels                                                                                            | subtitle
    ${false}                         | ${['Malicious packages', 'Known vulnerabilities', 'Licenses']}                                    | ${'Three kinds of rule, all in one policy.'}
    ${true}                          | ${['Malicious packages', 'Known vulnerabilities', 'Licenses', 'Deny packages', 'Allow packages']} | ${'Four kinds of rule, all in one policy.'}
  `(
    'with dependencyFirewallPackageVersion $dependencyFirewallPackageVersion',
    ({ dependencyFirewallPackageVersion, labels, subtitle }) => {
      setupBeforeEach(async () => {
        setFeatureFlags({ dependencyFirewallPackageVersion });
        mountCreatePage();
        await waitForElement(() => findRuleCards()[0] ?? null);
      });

      it('offers one rule card per kind of rule it describes', async () => {
        await waitForAssertion(() => {
          expect(findRuleCardLabels()).toEqual(labels);
        });
        expect(screen.getByText(subtitle)).not.toBe(null);
      });
    },
  );

  describe('when the save is rejected', () => {
    beforeEach(() => {
      setQueryVariant(updatePolicy).error();
    });

    it('renders every message the save mutation returns, and opens no merge request', async () => {
      mountCreatePage();

      await fillInPolicy();

      expect(findErrorAlert()).toBe(null);

      findSaveButton().click();

      const alert = await waitForElement(findErrorAlert);

      expect(getText(alert)).toContain(SYNTHETIC_SAVE_ERROR);
      expect(getText(alert)).toContain(SYNTHETIC_SECONDARY_SAVE_ERROR);

      expectNoMergeRequestOpened();
    });
  });

  // A successful save redirects; jsdom refuses and logs it.
  describe('when the save succeeds', () => {
    ignoreConsoleMessages([/Not implemented: navigation/]);

    it('commits the policy the form composed in create mode, then opens a merge request on the branch the commit reported', async () => {
      mountCreatePage();

      const saveButton = await waitForElement(findSaveButton);
      expect(getText(saveButton)).toBe('Configure with a merge request');

      await fillInPolicy();

      findSaveButton().click();

      await waitForAssertion(() => {
        expect(snapshotRequests().createMergeRequest).toBe(1);
      });

      expect(snapshotRequests().updatePolicy).toBe(1);
      expect(lastRequestVariables('updatePolicy')).toEqual({
        mode: 'APPEND',
        name: POLICY_NAME,
        fullPath,
        policyYaml: ENFORCED_MALICIOUS_YAML,
      });

      expect(lastRequestVariables('createMergeRequest')).toEqual({
        input: {
          projectPath: POLICY_PROJECT_PATH,
          sourceBranch: updatePolicy.BASE.data.scanExecutionPolicyCommit.branch,
          targetBranch: POLICY_PROJECT_BRANCH,
          title: DEFAULT_MR_TITLE,
          description: '',
          removeSourceBranch: true,
        },
      });

      expect(findErrorAlert()).toBe(null);
    });
  });
});
