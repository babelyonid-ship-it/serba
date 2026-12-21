import { parse } from 'yaml';
import dastScannerProfiles from 'test_fixtures/graphql/security_policies/integration/dast_scanner_profiles.query.graphql.json';
import dastSiteProfiles from 'test_fixtures/graphql/security_policies/integration/dast_site_profiles.query.graphql.json';
import {
  REPORT_TYPE_DAST,
  REPORT_TYPE_SAST,
  REPORT_TYPE_SAST_IAC,
  REPORT_TYPE_SECRET_DETECTION,
} from '~/vue_shared/security_reports/constants';
import {
  getText,
  waitAndClick,
  waitAndSetValue,
  waitForAssertion,
  waitForElement,
} from '../test_support/dom_helpers';
import { GROUP_PATH, mountPolicyEditor, PROJECT_PATH } from '../test_setup';

// One profile of each kind, recorded by ee/spec/frontend/fixtures/security_policies_integration.rb.
const [SCANNER_PROFILE] = dastScannerProfiles.data.project.scannerProfiles.nodes;
const [SITE_PROFILE] = dastSiteProfiles.data.project.siteProfiles.nodes;

const VARIABLE_KEY = 'CUSTOM_SCAN_VARIABLE';
const VARIABLE_VALUE = 'enabled';

const SECURE_DEFAULTS = {
  scan_settings: { ignore_default_before_after_script: true },
  variables: { SECURE_ENABLE_LOCAL_CONFIGURATION: 'false' },
};

const DAST_ACTION = {
  scan: REPORT_TYPE_DAST,
  site_profile: SITE_PROFILE.profileName,
  scanner_profile: SCANNER_PROFILE.profileName,
  scan_settings: { ignore_default_before_after_script: true },
};

const findPreview = () => document.querySelector('[data-testid="rule-editor-preview-content"]');
const findConfigRadio = (value) =>
  document.querySelector(`[data-testid="enforcement-selection"] input[value="${value}"]`);
const findAction = () => document.querySelector('[data-testid="action-0"]');
const findRule = () => document.querySelector('[data-testid="rule-0"]');
const findInAction = (testId) => findAction()?.querySelector(`[data-testid="${testId}"]`) ?? null;
// The row a user adds goes last, after the scanner's required variable.
const findLastInAction = (testId) =>
  [...(findAction()?.querySelectorAll(`[data-testid="${testId}"]`) ?? [])].at(-1) ?? null;
const findScanTypeSelector = () => findInAction('scan-type-selector');
const findBranchTypeSelector = () => findRule()?.querySelector('#branch-type-selector') ?? null;
const findSkipCiToggle = () =>
  document.querySelector('[data-testid="allow-selector"] button[role="switch"]');

// The preview nests the policy under its type: `scan_execution_policy: [policy]`.
const previewPolicy = () => {
  const [[policy]] = Object.values(parse(findPreview().textContent));
  return policy;
};

const findDisabledOverlay = () =>
  document.querySelector('[data-testid="disabled-section-overlay"]');

const waitForPolicy = (assertion) =>
  waitForAssertion(() => {
    assertion(previewPolicy());
    expect(findDisabledOverlay()).toBe(null);
  });

// Opens the listbox through its toggle, as a user would, then picks the item.
const pick = async (findListbox, value) => {
  const listbox = await waitForElement(findListbox);
  listbox.querySelector('.gl-new-dropdown-toggle').click();
  await waitAndClick(() => listbox.querySelector(`[data-testid="listbox-item-${value}"]`));
};

// The rule and action builders only render under the custom configuration type.
const mountCustomConfiguration = async (fullPath) => {
  mountPolicyEditor({ policy: null, fullPath });
  await waitAndClick(() => findConfigRadio('custom'));
  await waitForElement(findScanTypeSelector);
};

describe('Scan execution policy rule mode', () => {
  describe('in a project', () => {
    setupBeforeEach(async () => {
      await mountCustomConfiguration(PROJECT_PATH);
    });

    it('writes each scanner picked to the action', async () => {
      // Secret detection last: the template action it starts from also carries `template`.
      const scanTypes = [REPORT_TYPE_SAST, REPORT_TYPE_SAST_IAC, REPORT_TYPE_SECRET_DETECTION];

      for (const scanType of scanTypes) {
        // Each pick replaces the action the previous one built, so they run in order.
        // eslint-disable-next-line no-await-in-loop
        await pick(findScanTypeSelector, scanType);

        // eslint-disable-next-line no-await-in-loop
        await waitForPolicy((policy) => {
          expect(policy.actions).toEqual([{ scan: scanType, ...SECURE_DEFAULTS }]);
        });
      }
    });

    it('picks the only recorded DAST profile of each kind without opening the drawer', async () => {
      await pick(findScanTypeSelector, REPORT_TYPE_DAST);

      await waitForPolicy((policy) => {
        expect(policy.actions).toEqual([DAST_ACTION]);
      });

      expect(getText(findInAction('scanner-profile-trigger'))).toBe(SCANNER_PROFILE.profileName);
      expect(getText(findInAction('site-profile-trigger'))).toBe(SITE_PROFILE.profileName);
    });

    it('writes the CI variable entered', async () => {
      await waitAndClick(() => findLastInAction('add-variable-button'));
      await waitAndClick(() => findLastInAction('custom-key-button'));
      await waitAndSetValue(() => findLastInAction('custom-variable-input'), VARIABLE_KEY);
      await waitAndSetValue(() => findLastInAction('value-input'), VARIABLE_VALUE);

      await waitForPolicy((policy) => {
        expect(policy.actions[0].variables).toEqual({
          SECURE_ENABLE_LOCAL_CONFIGURATION: 'false',
          [VARIABLE_KEY]: VARIABLE_VALUE,
        });
      });
    });

    it('writes all branches to the pipeline rule', async () => {
      await pick(findBranchTypeSelector, 'all');

      await waitForPolicy((policy) => {
        expect(policy.rules[0]).toEqual({ type: 'pipeline', branch_type: 'all' });
      });
    });
  });

  describe('in a group', () => {
    setupBeforeEach(async () => {
      await mountCustomConfiguration(GROUP_PATH);
    });

    // A group has no profile library to query, so the user types the profile names.
    it('writes the DAST profile names entered', async () => {
      await pick(findScanTypeSelector, REPORT_TYPE_DAST);

      await waitAndSetValue(
        () => findInAction('scan-profile-selection'),
        SCANNER_PROFILE.profileName,
      );
      await waitAndSetValue(() => findInAction('site-profile-selection'), SITE_PROFILE.profileName);

      await waitForPolicy((policy) => {
        expect(policy.actions).toEqual([DAST_ACTION]);
      });
    });
  });

  // The setting sits outside the builders, so the default configuration type shows it.
  describe('skip CI', () => {
    setupBeforeEach(async () => {
      mountPolicyEditor({ policy: null });
      await waitForElement(findSkipCiToggle);
    });

    it('disallows skipping CI once the prevent-skip toggle is on', async () => {
      expect(previewPolicy().skip_ci).toEqual({ allowed: true });

      findSkipCiToggle().click();

      await waitForPolicy((policy) => {
        expect(policy.skip_ci).toEqual({ allowed: false });
      });
    });
  });
});
