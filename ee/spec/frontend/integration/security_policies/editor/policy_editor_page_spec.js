import { screen } from '@testing-library/vue';
import { parse } from 'yaml';
import projectAllPolicyTypes from 'test_fixtures/graphql/security_policies/integration/project_security_policies_all_policy_types.query.graphql.json';
import groupAllPolicyTypes from 'test_fixtures/graphql/security_policies/integration/group_security_policies_all_policy_types.query.graphql.json';
import {
  APPROVAL_POLICY_TYPE,
  DEPENDENCY_FIREWALL_POLICY_TYPE,
  PIPELINE_EXECUTION_POLICY_TYPE,
  SCAN_EXECUTION_POLICY_TYPE,
  VULNERABILITY_MANAGEMENT_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import { TEST_HOST } from '../test_support/harness';
import { getText, waitForElement } from '../test_support/dom_helpers';
import {
  EXISTING_APPROVAL_POLICY,
  EXISTING_SCAN_EXECUTION_POLICY,
  GROUP_PATH,
  mountPolicyEditor,
  PROJECT_PATH,
} from '../test_setup';

// Parsed the way `FetchPolicyService` hands the edit view its policy.
const policyOfType = (fixture, type) => {
  const node = fixture.data.namespace.securityPolicies.nodes.find((policy) => policy.type === type);

  if (!node) {
    throw new Error(
      `No ${type} in the all_policy_types fixture. Regenerate it from ee/spec/frontend/fixtures/security_policies_integration.rb.`,
    );
  }

  return parse(node.yaml);
};

// A CI file in another project makes the editor look up that project's ID, which has no
// recording until https://gitlab.com/gitlab-org/gitlab/-/merge_requests/281931 merges.
// The page title does not depend on it, so the include keeps only its file.
const withoutCiProject = (policy) => ({
  ...policy,
  content: { include: policy.content.include.map(({ project, ...include }) => include) },
});

const findHeading = () => screen.queryByTestId('page-heading');
const findTypeSelector = () => screen.queryByTestId('policy-selection-wizard');
const findEditor = () => document.querySelector('.policy-editor');
const findSaveButton = () => screen.queryByTestId('save-policy');
const findSelectButton = (type) => screen.queryByTestId(`select-policy-${type}`);
const findAutoDismissBanner = () => screen.queryByText(/Experimental feature:/);
const findAdvancedEditorToggle = () => screen.queryByText(/Enable (advanced|standard) editor/);

describe('Policy editor page', () => {
  describe('without a policy type', () => {
    setupBeforeEach(async () => {
      mountPolicyEditor({ fullPath: PROJECT_PATH, policy: null, policyType: '' });

      await waitForElement(findTypeSelector);
    });

    it('offers the type selector instead of an editor', () => {
      expect(getText(findHeading())).toBe('New policy');
      expect(findEditor()).toBe(null);
      expect(findAutoDismissBanner()).toBe(null);
      expect(findAdvancedEditorToggle()).toBe(null);
    });

    it.each([
      APPROVAL_POLICY_TYPE,
      SCAN_EXECUTION_POLICY_TYPE,
      PIPELINE_EXECUTION_POLICY_TYPE,
      VULNERABILITY_MANAGEMENT_POLICY_TYPE,
    ])('links the %s card to the editor for that type', (type) => {
      expect(findSelectButton(type).getAttribute('href')).toBe(
        `${TEST_HOST}/${PROJECT_PATH}/-/security/policies/new?type=${type}`,
      );
    });
  });

  describe.each`
    policyType                              | titleSuffix                          | fullPath        | existingPolicy                                                                           | showsBanner
    ${APPROVAL_POLICY_TYPE}                 | ${'merge request approval policy'}   | ${PROJECT_PATH} | ${EXISTING_APPROVAL_POLICY}                                                              | ${false}
    ${SCAN_EXECUTION_POLICY_TYPE}           | ${'scan execution policy'}           | ${PROJECT_PATH} | ${EXISTING_SCAN_EXECUTION_POLICY}                                                        | ${false}
    ${PIPELINE_EXECUTION_POLICY_TYPE}       | ${'pipeline execution policy'}       | ${PROJECT_PATH} | ${withoutCiProject(policyOfType(projectAllPolicyTypes, PIPELINE_EXECUTION_POLICY_TYPE))} | ${false}
    ${VULNERABILITY_MANAGEMENT_POLICY_TYPE} | ${'vulnerability management policy'} | ${PROJECT_PATH} | ${policyOfType(projectAllPolicyTypes, VULNERABILITY_MANAGEMENT_POLICY_TYPE)}             | ${true}
    ${DEPENDENCY_FIREWALL_POLICY_TYPE}      | ${'dependency firewall policy'}      | ${GROUP_PATH}   | ${policyOfType(groupAllPolicyTypes, DEPENDENCY_FIREWALL_POLICY_TYPE)}                    | ${false}
  `('$policyType', ({ policyType, titleSuffix, fullPath, existingPolicy, showsBanner }) => {
    describe('in create mode', () => {
      setupBeforeEach(async () => {
        mountPolicyEditor({ fullPath, policy: null, policyType });

        await waitForElement(findSaveButton);
      });

      it(`titles the page "New ${titleSuffix}" and opens its editor`, () => {
        expect(getText(findHeading())).toBe(`New ${titleSuffix}`);
        expect(getText(findSaveButton())).toBe('Configure with a merge request');
        expect(findTypeSelector()).toBe(null);
        expect(findAdvancedEditorToggle()).not.toBe(null);
      });

      it(`${showsBanner ? 'shows' : 'hides'} the auto-dismiss banner`, () => {
        expect(findAutoDismissBanner() !== null).toBe(showsBanner);
      });
    });

    describe('in edit mode', () => {
      setupBeforeEach(async () => {
        mountPolicyEditor({ fullPath, policy: existingPolicy, policyType });

        await waitForElement(findSaveButton);
      });

      it(`titles the page "Edit ${titleSuffix}" and opens its editor`, () => {
        expect(getText(findHeading())).toBe(`Edit ${titleSuffix}`);
        expect(getText(findSaveButton())).toBe('Update via merge request');
        expect(findTypeSelector()).toBe(null);
      });
    });
  });

  describe.each`
    mode        | policy                            | title
    ${'create'} | ${null}                           | ${'New policy'}
    ${'edit'}   | ${EXISTING_SCAN_EXECUTION_POLICY} | ${'Edit policy'}
  `('with an unknown policy type in $mode mode', ({ policy, title }) => {
    setupBeforeEach(async () => {
      mountPolicyEditor({ fullPath: PROJECT_PATH, policy, policyType: 'unknown_policy' });

      await waitForElement(findTypeSelector);
    });

    it(`titles the page "${title}" and offers the type selector`, () => {
      expect(getText(findHeading())).toBe(title);
      expect(findEditor()).toBe(null);
    });
  });
});
