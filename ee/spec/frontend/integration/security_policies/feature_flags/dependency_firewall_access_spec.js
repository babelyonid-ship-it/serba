import { screen } from '@testing-library/vue';
import { setFeatureFlags } from '../test_support/harness';
import { getText, waitForElement } from '../test_support/dom_helpers';
import {
  expectListToShow,
  mountPoliciesList,
  mountPolicyEditor,
  PROJECT_PATH,
} from '../test_setup';

const findTypeFilterOptions = () =>
  [...document.querySelectorAll('[data-testid="policy-type-filter"] [role="option"]')].map((el) =>
    getText(el),
  );
const findTypeSelector = () => document.querySelector('[data-testid="policy-selection-wizard"]');
const findCardHeading = (name) => screen.queryByRole('heading', { name });

const mountList = async () => {
  mountPoliciesList({ fullPath: PROJECT_PATH });

  await expectListToShow([
    'Run DAST in every pipeline',
    'Disabled DAST policy',
    'critical vulnerability CS approvals Malware blocking is available but turned off. This merge request approval policy can block known malware — enable it when editing the policy.',
  ]);
};

const mountTypeSelector = async () => {
  mountPolicyEditor({ fullPath: PROJECT_PATH, policy: null, policyType: '' });

  await waitForElement(findTypeSelector);
};

describe('dependencyFirewallAccess feature flag', () => {
  describe('when the flag is on', () => {
    beforeEach(() => {
      setFeatureFlags({ dependencyFirewallAccess: true });
    });

    describe('in the list', () => {
      setupBeforeEach(mountList);

      it('offers dependency firewall in the type filter', () => {
        expect(findTypeFilterOptions()).toEqual(
          expect.arrayContaining(['Vulnerability management', 'Dependency firewall']),
        );
      });
    });

    describe('in the new-policy type selector', () => {
      setupBeforeEach(mountTypeSelector);

      it('shows the dependency firewall card', () => {
        expect(findCardHeading('Vulnerability management policy')).not.toBe(null);
        expect(findCardHeading('Dependency firewall policy')).not.toBe(null);
      });
    });
  });

  describe('when the flag is off', () => {
    beforeEach(() => {
      setFeatureFlags({ dependencyFirewallAccess: false });
    });

    describe('in the list', () => {
      setupBeforeEach(mountList);

      it('leaves dependency firewall out of the type filter', () => {
        expect(findTypeFilterOptions()).toContain('Vulnerability management');
        expect(findTypeFilterOptions()).not.toContain('Dependency firewall');
      });
    });

    describe('in the new-policy type selector', () => {
      setupBeforeEach(mountTypeSelector);

      it('leaves out the dependency firewall card', () => {
        expect(findCardHeading('Vulnerability management policy')).not.toBe(null);
        expect(findCardHeading('Dependency firewall policy')).toBe(null);
      });
    });
  });
});
