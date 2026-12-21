import { lastRequestVariables, setQueryVariant } from '@gitlab/frontend-tests/integration';
import groupPoliciesFixture from 'test_fixtures/graphql/policy_store/integration/get_namespace_policy_store_policies.query.graphql.json';
import { getText, waitForElement } from '../test_support/dom_helpers';
import getNamespacePolicyEvaluationsCount from '../fixture_variants/get_namespace_policy_evaluations_count';
import getNamespacePolicyStorePolicies from '../fixture_variants/get_namespace_policy_store_policies';
import getPolicyEvaluationsCount from '../fixture_variants/get_policy_evaluations_count';
import getPolicyStoreNamespacePermissions from '../fixture_variants/get_policy_store_namespace_permissions';
import getPolicyStorePolicies from '../fixture_variants/get_policy_store_policies';
import {
  GROUP_PATH,
  ORGANIZATION_ID,
  PROJECT_PATH,
  expectListToShow,
  mountPolicyStoreList,
} from '../test_setup';

// The project sits beside the subgroup, so it lists neither the subgroup nor its policy.
const PROJECT_POLICY_NAMES = ['Require approval for deployments', 'Audit new projects'];
const POLICY_NAMES = [...PROJECT_POLICY_NAMES, 'Audit new subgroup projects'];
const GROUP_LIST_PATH = `/groups/${GROUP_PATH}/-/security/policy_store`;

const findNameCells = () => [...document.querySelectorAll('tbody tr td:first-child')];
const findCreateLinks = (container = document) =>
  [...container.querySelectorAll('a')].filter((link) => getText(link) === 'Create new policy');
const findEmptyState = () => document.querySelector('[data-testid="policies-empty-state"]');
const findErrorAlert = () => document.querySelector('[data-testid="policies-error"]');

describe('Policy store list for a group', () => {
  it("lists the group's own, its subgroups' and the organization's policies", async () => {
    mountPolicyStoreList({ fullPath: GROUP_PATH });

    await expectListToShow(POLICY_NAMES);

    expect(lastRequestVariables('getNamespacePolicyStorePolicies')).toMatchObject({
      fullPath: GROUP_PATH,
    });
  });

  it('links each policy name to its detail page and offers to create a policy', async () => {
    mountPolicyStoreList({ fullPath: GROUP_PATH });

    await expectListToShow(POLICY_NAMES);

    const policyIds = groupPoliciesFixture.data.namespace.policyStore.policies.nodes.map(
      ({ id }) => id,
    );

    expect(findNameCells().map((cell) => cell.querySelector('a')?.getAttribute('href'))).toEqual(
      policyIds.map((id) => `${GROUP_LIST_PATH}/${id}`),
    );
    expect(findCreateLinks()).toHaveLength(1);
  });

  describe('when the group has no policies', () => {
    beforeEach(() => {
      setQueryVariant(getNamespacePolicyStorePolicies).empty();
    });

    it('shows the empty state with a create button', async () => {
      mountPolicyStoreList({ fullPath: GROUP_PATH });

      const emptyState = await waitForElement(findEmptyState);

      expect(getText(emptyState)).toContain('No policies found');
      expect(getText(emptyState)).toContain(
        'Create a policy to enforce rules for deployments across your organization.',
      );
      expect(findCreateLinks(emptyState)).toHaveLength(1);
    });
  });

  describe('for a user who cannot create policies', () => {
    setupBeforeEach(async () => {
      setQueryVariant(getPolicyStoreNamespacePermissions).cannotCreate();
      mountPolicyStoreList({ fullPath: GROUP_PATH });
      await expectListToShow(POLICY_NAMES);
    });

    it('lists the policies without offering to create one', () => {
      expect(findNameCells()).toHaveLength(POLICY_NAMES.length);
      expect(findCreateLinks()).toHaveLength(0);
    });
  });
});

describe('Policy store list for an organization', () => {
  it("lists the organization's policies", async () => {
    mountPolicyStoreList({ organizationId: ORGANIZATION_ID });

    await expectListToShow(POLICY_NAMES);

    expect(lastRequestVariables('getPolicyStorePolicies')).toMatchObject({
      id: `gid://gitlab/Organizations::Organization/${ORGANIZATION_ID}`,
    });
  });
});

describe('Policy store list for a project', () => {
  it('lists the policies that apply to the project as plain text, with no create button', async () => {
    mountPolicyStoreList({ fullPath: PROJECT_PATH });

    await expectListToShow(PROJECT_POLICY_NAMES);

    expect(lastRequestVariables('getNamespacePolicyStorePolicies')).toMatchObject({
      fullPath: PROJECT_PATH,
    });
    expect(findNameCells().map((cell) => cell.querySelector('a'))).toEqual([null, null]);
    expect(findCreateLinks()).toHaveLength(0);
  });

  describe('when no policy applies to the project', () => {
    beforeEach(() => {
      setQueryVariant(getNamespacePolicyStorePolicies).empty();
    });

    it('points at the parent group or organization instead of offering to create one', async () => {
      mountPolicyStoreList({ fullPath: PROJECT_PATH });

      const emptyState = await waitForElement(findEmptyState);

      expect(getText(emptyState)).toContain('No policies found');
      expect(getText(emptyState)).toContain(
        'Policies that apply here are created in the parent group or organization.',
      );
      expect(findCreateLinks()).toHaveLength(0);
    });
  });
});

// The API denies a whole page together, so every read the page sends gets the denied recording.
describe.each`
  level                | resource                               | deniedReads
  ${'a group'}         | ${{ fullPath: GROUP_PATH }}            | ${[getNamespacePolicyStorePolicies, getNamespacePolicyEvaluationsCount]}
  ${'an organization'} | ${{ organizationId: ORGANIZATION_ID }} | ${[getPolicyStorePolicies, getPolicyEvaluationsCount]}
  ${'a project'}       | ${{ fullPath: PROJECT_PATH }}          | ${[getNamespacePolicyStorePolicies]}
`('Policy store list for $level the user cannot read', ({ resource, deniedReads }) => {
  beforeEach(() => {
    deniedReads.forEach((variants) => setQueryVariant(variants).denied());
  });

  it('explains the missing permission without a retry or any policy', async () => {
    mountPolicyStoreList(resource);

    const alert = await waitForElement(findErrorAlert);

    expect(getText(alert)).toBe('You do not have permission to view the policies.');
    expect(alert.querySelector('button')).toBe(null);
    expect(findNameCells()).toHaveLength(0);
  });
});
