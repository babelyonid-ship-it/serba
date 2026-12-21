import { lastRequestVariables, setQueryVariant } from '@gitlab/frontend-tests/integration';
import { screen, within } from '@testing-library/vue';
import { parse } from 'yaml';
import {
  PIPELINE_EXECUTION_POLICY_TYPE,
  SCAN_EXECUTION_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import {
  getText,
  waitAndClick,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import updatePolicy from '../fixture_variants/update_policy';
import { mountPolicyEditor } from '../test_setup';

// The shape `TimeZoneHelper#timezone_data(format: :full)` emits into `data-timezones`.
const TIMEZONES = [
  {
    identifier: 'Europe/Berlin',
    name: 'Berlin',
    abbr: 'CET',
    offset: 3600,
    formatted_offset: '+01:00',
  },
  {
    identifier: 'Asia/Tokyo',
    name: 'Tokyo',
    abbr: 'JST',
    offset: 32400,
    formatted_offset: '+09:00',
  },
  {
    identifier: 'America/New_York',
    name: 'Eastern Time (US & Canada)',
    abbr: 'EST',
    offset: -18000,
    formatted_offset: '-05:00',
  },
];

// Spelled out rather than derived with `formatTimezone`, which would be circular.
const OFFERED_TIMEZONES = ['[UTC+1] Berlin', '[UTC+9] Tokyo', '[UTC-5] Eastern Time (US & Canada)'];
const [, TOKYO] = OFFERED_TIMEZONES;

const findNameInput = () => screen.queryByTestId('policy-name-text');
const findSaveButton = () => screen.queryByTestId('save-policy');
const findRules = () => screen.queryByTestId('disabled-rule');
// The toggle's `aria-controls` names the menu that holds its options.
const findMenu = (toggle) =>
  toggle ? document.getElementById(toggle.getAttribute('aria-controls')) : null;
const findOption = (toggle, value) => {
  const menu = findMenu(toggle);
  return menu ? within(menu).queryByTestId(`listbox-item-${value}`) : null;
};
// The timezone dropdown has no test id, and its toggle relabels itself with the pick,
// so it is found through its listbox, which its static header names.
const findTimezoneListbox = () => {
  const rules = findRules();
  return rules ? within(rules).queryByRole('listbox', { name: 'Select timezone' }) : null;
};
const findTimezoneToggle = () => {
  const menuId = findTimezoneListbox()?.closest('[data-testid="base-dropdown-menu"]')?.id;
  return menuId ? findRules().querySelector(`[aria-controls="${menuId}"]`) : null;
};
const findOfferedTimezones = () =>
  within(findTimezoneListbox())
    .queryAllByRole('option')
    .map((option) => getText(option));

const openTimezoneDropdown = async () => {
  await waitAndClick(findTimezoneToggle);

  await waitForAssertion(() => {
    expect(findTimezoneToggle().getAttribute('aria-expanded')).toBe('true');
  });
};

const mountCreatePage = (policyType) =>
  mountPolicyEditor({
    policy: null,
    policyType,
    dataset: { timezones: JSON.stringify(TIMEZONES) },
  });

describe('Policy editor timezone selectors', () => {
  describe('in a scan execution policy with a schedule rule', () => {
    const findConfigRadio = (value) =>
      screen.queryByTestId('enforcement-selection')?.querySelector(`input[value="${value}"]`) ??
      null;
    const findRuleTypeToggle = () => {
      const rule = screen.queryByTestId('rule-0');
      const ruleType = rule ? within(rule).queryByTestId('rule-component-type') : null;
      return ruleType ? within(ruleType).queryByTestId('base-dropdown-toggle') : null;
    };

    setupBeforeEach(async () => {
      // Stubbed to fail so a save stops at the save mutation.
      setQueryVariant(updatePolicy).error();
      mountCreatePage(SCAN_EXECUTION_POLICY_TYPE);
      await waitForElement(findNameInput);
    });

    beforeEach(async () => {
      // The rule builders only render under the custom configuration type.
      await waitAndClick(() => findConfigRadio('custom'));
      await waitAndClick(findRuleTypeToggle);
      await waitAndClick(() => findOption(findRuleTypeToggle(), 'schedule'));
    });

    it('offers every timezone from the embedded list', async () => {
      await openTimezoneDropdown();

      expect(findOfferedTimezones()).toEqual(OFFERED_TIMEZONES);
    });

    it('writes the identifier of the picked timezone into the schedule rule', async () => {
      await openTimezoneDropdown();
      await waitAndClick(() => findOption(findTimezoneToggle(), TOKYO));

      findSaveButton().click();

      await waitForAssertion(() => {
        expect(parse(lastRequestVariables('updatePolicy').policyYaml).rules[0].timezone).toBe(
          'Asia/Tokyo',
        );
      });
    });
  });

  describe('in a pipeline execution policy with the schedule strategy', () => {
    const findStrategyToggle = () => {
      const strategy = screen.queryByTestId('strategy-selector-dropdown');
      return strategy ? within(strategy).queryByTestId('base-dropdown-toggle') : null;
    };

    setupBeforeEach(async () => {
      mountCreatePage(PIPELINE_EXECUTION_POLICY_TYPE);
      await waitForElement(findNameInput);
    });

    beforeEach(async () => {
      await waitAndClick(findStrategyToggle);
      await waitAndClick(() => findOption(findStrategyToggle(), 'schedule'));
    });

    it('offers every timezone from the embedded list', async () => {
      await openTimezoneDropdown();

      expect(findOfferedTimezones()).toEqual(OFFERED_TIMEZONES);
    });
  });
});
