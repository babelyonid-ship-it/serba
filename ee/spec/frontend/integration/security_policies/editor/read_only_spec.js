import { lastRequestVariables, setQueryVariant } from '@gitlab/frontend-tests/integration';
import { screen } from '@testing-library/vue';
import { waitForElement } from '../test_support/dom_helpers';
import securityPolicyPermissions from '../fixture_variants/security_policy_permissions';
import { GROUP_PATH, PROJECT_PATH, mountPolicyEditor } from '../test_setup';

const EMPTY_STATE_TEXT = 'Scan execution policies can only be created by project owners.';

const findEmptyState = () => screen.queryByText(EMPTY_STATE_TEXT);
const findSaveButton = () => screen.queryByTestId('save-policy');

describe('Security policy editor for a user who cannot edit policies', () => {
  describe.each([PROJECT_PATH, GROUP_PATH])('at %s', (fullPath) => {
    setupBeforeEach(async () => {
      setQueryVariant(securityPolicyPermissions).readOnly();

      mountPolicyEditor({ fullPath, policy: null });

      await waitForElement(findEmptyState);
    });

    it('shows the empty state instead of the editor', () => {
      expect(lastRequestVariables('securityPolicyPermissions')).toEqual({ fullPath });
      expect(findEmptyState()).not.toBe(null);
      expect(findSaveButton()).toBe(null);
    });
  });
});
