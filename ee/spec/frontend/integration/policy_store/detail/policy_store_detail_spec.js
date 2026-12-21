import { lastRequestVariables } from '@gitlab/frontend-tests/integration';
import { screen, within } from '@testing-library/vue';
import { getText, waitForAssertion, waitForElement } from '../test_support/dom_helpers';
import {
  GROUP_POLICY_ID,
  ORGANIZATION_ID,
  ORGANIZATION_POLICY_ID,
  RECORDED_GROUP_NAME,
  RECORDED_GROUP_PATH,
  mountPolicyStoreDetail,
} from '../test_setup';

const ORGANIZATION_GID = `gid://gitlab/Organizations::Organization/${ORGANIZATION_ID}`;
const EVALUATIONS_UNREADABLE = 'The evaluations of this policy could not be loaded.';

const findPolicyName = () => screen.queryByTestId('policy-name');
const findText = (testId) => getText(screen.queryByTestId(testId));
const findSectionEntries = (testId) =>
  screen
    .queryAllByTestId(`${testId}-entry`)
    .map((entry) => getText(within(entry).getByTestId(`${testId}-entry-label`)));
const findActionButton = (testId) => screen.queryByTestId(testId);

const openActivityTab = async () => {
  const tablist = screen.getByRole('tablist');
  within(tablist).getByRole('tab', { name: 'Activity' }).click();

  await waitForAssertion(() => {
    expect(
      within(tablist).getByRole('tab', { name: 'Activity' }).getAttribute('aria-selected'),
    ).toBe('true');
  });
};

const mountAndWait = async (resource) => {
  mountPolicyStoreDetail(resource);
  await waitForElement(findPolicyName);
};

describe('Policy store detail', () => {
  describe('for an organization policy', () => {
    setupBeforeEach(async () => {
      await mountAndWait({ organizationId: ORGANIZATION_ID, policyId: ORGANIZATION_POLICY_ID });
    });

    it('shows the policy with its badges and catalog sections', () => {
      expect(getText(findPolicyName())).toBe('Require approval for deployments');
      expect(findText('policy-type')).toBe('Deployment requested');
      expect(findText('policy-mode')).toBe('Enforce');
      expect(findText('policy-status')).toBe('Active');
      expect(findSectionEntries('trigger')).toEqual(['Deployment requested']);
      expect(findSectionEntries('rules')).toEqual(['Custom Rule (Rego)']);
      expect(findSectionEntries('actions')).toEqual(['Require approval']);
    });

    it('reads the policy by id from the organization', () => {
      expect(lastRequestVariables('getPolicyStorePolicies')).toEqual({
        id: ORGANIZATION_GID,
        ids: [ORGANIZATION_POLICY_ID],
      });
    });

    it('shows on the Activity tab that the evaluations could not be loaded', async () => {
      await openActivityTab();

      expect(findText('evaluations-unreadable')).toBe(EVALUATIONS_UNREADABLE);
      expect(lastRequestVariables('getPolicyEvaluations')).toEqual({
        id: ORGANIZATION_GID,
        policyId: ORGANIZATION_POLICY_ID,
        first: 20,
      });
    });
  });

  describe("for the group's own policy", () => {
    setupBeforeEach(async () => {
      await mountAndWait({ fullPath: RECORDED_GROUP_PATH, policyId: GROUP_POLICY_ID });
    });

    it('shows the owning group and an enabled edit button', () => {
      expect(getText(findPolicyName())).toBe('Audit new projects');
      expect(findText('policy-source')).toBe(`Owned by ${RECORDED_GROUP_NAME}`);

      const editButton = findActionButton('edit-policy-button');

      expect(editButton.getAttribute('aria-disabled')).toBeNull();
      expect(editButton.getAttribute('href')).toBe(
        `/groups/${RECORDED_GROUP_PATH}/-/security/policy_store/${GROUP_POLICY_ID}/edit`,
      );
    });

    it('reads the policy by id from the group', () => {
      expect(lastRequestVariables('getNamespacePolicyStorePolicies')).toEqual({
        fullPath: RECORDED_GROUP_PATH,
        ids: [GROUP_POLICY_ID],
      });
    });

    it('shows on the Activity tab that the evaluations could not be loaded', async () => {
      await openActivityTab();

      expect(findText('evaluations-unreadable')).toBe(EVALUATIONS_UNREADABLE);
      expect(lastRequestVariables('getNamespacePolicyEvaluations')).toEqual({
        fullPath: RECORDED_GROUP_PATH,
        policyId: GROUP_POLICY_ID,
        first: 20,
      });
    });
  });

  describe('for a policy the group inherits from the organization', () => {
    setupBeforeEach(async () => {
      await mountAndWait({ fullPath: RECORDED_GROUP_PATH, policyId: ORGANIZATION_POLICY_ID });
    });

    it('shows where the policy comes from and disables its actions', () => {
      expect(getText(findPolicyName())).toBe('Require approval for deployments');
      expect(findText('policy-source')).toBe('Inherited from the organization');

      ['edit-policy-button', 'toggle-status-button', 'delete-policy-button'].forEach((testId) => {
        expect(findActionButton(testId).getAttribute('aria-disabled')).toBe('true');
      });
      expect(findActionButton('edit-policy-button').getAttribute('href')).toBeNull();
    });
  });
});
