import { setQueryVariant } from '@gitlab/frontend-tests/integration';
import { screen, within } from '@testing-library/vue';
import { getText, waitForElement } from '../test_support/dom_helpers';
import { holdPermissionRequests } from '../test_support/harness';
import securityPolicyPermissions from '../fixture_variants/security_policy_permissions';
import { findPolicyRows, mountPoliciesList } from '../test_setup';

const PERMISSIONS_ERROR_TEXT =
  "Couldn't check your permissions. You can view policies, but editing is off until your permissions load.";

const findNewPolicyButton = () => screen.queryByTestId('new-policy-button');
const findEditProjectButton = () => screen.queryByTestId('edit-project-policy-button');
const findPermissionsAlert = () => screen.queryByTestId('permissions-error-alert');
const findActionMenuToggle = () =>
  findPolicyRows()[0]?.querySelector(
    '[data-testid="policy-action-cell"] [data-testid="base-dropdown-toggle"]',
  ) ?? null;

const expectReadOnly = () => {
  expect(findNewPolicyButton()).toBe(null);
  expect(findEditProjectButton()).toBe(null);
  // GlDisclosureDropdown disables its toggle with `aria-disabled`, not `disabled`.
  expect(findActionMenuToggle().getAttribute('aria-disabled')).toBe('true');
};

// Retries after a server error run on timers, so app_spec.js covers them.
describe('Security policies list permissions', () => {
  describe('while the permissions load', () => {
    setupBeforeEach(async () => {
      holdPermissionRequests();

      mountPoliciesList();

      await waitForElement(findActionMenuToggle);
    });

    it('holds back the write actions', () => {
      expectReadOnly();
    });
  });

  describe('for a user who can edit policies', () => {
    setupBeforeEach(async () => {
      mountPoliciesList();

      await waitForElement(findNewPolicyButton);
    });

    it('offers the write actions', () => {
      expect(findEditProjectButton()).not.toBe(null);
      expect(findPermissionsAlert()).toBe(null);
    });
  });

  describe('with a GraphQL error', () => {
    setupBeforeEach(async () => {
      setQueryVariant(securityPolicyPermissions).error();

      mountPoliciesList();

      await waitForElement(findPermissionsAlert);
      await waitForElement(findActionMenuToggle);
    });

    it('shows a warning and keeps the page read-only', () => {
      expect(getText(findPermissionsAlert())).toContain(PERMISSIONS_ERROR_TEXT);
      expectReadOnly();
    });

    it('offers the write actions once Retry succeeds', async () => {
      setQueryVariant(securityPolicyPermissions).base();
      within(findPermissionsAlert()).getByRole('button', { name: 'Retry' }).click();

      await waitForElement(findNewPolicyButton);
      expect(findPermissionsAlert()).toBe(null);
    });
  });
});
