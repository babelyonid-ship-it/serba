import { lastRequestVariables, setQueryVariant } from '@gitlab/frontend-tests/integration';
import { screen, within } from '@testing-library/vue';
import { parse } from 'yaml';
import {
  APPROVAL_POLICY_TYPE,
  DEPENDENCY_FIREWALL_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import {
  findButtonContainingText,
  getText,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import { setFeatureFlags } from '../test_support/harness';
import updatePolicy from '../fixture_variants/update_policy';
import { GROUP_PATH, mountPolicyEditor } from '../test_setup';

// The `{ id, name }` shape `access_tokens_for_container` emits into `data-access-tokens`.
const ACCESS_TOKENS = [
  { id: 101, name: 'Release bot token' },
  { id: 102, name: 'Dependency update token' },
];
const OFFERED_TOKENS = ACCESS_TOKENS.map(({ name }) => name);
const [, PICKED_TOKEN] = ACCESS_TOKENS;

const tokensDataset = { accessTokens: JSON.stringify(ACCESS_TOKENS) };

const findNameInput = () => screen.queryByTestId('policy-name-text');
const findSaveButton = () => screen.queryByTestId('save-policy');
// The toggle's `aria-controls` names the menu that holds its options.
const findMenu = (toggle) =>
  toggle ? document.getElementById(toggle.getAttribute('aria-controls')) : null;
// The form group's label names the toggle through `aria-labelledby`.
const findTokensToggle = (container, label) =>
  container
    ? within(container).queryByLabelText(label, {
        selector: '[data-testid="base-dropdown-toggle"]',
      })
    : null;
const findTokenOption = (toggle, id) => {
  const menu = findMenu(toggle);
  return menu ? within(menu).queryByTestId(`listbox-item-${id}`) : null;
};
const findOfferedTokens = (toggle) => {
  const menu = findMenu(toggle);
  return menu
    ? within(menu)
        .queryAllByRole('option')
        .map((option) => getText(option))
    : [];
};

describe('Policy editor access token selectors', () => {
  describe('in a merge request approval policy', () => {
    // GlModal portals out of the editor, so it is found from `screen`, and BModal
    // renders nothing while hidden, so the title belongs to the open modal.
    const findModal = () => screen.queryByTestId('modal-title')?.closest('[role="dialog"]') ?? null;
    const findAccessTokenSelectButton = () => {
      const modal = findModal();
      const option = modal
        ? within(modal)
            .queryAllByTestId('exception-type')
            .find(
              (type) =>
                getText(within(type).getByTestId('exception-type-header')) === 'Access Token',
            )
        : null;

      return option ? within(option).queryByRole('button') : null;
    };
    const findTokensToggleInModal = () => findTokensToggle(findModal(), 'Select token exceptions');
    const findAddExceptionsButton = () => {
      const modal = findModal();
      return modal ? within(modal).queryByTestId('save-button') : null;
    };

    setupBeforeEach(async () => {
      // Stubbed to fail so a save stops at the save mutation.
      setQueryVariant(updatePolicy).error();
      mountPolicyEditor({
        policy: null,
        policyType: APPROVAL_POLICY_TYPE,
        dataset: tokensDataset,
      });
      await waitForElement(findNameInput);
    });

    beforeEach(async () => {
      // Exceptions sit in the collapsed Advanced section, so expand it as a user would.
      await waitAndClick(() => screen.queryByTestId('collapse-button'));
      await waitForAssertion(() => {
        expect(findButtonContainingText('Add exception', document.body)).toBeVisible();
      });
      await waitAndClick(() => findButtonContainingText('Add exception', document.body));
      await waitAndClick(findAccessTokenSelectButton);
      await waitAndClick(findTokensToggleInModal);
    });

    it('offers every token from the embedded list in the exceptions modal', async () => {
      await waitForAssertion(() => {
        expect(findOfferedTokens(findTokensToggleInModal())).toEqual(OFFERED_TOKENS);
      });
    });

    it('writes the id of the picked token into the bypass settings', async () => {
      await waitAndClick(() => findTokenOption(findTokensToggleInModal(), PICKED_TOKEN.id));
      await waitAndClick(findAddExceptionsButton);

      findSaveButton().click();

      await waitForAssertion(() => {
        expect(parse(lastRequestVariables('updatePolicy').policyYaml).bypass_settings).toEqual({
          access_tokens: [{ id: PICKED_TOKEN.id }],
        });
      });
    });
  });

  describe('in a dependency firewall policy', () => {
    const findBypassTokensToggle = () => findTokensToggle(document.body, 'Access tokens');

    setupBeforeEach(async () => {
      setFeatureFlags({ dependencyFirewallPackageVersion: false });
      // The controllers gate this type on the group's dependency firewall access.
      mountPolicyEditor({
        fullPath: GROUP_PATH,
        policy: null,
        policyType: DEPENDENCY_FIREWALL_POLICY_TYPE,
        dataset: tokensDataset,
      });
      await waitForElement(findBypassTokensToggle);
    });

    it('offers every token from the embedded list in the bypass settings', async () => {
      await waitAndClick(findBypassTokensToggle);

      await waitForAssertion(() => {
        expect(findOfferedTokens(findBypassTokensToggle())).toEqual(OFFERED_TOKENS);
      });
    });
  });
});
