import { lastRequestVariables, setQueryVariant } from '@gitlab/frontend-tests/integration';
import { screen } from '@testing-library/vue';
import { waitForElement } from '../test_support/dom_helpers';
import { waitForMockedResponse } from '../test_support/harness';
import securityPolicyPermissions from '../fixture_variants/security_policy_permissions';
import { GROUP_PATH, PROJECT_PATH, findPolicyRows, mountPoliciesList } from '../test_setup';

const findNewPolicyButton = () => screen.queryByTestId('new-policy-button');
const findEditProjectButton = () => screen.queryByTestId('edit-project-policy-button');
const findViewProjectButton = () => screen.queryByTestId('view-project-policy-button');
const findActionMenuToggles = () =>
  findPolicyRows().map((row) =>
    row.querySelector('[data-testid="policy-action-cell"] [data-testid="base-dropdown-toggle"]'),
  );

describe('Security policies list for a user who cannot edit policies', () => {
  describe.each([PROJECT_PATH, GROUP_PATH])('at %s', (fullPath) => {
    setupBeforeEach(async () => {
      setQueryVariant(securityPolicyPermissions).readOnly();
      const permissionsAnswered = waitForMockedResponse('securityPolicyPermissions');

      mountPoliciesList({ fullPath });

      await permissionsAnswered;
      await waitForElement(() => findPolicyRows()[0] ?? null);
      expect(lastRequestVariables('securityPolicyPermissions')).toEqual({ fullPath });
    });

    it('offers no write actions', () => {
      expect(findNewPolicyButton()).toBe(null);
      expect(findEditProjectButton()).toBe(null);
      expect(findViewProjectButton()).not.toBe(null);
      // GlDisclosureDropdown disables its toggle with `aria-disabled`, not `disabled`.
      expect(
        findActionMenuToggles().map((toggle) => toggle?.getAttribute('aria-disabled')),
      ).toEqual(findPolicyRows().map(() => 'true'));
    });
  });
});
