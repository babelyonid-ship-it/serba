import {
  capturedRequests,
  lastRequestVariables,
  snapshotRequests,
} from '@gitlab/frontend-tests/integration';
import { within } from '@testing-library/vue';
import { setFeatureFlags, simulatePageReload } from '../test_support/harness';
import {
  getText,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import { GROUP_PATH, PROJECT_PATH, expectListToShow, mountPoliciesList } from '../test_setup';

const SCAN_EXECUTION_ROW = 'Run DAST in every pipeline';
const DISABLED_SCAN_EXECUTION_ROW = 'Disabled DAST policy';
const APPROVAL_ROW =
  'critical vulnerability CS approvals Malware blocking is available but turned off. This merge request approval policy can block known malware — enable it when editing the policy.';

// The three rows share an `updatedAt`, so the default sort keeps the app's type grouping.
const DEFAULT_ORDER = [SCAN_EXECUTION_ROW, DISABLED_SCAN_EXECUTION_ROW, APPROVAL_ROW];
const NAME_ASCENDING = [APPROVAL_ROW, DISABLED_SCAN_EXECUTION_ROW, SCAN_EXECUTION_ROW];

const findTable = () => document.querySelector('[data-testid="policies-list"]');

const findNameHeader = () =>
  [...(findTable()?.querySelectorAll('thead th') ?? [])].find((th) =>
    getText(th).startsWith('Name'),
  ) ?? null;

const findFilter = (testId) => document.querySelector(`[data-testid="${testId}"]`);

const findFilterToggle = (testId) =>
  findFilter(testId)?.querySelector('[data-testid="base-dropdown-toggle"]') ?? null;

const findFilterOption = (testId, name) => {
  const filter = findFilter(testId);

  return filter ? within(filter).queryByRole('option', { name }) : null;
};

const selectFilterOption = async (testId, name) => {
  const toggle = await waitForElement(() => findFilterToggle(testId));

  toggle.click();
  await waitForAssertion(() => expect(toggle.getAttribute('aria-expanded')).toBe('true'));
  await waitAndClick(() => findFilterOption(testId, name));
};

const selectType = (name) => selectFilterOption('policy-type-filter', name);
const selectSource = (name) => selectFilterOption('policy-source-filter', name);

const expectFilterToggles = ({ type, source }) =>
  waitForAssertion(() => {
    expect(getText(findFilterToggle('policy-type-filter'))).toBe(type);
    expect(getText(findFilterToggle('policy-source-filter'))).toBe(source);
  });

const searchParams = () => new URLSearchParams(window.location.search);

const firstRequestVariablesSince = async (operation, baseline) => {
  const index = baseline[operation] ?? 0;

  await waitForAssertion(() => expect(capturedRequests[operation]?.length).toBeGreaterThan(index));

  return capturedRequests[operation][index].variables;
};

const reloadAtWrittenUrl = (fullPath) => {
  const queryString = window.location.search;

  return simulatePageReload(() => {
    const baseline = snapshotRequests();
    mountPoliciesList({ fullPath, queryString });

    return baseline;
  });
};

describe.each`
  fullPath        | namespace    | operation
  ${PROJECT_PATH} | ${'project'} | ${'projectSecurityPolicies'}
  ${GROUP_PATH}   | ${'group'}   | ${'securityPolicies'}
`('Security policies list state for a $namespace', ({ fullPath, operation }) => {
  describe('sorting by a column header', () => {
    setupBeforeEach(async () => {
      mountPoliciesList({ fullPath });
      await expectListToShow(DEFAULT_ORDER);
    });

    it('orders rows by name, reversing on a second click', async () => {
      findNameHeader().click();

      await expectListToShow(NAME_ASCENDING);
      expect(findNameHeader().getAttribute('aria-sort')).toBe('ascending');

      findNameHeader().click();

      await expectListToShow([...NAME_ASCENDING].reverse());
      expect(findNameHeader().getAttribute('aria-sort')).toBe('descending');
    });
  });

  describe('type and source filters', () => {
    setupBeforeEach(async () => {
      mountPoliciesList({ fullPath });
      await expectListToShow(DEFAULT_ORDER);
    });

    it('filters by type, writing it to the URL and the list request', async () => {
      await selectType('Merge request approval');

      await expectListToShow([APPROVAL_ROW]);
      expect(searchParams().get('type')).toBe('APPROVAL');
      await waitForAssertion(() =>
        expect(lastRequestVariables(operation)).toMatchObject({
          fullPath,
          type: 'APPROVAL_POLICY',
        }),
      );
    });

    it('filters by source, writing it to the URL and the list request', async () => {
      await selectSource('Direct');

      await waitForAssertion(() => expect(searchParams().get('source')).toBe('DIRECT'));
      await waitForAssertion(() =>
        expect(lastRequestVariables(operation)).toMatchObject({
          fullPath,
          relationship: 'DIRECT',
        }),
      );
    });

    it('drops the type from the URL and the next request on choosing "All types" again', async () => {
      await selectType('Merge request approval');
      await selectSource('Direct');
      await waitForAssertion(() =>
        expect(lastRequestVariables(operation)).toMatchObject({
          type: 'APPROVAL_POLICY',
          relationship: 'DIRECT',
        }),
      );

      const baseline = snapshotRequests();
      await selectType('All types');

      await expectListToShow(DEFAULT_ORDER);
      expect(searchParams().has('type')).toBe(false);
      expect(searchParams().get('source')).toBe('DIRECT');

      const variables = await firstRequestVariablesSince(operation, baseline);
      expect(variables).toMatchObject({ fullPath, relationship: 'DIRECT' });
      expect(variables).not.toHaveProperty('type');
    });
  });

  describe('reloading at the URL the list wrote', () => {
    setupBeforeEach(async () => {
      mountPoliciesList({ fullPath });
      await expectListToShow(DEFAULT_ORDER);
    });

    it('restores both filters and requests them first', async () => {
      await selectType('Merge request approval');
      await selectSource('Direct');
      await expectListToShow([APPROVAL_ROW]);

      const baseline = await reloadAtWrittenUrl(fullPath);

      await expectFilterToggles({ type: 'Merge request approval', source: 'Direct' });
      expect(await firstRequestVariablesSince(operation, baseline)).toMatchObject({
        fullPath,
        type: 'APPROVAL_POLICY',
        relationship: 'DIRECT',
      });
      await expectListToShow([APPROVAL_ROW]);
    });

    it('does not keep the sort', async () => {
      findNameHeader().click();
      await expectListToShow(NAME_ASCENDING);

      await reloadAtWrittenUrl(fullPath);

      await expectListToShow(DEFAULT_ORDER);
      expect(findNameHeader().getAttribute('aria-sort')).toBe('none');
    });
  });

  describe('mounting at the old `scan_result` bookmark', () => {
    setupBeforeEach(async () => {
      mountPoliciesList({ fullPath, queryString: '?type=scan_result' });
      await expectListToShow([APPROVAL_ROW]);
    });

    it('maps it to "Merge request approval"', async () => {
      await expectFilterToggles({ type: 'Merge request approval', source: 'All sources' });
      await expectListToShow([APPROVAL_ROW]);
      expect(lastRequestVariables(operation)).toMatchObject({ type: 'APPROVAL_POLICY' });
    });
  });

  describe('mounting at a type the filter does not offer', () => {
    setupBeforeEach(async () => {
      mountPoliciesList({ fullPath, queryString: '?type=not_a_policy_type' });
      await expectListToShow(DEFAULT_ORDER);
    });

    it('falls back to "All types" and sends no type', async () => {
      await expectFilterToggles({ type: 'All types', source: 'All sources' });
      await expectListToShow(DEFAULT_ORDER);
      expect(lastRequestVariables(operation)).not.toHaveProperty('type');
    });
  });

  describe('mounting at the dependency firewall type with the feature flag off', () => {
    setupBeforeEach(async () => {
      setFeatureFlags({ dependencyFirewallAccess: false });
      mountPoliciesList({ fullPath, queryString: '?type=dependency_firewall' });
      await expectListToShow(DEFAULT_ORDER);
    });

    it('falls back to "All types" and sends no type', async () => {
      await expectFilterToggles({ type: 'All types', source: 'All sources' });
      expect(lastRequestVariables(operation)).not.toHaveProperty('type');
    });
  });
});
