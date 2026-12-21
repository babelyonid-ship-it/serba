import { lastRequestVariables, setQueryVariant } from '@gitlab/frontend-tests/integration';
import { screen, within } from '@testing-library/vue';
import { parse } from 'yaml';
import {
  APPROVAL_POLICY_TYPE,
  DEPENDENCY_FIREWALL_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import {
  findButtonByLabel,
  findButtonContainingText,
  getText,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import { setFeatureFlags } from '../test_support/harness';
import updatePolicy from '../fixture_variants/update_policy';
import { GROUP_PATH, mountPolicyEditor } from '../test_setup';

// The shape `Gitlab::SPDX::Catalogue.latest_active_license_names` emits into
// `data-software-licenses`.
const LICENSE_NAMES = ['Apache License 2.0', 'GNU General Public License v3.0 only', 'MIT License'];
const PICKED_LICENSE = 'MIT License';

const findNameInput = () => screen.queryByTestId('policy-name-text');
const findSaveButton = () => screen.queryByTestId('save-policy');
// The toggle's `aria-controls` names the menu that holds its options.
const findMenu = (toggle) =>
  toggle ? document.getElementById(toggle.getAttribute('aria-controls')) : null;
const findOption = (toggle, value) => {
  const menu = findMenu(toggle);
  return menu ? within(menu).queryByTestId(`listbox-item-${value}`) : null;
};
const findOptionTexts = (toggle) => {
  const menu = findMenu(toggle);
  return menu
    ? within(menu)
        .queryAllByRole('option')
        .map((option) => getText(option))
    : [];
};

const licensesDataset = { softwareLicenses: JSON.stringify(LICENSE_NAMES) };

describe('Policy editor software license selectors', () => {
  describe('in a merge request approval policy with a license scanning rule', () => {
    const findRule = () => screen.queryByTestId('rule-0');
    // `scan_type_select.vue` gives its listbox an id and no test id.
    const findScanTypeToggle = () => {
      const select = document.getElementById('scanType');
      return select ? within(select).queryByTestId('base-dropdown-toggle') : null;
    };
    // The allowlist and the license type filter share this label, and only one shows at a time.
    // `section_layout.vue` gives its root no test id, so the section is found by its class.
    const findRemoveAllowlist = () => {
      const rule = findRule();
      const section = rule
        ? within(rule).queryByText('License is:')?.closest('.security-policies-bg-subtle')
        : null;
      return section ? findButtonByLabel('Remove', section) : null;
    };
    const findAddCriteriaToggle = () => {
      const rule = findRule();
      return rule ? findButtonContainingText('Add new criteria', rule) : null;
    };
    // Disabled while the allowlist is still there, and a click on it is then dropped.
    const findLicenseTypeCriteria = () => {
      const menu = findMenu(findAddCriteriaToggle());
      const item = menu ? within(menu).queryByRole('button', { name: 'License type' }) : null;
      return item?.disabled ? null : item;
    };
    const findLicenseTypeToggle = () => {
      const select = screen.queryByTestId('license-type-select');
      return select ? within(select).queryByTestId('base-dropdown-toggle') : null;
    };

    setupBeforeEach(async () => {
      // Stubbed to fail so a save stops at the save mutation.
      setQueryVariant(updatePolicy).error();
      mountPolicyEditor({
        policy: null,
        policyType: APPROVAL_POLICY_TYPE,
        dataset: licensesDataset,
      });
      await waitForElement(findNameInput);
    });

    beforeEach(async () => {
      await waitAndClick(findScanTypeToggle);
      await waitAndClick(() => findOption(findScanTypeToggle(), 'license_finding'));
      // A license rule starts with an allowlist, which excludes the license type filter.
      await waitAndClick(findRemoveAllowlist);
      await waitAndClick(findAddCriteriaToggle);
      // The criteria menu drops a pick made before it has opened.
      await waitForAssertion(() => {
        expect(findAddCriteriaToggle().getAttribute('aria-expanded')).toBe('true');
      });
      await waitAndClick(findLicenseTypeCriteria);
      await waitAndClick(findLicenseTypeToggle);
    });

    it('offers every license from the embedded list, and Unknown', async () => {
      await waitForAssertion(() => {
        expect(findOptionTexts(findLicenseTypeToggle())).toEqual([...LICENSE_NAMES, 'Unknown']);
      });
    });

    it('writes the picked license name into the rule', async () => {
      await waitAndClick(() => findOption(findLicenseTypeToggle(), PICKED_LICENSE));

      findSaveButton().click();

      await waitForAssertion(() => {
        expect(
          parse(lastRequestVariables('updatePolicy').policyYaml).rules[0].license_types,
        ).toEqual([PICKED_LICENSE]);
      });
    });
  });

  describe('in a dependency firewall policy with the licenses rule enabled', () => {
    const findLicensesCheckbox = () =>
      screen.queryByLabelText('Licenses', { selector: 'input[type="checkbox"]' });
    const findLicensesToggle = () =>
      screen.queryByLabelText('Block packages declaring', {
        selector: '[data-testid="base-dropdown-toggle"]',
      });

    setupBeforeEach(async () => {
      setFeatureFlags({ dependencyFirewallPackageVersion: false });
      // The controllers gate this type on the group's dependency firewall access.
      mountPolicyEditor({
        fullPath: GROUP_PATH,
        policy: null,
        policyType: DEPENDENCY_FIREWALL_POLICY_TYPE,
        dataset: licensesDataset,
      });
      await waitForElement(findLicensesCheckbox);
    });

    it('offers every license from the embedded list', async () => {
      await waitAndClick(findLicensesCheckbox);
      await waitAndClick(findLicensesToggle);

      await waitForAssertion(() => {
        expect(findOptionTexts(findLicensesToggle())).toEqual(LICENSE_NAMES);
      });
    });
  });
});
