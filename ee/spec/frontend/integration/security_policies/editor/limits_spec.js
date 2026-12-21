import { graphql } from 'msw';
import { screen } from '@testing-library/vue';
import { setQueryVariant } from '@gitlab/frontend-tests/integration';
import {
  APPROVAL_POLICY_TYPE,
  SCAN_EXECUTION_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import securityPolicyLimitsQuery from 'ee/security_orchestration/graphql/queries/security_policy_limits.query.graphql';
import { getText, waitForAssertion, waitForElement } from '../test_support/dom_helpers';
import { server } from '../test_support/harness';
import securityPolicyLimits from '../fixture_variants/security_policy_limits';
import { GROUP_PATH, mountPolicyEditor, PROJECT_PATH } from '../test_setup';

// Classified as custom, so the builders render without switching the configuration type.
const CUSTOM_SCAN_EXECUTION_POLICY = {
  name: 'Custom SAST scan',
  description: 'Runs SAST on the default branch',
  enabled: true,
  rules: [{ type: 'pipeline', branches: ['main'] }],
  actions: [{ scan: 'sast' }],
};

const approvalRule = () => ({
  type: 'any_merge_request',
  branch_type: 'protected',
  commits: 'any',
});

const approvalPolicyWithRules = (ruleCount) => ({
  name: 'Approvals for protected branches',
  description: 'Requires approval on protected branches',
  enabled: true,
  rules: Array.from({ length: ruleCount }, approvalRule),
  actions: [{ type: 'require_approval', approvals_required: 1, role_approvers: ['owner'] }],
});

const findAddAction = () => document.querySelector('[data-testid="add-action"]');
const findAddActionWrapper = () => document.querySelector('[data-testid="add-action-wrapper"]');
const findAddRule = () => document.querySelector('[data-testid="add-rule"]');
const findPreview = () => document.querySelector('[data-testid="rule-editor-preview-content"]');
const findStatusRadios = () => [
  ...document.querySelectorAll('[data-testid="policy-status-selection"] input[type="radio"]'),
];

const findLimitsAlert = () => screen.queryByTestId('policy-limits-alert');
const findTypeSkeletons = () => screen.queryByTestId('policy-type-skeletons');
const findSelectScanExecution = () =>
  screen.queryByTestId(`select-policy-${SCAN_EXECUTION_POLICY_TYPE}`);
const findScanExecutionMaxText = () =>
  screen.queryByTestId(`max-allowed-text-${SCAN_EXECUTION_POLICY_TYPE}`);
const isLoading = (button) => button.querySelector('.gl-button-loading-indicator') !== null;

const LIMITS_ALERT_TEXT =
  "Couldn't load policy limits. GitLab still checks action and schedule limits when you save.";

// Never answers the limits query, so the page stays in its loading state.
const holdLimitsLoading = () => {
  server.use(graphql.query('securityPolicyLimits', () => new Promise(() => {})));
};

// GlButton renders `disabled` as `aria-disabled`, not the native attribute.
const isDisabled = (element) => element.getAttribute('aria-disabled') === 'true';

// While the limits load the editor applies none, so a "not locked" assertion made before the
// response renders would pass on that state alone. Vue queues the render in the same microtask
// chain as the cache write, so it has flushed before this poll can see the cached result.
const waitForLimitsToRender = (app, fullPath) =>
  waitForAssertion(() => {
    expect(
      app.$apolloProvider.defaultClient.readQuery({
        query: securityPolicyLimitsQuery,
        variables: { fullPath },
      }),
    ).not.toBe(null);
  });

const mountWithLimits = async ({ fullPath, policy }) => {
  const app = mountPolicyEditor({ fullPath, policy });
  await waitForElement(findAddAction);
  await waitForLimitsToRender(app, fullPath);
};

describe.each([PROJECT_PATH, GROUP_PATH])('Policy editor limits at %s level', (fullPath) => {
  describe('Scan execution policy action limit', () => {
    describe('with a limit of two actions', () => {
      setupBeforeEach(async () => {
        setQueryVariant(securityPolicyLimits).twoActions();
        await mountWithLimits({ fullPath, policy: CUSTOM_SCAN_EXECUTION_POLICY });
      });

      it('stops offering new actions once the instance limit is reached, and says why', async () => {
        // One action, limit of two: still under the limit, and no explanation to give.
        expect(isDisabled(findAddAction())).toBe(false);
        expect(findAddActionWrapper().getAttribute('title')).toBe('');

        findAddAction().click();

        await waitForAssertion(() => {
          expect(isDisabled(findAddAction())).toBe(true);
        });

        // The plural comes from the number of actions, so a limit of 2 reads as "actions".
        expect(findAddActionWrapper().getAttribute('title')).toBe(
          'Policy has reached the maximum of 2 actions',
        );
      });
    });

    describe('with a limit of one action', () => {
      setupBeforeEach(async () => {
        setQueryVariant(securityPolicyLimits).oneAction();
        await mountWithLimits({ fullPath, policy: CUSTOM_SCAN_EXECUTION_POLICY });
      });

      it('applies the singular form', () => {
        expect(isDisabled(findAddAction())).toBe(true);
        expect(findAddActionWrapper().getAttribute('title')).toBe(
          'Policy has reached the maximum of 1 action',
        );
      });
    });
  });

  describe('Merge request approval policy rule limit', () => {
    // MAX_ALLOWED_RULES_LENGTH has no dataset behind it, so walk the policy up to it.
    setupBeforeEach(async () => {
      const app = mountPolicyEditor({
        fullPath,
        policy: approvalPolicyWithRules(4),
        policyType: APPROVAL_POLICY_TYPE,
      });
      await waitForElement(findAddRule);
      await waitForLimitsToRender(app, fullPath);
    });

    it('stops offering new rules at the fifth one', async () => {
      expect(isDisabled(findAddRule())).toBe(false);

      findAddRule().click();

      // The new rule has no type yet, which is how it shows up in the YAML.
      await waitForAssertion(() => {
        expect(findPreview().textContent).toContain("- type: ''");
      });

      expect(isDisabled(findAddRule())).toBe(true);
    });
  });

  // `editor_layout.vue` reads the enabled state once, so the limit only locks a policy that
  // is not already enabled. jsdom hides the tooltip, so only the lock itself is asserted.
  describe.each`
    description                                          | variant                        | enabled  | locked
    ${'the limit is reached and the policy is disabled'} | ${'scanExecutionLimitReached'} | ${false} | ${true}
    ${'the limit is reached but the policy is enabled'}  | ${'scanExecutionLimitReached'} | ${true}  | ${false}
    ${'the limit is not reached'}                        | ${'base'}                      | ${false} | ${false}
  `('when $description', ({ variant, enabled, locked }) => {
    setupBeforeEach(async () => {
      setQueryVariant(securityPolicyLimits)[variant]();
      await mountWithLimits({ fullPath, policy: { ...CUSTOM_SCAN_EXECUTION_POLICY, enabled } });
    });

    it(`renders the policy status radios ${locked ? 'locked' : 'editable'}`, () => {
      const radios = findStatusRadios();
      expect(radios).toHaveLength(2);
      expect(radios.map((radio) => radio.disabled)).toEqual([locked, locked]);
    });
  });

  describe('when the limits are still loading', () => {
    setupBeforeEach(async () => {
      holdLimitsLoading();
      setQueryVariant(securityPolicyLimits).oneAction();
      mountPolicyEditor({ fullPath, policy: CUSTOM_SCAN_EXECUTION_POLICY });
      await waitForElement(findAddAction);
    });

    it('applies no limit and shows the add action button as loading', () => {
      expect(isLoading(findAddAction())).toBe(true);
      expect(findAddActionWrapper().getAttribute('title')).toBe('');
      expect(findStatusRadios().map((radio) => radio.disabled)).toEqual([false, false]);
      expect(findLimitsAlert()).toBe(null);
    });
  });

  // Retries and their delays are covered by the unit specs with fake timers. A GraphQL error
  // is not retried, so it reaches the failed state on real timers.
  describe('when the limits fail to load', () => {
    setupBeforeEach(async () => {
      setQueryVariant(securityPolicyLimits).graphqlError();
      mountPolicyEditor({ fullPath, policy: { ...CUSTOM_SCAN_EXECUTION_POLICY, enabled: false } });
      await waitForElement(findLimitsAlert);
    });

    it('warns and keeps the editor usable with no limits applied', async () => {
      expect(getText(findLimitsAlert())).toBe(LIMITS_ALERT_TEXT);
      await waitForAssertion(() => {
        expect(isLoading(findAddAction())).toBe(false);
      });
      expect(isDisabled(findAddAction())).toBe(false);
      expect(findStatusRadios().map((radio) => radio.disabled)).toEqual([false, false]);

      findAddAction().click();

      await waitForElement(() => document.querySelector('[data-testid="action-1"]'));
    });
  });

  describe('on the policy type selection page', () => {
    const mountTypeSelector = () => mountPolicyEditor({ fullPath, policy: null, policyType: '' });

    describe('while the limits load', () => {
      setupBeforeEach(async () => {
        holdLimitsLoading();
        setQueryVariant(securityPolicyLimits).scanExecutionLimitReached();
        mountTypeSelector();
        await waitForElement(findTypeSkeletons);
      });

      it('renders skeleton cards instead of cards that could lock once the limits load', () => {
        expect(findSelectScanExecution()).toBe(null);
        expect(findScanExecutionMaxText()).toBe(null);
      });
    });

    describe('when the limits load', () => {
      setupBeforeEach(async () => {
        setQueryVariant(securityPolicyLimits).scanExecutionLimitReached();
        mountTypeSelector();
        await waitForElement(findScanExecutionMaxText);
      });

      it('locks the card of a type at its limit', () => {
        expect(findTypeSkeletons()).toBe(null);
        expect(findSelectScanExecution()).toBe(null);
      });
    });

    describe('when the limits fail to load', () => {
      setupBeforeEach(async () => {
        setQueryVariant(securityPolicyLimits).graphqlError();
        mountTypeSelector();
        await waitForElement(findLimitsAlert);
      });

      it('warns and offers every card', () => {
        expect(getText(findLimitsAlert())).toBe(LIMITS_ALERT_TEXT);
        expect(findTypeSkeletons()).toBe(null);
        expect(findSelectScanExecution()).not.toBe(null);
      });
    });
  });
});
