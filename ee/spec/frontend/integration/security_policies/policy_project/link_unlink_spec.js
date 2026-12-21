import {
  expectGraphQLCalls,
  lastRequestVariables,
  setQueryVariant,
  snapshotRequests,
} from '@gitlab/frontend-tests/integration';
import { screen } from '@testing-library/vue';
import projectSuggestions from 'test_fixtures/graphql/security_policies/integration/project_suggestions.query.graphql.json';
import groupSuggestions from 'test_fixtures/graphql/security_policies/integration/group_suggestions.query.graphql.json';
import {
  findButtonContainingText,
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
  whenEnabled,
} from '../test_support/dom_helpers';
import linkSecurityPolicyProject from '../fixture_variants/link_security_policy_project';
import securityPolicyProjectUnassign from '../fixture_variants/security_policy_project_unassign';
import { SYNTHETIC_SAVE_ERROR } from '../test_constants';
import { GROUP_PATH, PROJECT_PATH, findPolicyRows, mountPoliciesList } from '../test_setup';

const LINKED_MESSAGE = 'Security policy project was linked successfully';
const UNLINKED_MESSAGE = 'Security policy project will be unlinked soon';
const UNLINK_WARNING =
  'Unlinking a security policy project will stop enforcing all policies from the linked project on this namespace.';

const findEditProjectButton = () => screen.queryByTestId('edit-project-policy-button');
const findHeaderAlert = () => screen.queryByTestId('error-alert');
// GlModal portals out of the list, so everything inside it is queried from the document.
const findModal = () => document.getElementById('scan-new-policy');
const findShownModal = () => (findModal()?.classList.contains('show') ? findModal() : null);
const findProjectToggle = () =>
  findShownModal()?.querySelector('[data-testid="base-dropdown-toggle"]') ?? null;
const findSearchInput = () => screen.queryByTestId('listbox-search-input');
const findSuggestion = (id) => screen.queryByTestId(`listbox-item-${id}`);
const findUnlinkButton = () => screen.queryByTestId('unlink-button');
const findSaveButton = () => {
  const modal = findShownModal();
  const button = modal ? findButtonContainingText('Save', modal) : null;
  return button?.disabled ? null : button;
};

const openModal = async () => {
  await waitAndClick(whenEnabled(findEditProjectButton));
  await waitForElement(findShownModal);
};

const pickSuggestion = async (suggestion) => {
  await waitAndClick(findProjectToggle);
  // The selector skips the query below three characters, so search for the whole name.
  await waitAndSetValue(findSearchInput, suggestion.name);
  await waitAndClick(() => findSuggestion(suggestion.id));
};

const expectListRefetched = (baseline, operation) => {
  expectGraphQLCalls(baseline, { expect: [operation], forbid: [] });
  expect(snapshotRequests()[operation]).toBe(baseline[operation] + 1);
};

describe.each`
  fullPath        | namespace    | listOperation                | suggestionsOperation    | suggestions
  ${PROJECT_PATH} | ${'project'} | ${'projectSecurityPolicies'} | ${'projectSuggestions'} | ${projectSuggestions.data.project}
  ${GROUP_PATH}   | ${'group'}   | ${'securityPolicies'}        | ${'groupSuggestions'}   | ${groupSuggestions.data.group}
`(
  'Linking a security policy project to a $namespace',
  ({ fullPath, listOperation, suggestionsOperation, suggestions }) => {
    const [suggestion] = suggestions.securityPolicyProjectSuggestions.nodes;

    setupBeforeEach(async () => {
      mountPoliciesList({ fullPath });

      await waitForAssertion(() => {
        expect(findPolicyRows()).not.toHaveLength(0);
      });
    });

    it('links the picked suggestion and refetches the policy list', async () => {
      await openModal();
      await pickSuggestion(suggestion);

      expect(lastRequestVariables(suggestionsOperation)).toMatchObject({
        fullPath,
        search: suggestion.name,
        onlyLinked: false,
      });

      const baseline = snapshotRequests();

      await waitAndClick(findSaveButton);

      await waitForAssertion(() => {
        expect(getText(findHeaderAlert())).toBe(LINKED_MESSAGE);
      });

      expect(lastRequestVariables('linkSecurityPolicyProject')).toEqual({
        input: { fullPath, securityPolicyProjectId: suggestion.id },
      });

      await waitForAssertion(() => {
        expectListRefetched(baseline, listOperation);
      });
    });

    describe('when the link is rejected', () => {
      beforeEach(() => {
        setQueryVariant(linkSecurityPolicyProject).error();
      });

      it('shows the rejection and stops loading', async () => {
        await openModal();
        await pickSuggestion(suggestion);
        await waitAndClick(findSaveButton);

        await waitForAssertion(() => {
          expect(getText(findHeaderAlert())).toBe(SYNTHETIC_SAVE_ERROR);
        });

        expect(lastRequestVariables('linkSecurityPolicyProject')).toEqual({
          input: { fullPath, securityPolicyProjectId: suggestion.id },
        });
        expect(findEditProjectButton().getAttribute('aria-disabled')).not.toBe('true');
      });
    });
  },
);

describe('Unlinking the security policy project from a project', () => {
  const fullPath = PROJECT_PATH;

  setupBeforeEach(async () => {
    mountPoliciesList({ fullPath });

    await waitForAssertion(() => {
      expect(findPolicyRows()).not.toHaveLength(0);
    });
  });

  // Resolves with the requests made before the save, to count the refetch against.
  const unlinkAndSave = async () => {
    await openModal();
    await waitAndClick(findUnlinkButton);

    await waitForAssertion(() => {
      expect(getText(findModal())).toContain(UNLINK_WARNING);
    });

    const baseline = snapshotRequests();
    await waitAndClick(findSaveButton);

    return baseline;
  };

  it('unassigns the policy project and refetches the policy list', async () => {
    const baseline = await unlinkAndSave();

    await waitForAssertion(() => {
      expect(getText(findHeaderAlert())).toBe(UNLINKED_MESSAGE);
    });

    expect(lastRequestVariables('securityPolicyProjectUnassign')).toEqual({
      input: { fullPath },
    });

    await waitForAssertion(() => {
      expectListRefetched(baseline, 'projectSecurityPolicies');
    });
  });

  describe('when the unlink is rejected', () => {
    beforeEach(() => {
      setQueryVariant(securityPolicyProjectUnassign).error();
    });

    it('shows the rejection and stops loading', async () => {
      await unlinkAndSave();

      await waitForAssertion(() => {
        expect(getText(findHeaderAlert())).toBe(SYNTHETIC_SAVE_ERROR);
      });

      expect(lastRequestVariables('securityPolicyProjectUnassign')).toEqual({
        input: { fullPath },
      });
      expect(findEditProjectButton().getAttribute('aria-disabled')).not.toBe('true');
    });
  });
});
