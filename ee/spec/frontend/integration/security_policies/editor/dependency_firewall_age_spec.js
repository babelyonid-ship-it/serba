import { parse } from 'yaml';
import { lastRequestVariables, setQueryVariant } from '@gitlab/frontend-tests/integration';
import { screen, within } from '@testing-library/vue';
import { DEPENDENCY_FIREWALL_POLICY_TYPE } from 'ee/security_orchestration/components/constants';
import { setFeatureFlags } from '../test_support/harness';
import {
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import updatePolicy from '../fixture_variants/update_policy';
import { GROUP_PATH, mountPolicyEditor } from '../test_setup';

describe('Dependency firewall age ecosystems', () => {
  const findCard = () => screen.queryByTestId('age-card');
  const findRow = (index) => screen.queryAllByTestId('age-override-row')[index];
  const findPicker = (index) =>
    findRow(index) ? within(findRow(index)).queryByTestId('age-override-ecosystem') : null;
  const findToggle = (index) => findPicker(index)?.querySelector('[role="combobox"]');
  const findDays = (index) =>
    findRow(index) ? within(findRow(index)).queryByTestId('age-override-days') : null;
  const findOption = (index, value) =>
    findPicker(index)?.querySelector(`[data-testid="listbox-item-${value}"]`);

  setupBeforeEach(async () => {
    setFeatureFlags({ dependencyFirewallAgeRule: true });
    setQueryVariant(updatePolicy).error();
    mountPolicyEditor({
      fullPath: GROUP_PATH,
      policy: null,
      policyType: DEPENDENCY_FIREWALL_POLICY_TYPE,
    });
    await waitForElement(findCard);
  });

  it('selects, clears, and reselects ecosystems while saving one YAML entry per ecosystem', async () => {
    await waitAndSetValue(() => screen.queryByTestId('policy-name-text'), 'Package age limits');
    within(findCard()).getByRole('checkbox', { name: 'Package age' }).click();
    await waitAndClick(() => screen.queryByTestId('age-add-override'));
    await waitAndSetValue(() => findDays(0), '7');
    await waitAndClick(() => findToggle(0));
    await waitAndClick(() => findOption(0, 'npm'));

    await waitForAssertion(() => {
      expect(findOption(0, 'maven').getAttribute('aria-selected')).toBe('true');
      expect(findOption(0, 'npm').getAttribute('aria-selected')).toBe('true');
      expect(findToggle(0).textContent).toContain('Maven, npm');
    });

    await waitAndClick(() => screen.queryByTestId('age-add-override'));
    await waitAndSetValue(() => findDays(1), '14');
    await waitAndClick(() => findToggle(1));
    expect(findOption(1, 'maven')).toBe(null);
    expect(findOption(1, 'npm')).toBe(null);

    await waitAndClick(() => findToggle(0));
    await waitAndClick(() => findPicker(0)?.querySelector('[data-testid="listbox-reset-button"]'));
    await waitForAssertion(() => {
      expect(findToggle(0).textContent).toContain('Select ecosystems');
      expect(findDays(0).value).toBe('7');
      expect(document.activeElement).toBe(findToggle(0));
    });
    expect(findOption(1, 'maven')).not.toBe(null);

    await waitAndClick(() => findOption(0, 'gem'));
    await waitAndClick(() => findOption(0, 'cargo'));
    await waitAndClick(() => screen.queryByTestId('save-policy'));
    await waitForElement(() => screen.queryByTestId('error-alert'));

    expect(parse(lastRequestVariables('updatePolicy').policyYaml).rules).toEqual([
      {
        type: 'age',
        denied: [
          { newer_than: 3 },
          { newer_than: 7, purl_type: 'gem' },
          { newer_than: 7, purl_type: 'cargo' },
          { newer_than: 14, purl_type: 'pypi' },
        ],
      },
    ]);
  });

  it('preserves focus and separate rows with equal limits through form updates', async () => {
    await waitAndSetValue(() => screen.queryByTestId('policy-name-text'), 'Equal age limits');
    within(findCard()).getByRole('checkbox', { name: 'Package age' }).click();
    await waitAndClick(() => screen.queryByTestId('age-add-override'));
    await waitAndSetValue(() => findDays(0), '7');
    await waitAndClick(() => screen.queryByTestId('age-add-override'));

    const firstInput = findDays(0);
    const secondInput = findDays(1);
    await waitForAssertion(() => {
      expect(document.activeElement).toBe(secondInput);
    });

    await waitAndSetValue(() => findDays(1), '7');
    await waitAndSetValue(() => screen.queryByTestId('age-days-input'), '5');

    await waitForAssertion(() => {
      expect(findDays(0)).toBe(firstInput);
      expect(findDays(1)).toBe(secondInput);
      expect(findDays(1).value).toBe('7');
      expect(findToggle(0).textContent).toContain('Maven');
      expect(findToggle(1).textContent).toContain('npm');
    });

    await waitAndClick(() => within(findRow(0)).queryByRole('button', { name: 'Remove Maven' }));

    await waitForAssertion(() => {
      expect(findDays(0)).toBe(secondInput);
      expect(document.activeElement).toBe(screen.queryByTestId('age-add-override'));
    });

    await waitAndSetValue(() => screen.queryByTestId('age-days-input'), '');
    await waitAndClick(() => screen.queryByTestId('save-policy'));
    await waitForElement(() => screen.queryByTestId('error-alert'));

    expect(parse(lastRequestVariables('updatePolicy').policyYaml).rules).toEqual([
      {
        type: 'age',
        denied: [{ newer_than: 7, purl_type: 'npm' }],
      },
    ]);
  });
});
