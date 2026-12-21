import { setQueryVariant } from '@gitlab/frontend-tests/integration';
import { screen, within } from '@testing-library/vue';
import { getText, waitForElement } from '../test_support/dom_helpers';
import { holdPermissionRequests } from '../test_support/harness';
import securityPolicyPermissions from '../fixture_variants/security_policy_permissions';
import { mountPolicyEditor } from '../test_setup';

const PERMISSIONS_ERROR_TEXT =
  "Couldn't check your permissions. Editing is off until your permissions load.";

const findLoader = () => screen.queryByTestId('permissions-loader');
const findPermissionsAlert = () => screen.queryByTestId('permissions-error-alert');
const findSaveButton = () => screen.queryByTestId('save-policy');

// Retries after a server error run on timers, so editor_wrapper_spec.js covers them.
describe('Security policy editor permissions', () => {
  describe('while the permissions load', () => {
    setupBeforeEach(async () => {
      holdPermissionRequests();

      mountPolicyEditor();

      await waitForElement(findLoader);
    });

    it('shows the skeleton instead of the editor', () => {
      expect(findLoader()).not.toBe(null);
      expect(findSaveButton()).toBe(null);
    });
  });

  describe('for a user who can edit policies', () => {
    setupBeforeEach(async () => {
      mountPolicyEditor();

      await waitForElement(findSaveButton);
    });

    it('shows the editor', () => {
      expect(findSaveButton()).not.toBe(null);
      expect(findPermissionsAlert()).toBe(null);
    });
  });

  describe('with a GraphQL error', () => {
    setupBeforeEach(async () => {
      setQueryVariant(securityPolicyPermissions).error();

      mountPolicyEditor({ policy: null });

      await waitForElement(findPermissionsAlert);
    });

    it('shows a warning instead of the editor', () => {
      expect(getText(findPermissionsAlert())).toContain(PERMISSIONS_ERROR_TEXT);
      expect(findSaveButton()).toBe(null);
    });

    it('shows the editor once Retry succeeds', async () => {
      setQueryVariant(securityPolicyPermissions).base();
      within(findPermissionsAlert()).getByRole('button', { name: 'Retry' }).click();

      await waitForElement(findSaveButton);
      expect(findPermissionsAlert()).toBe(null);
    });
  });
});
