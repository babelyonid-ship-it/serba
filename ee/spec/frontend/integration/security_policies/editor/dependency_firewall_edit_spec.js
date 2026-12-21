import { parse } from 'yaml';
import { lastRequestVariables, snapshotRequests } from '@gitlab/frontend-tests/integration';
import dependencyFirewallPolicies from 'test_fixtures/graphql/security_policies/integration/dependency_firewall/group_security_policies.query.graphql.json';
import { DEPENDENCY_FIREWALL_POLICY_TYPE } from 'ee/security_orchestration/components/constants';
import { ignoreConsoleMessages } from '../test_support/harness';
import {
  getText,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import { GROUP_PATH, mountPolicyEditor } from '../test_setup';

// The generator's `dfw_policy_name`.
const POLICY_NAME = 'Deny malicious packages';
const NEW_POLICY_NAME = 'Renamed dependency firewall policy';

// Same shape as `policyFromFixture` in test_setup.js, over the subdirectory fixture that
// loadFixturesMap does not serve, so the shared list fixtures stay as they are.
const policyFromFixture = (name) => {
  const node = dependencyFirewallPolicies.data.namespace.securityPolicies.nodes.find(
    (policy) => policy.name === name,
  );

  if (!node) {
    throw new Error(
      `No policy named "${name}" in the dependency_firewall/group_security_policies fixture. Regenerate it from ee/spec/frontend/fixtures/security_policies_integration.rb, whose policy names this spec depends on.`,
    );
  }

  return parse(node.yaml);
};

const EXISTING_POLICY = policyFromFixture(POLICY_NAME);

// Spelled out rather than derived from the fixture, so a change the editor makes on the way
// back out shows up as a diff here.
const RENAMED_POLICY_YAML = `name: ${NEW_POLICY_NAME}
description: This policy manages dependency firewall rules
enabled: true
policy_scope: {}
rules:
  - type: malicious
    denied:
      - is_malicious: true
enforcement_type: enforced
bypass_settings: {}
fallback_behavior: {}
type: dependency_firewall_policy
`;

const findSaveButton = () => document.querySelector('[data-testid="save-policy"]');
const findErrorAlert = () => document.querySelector('[data-testid="error-alert"]');
const findNameInput = () => document.querySelector('[data-testid="policy-name-text"]');
// Only the rule cards put a checkbox in their header.
const findCheckedRuleCardLabels = () =>
  [...document.querySelectorAll('.gl-card-header .custom-checkbox')]
    .filter((card) => card.querySelector('input').checked)
    .map((card) => getText(card));

describe('Editing a dependency firewall policy', () => {
  const fullPath = GROUP_PATH;

  // A successful save redirects; jsdom refuses and logs it.
  ignoreConsoleMessages([/Not implemented: navigation/]);

  beforeEach(() => {
    mountPolicyEditor({
      fullPath,
      policy: EXISTING_POLICY,
      policyType: DEPENDENCY_FIREWALL_POLICY_TYPE,
    });
  });

  it('shows the policy it was opened on', async () => {
    const saveButton = await waitForElement(findSaveButton);

    expect(getText(saveButton)).toBe('Update via merge request');
    expect(findNameInput().value).toBe(POLICY_NAME);
    expect(findCheckedRuleCardLabels()).toEqual(['Malicious packages']);
  });

  it('replaces the policy under its original name', async () => {
    await waitForElement(findSaveButton);
    await waitAndSetValue(findNameInput, NEW_POLICY_NAME);

    findSaveButton().click();

    await waitForAssertion(() => {
      expect(snapshotRequests().createMergeRequest).toBe(1);
    });

    expect(lastRequestVariables('updatePolicy')).toEqual({
      mode: 'REPLACE',
      name: POLICY_NAME,
      fullPath,
      policyYaml: RENAMED_POLICY_YAML,
    });
    expect(findErrorAlert()).toBe(null);
  });
});
