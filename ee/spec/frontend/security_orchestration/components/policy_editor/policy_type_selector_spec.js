import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlSkeletonLoader, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import securityPolicyLimitsQuery from 'ee/security_orchestration/graphql/queries/security_policy_limits.query.graphql';
import {
  APPROVAL_POLICY_TYPE,
  DEPENDENCY_FIREWALL_POLICY_TYPE,
  PIPELINE_EXECUTION_POLICY_TYPE,
  SCAN_EXECUTION_POLICY_TYPE,
  VULNERABILITY_MANAGEMENT_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import PolicyTypeSelector from 'ee/security_orchestration/components/policy_editor/policy_type_selector.vue';

Vue.use(VueApollo);

const typeLimits = (overrides = {}) => ({
  __typename: 'SecurityPolicyTypeLimits',
  maxAllowed: 3,
  maxActiveReached: false,
  ...overrides,
});

const serverError = () => Object.assign(new Error('Internal Server Error'), { statusCode: 500 });

const limitsResponse = (limits = {}) => ({
  data: {
    namespace: {
      __typename: 'Namespace',
      id: 'gid://gitlab/Namespaces::ProjectNamespace/1',
      securityPolicyLimits: {
        __typename: 'SecurityPolicyLimits',
        scanExecution: {
          ...typeLimits({ maxActiveReached: true, ...limits.scanExecution }),
          __typename: 'ScanExecutionPolicyLimits',
          maxActions: 10,
          maxSchedules: 5,
        },
        approval: typeLimits(limits.approval),
        pipelineExecution: typeLimits(limits.pipelineExecution),
        vulnerabilityManagement: typeLimits(limits.vulnerabilityManagement),
      },
    },
  },
});

describe('PolicyTypeSelector component', () => {
  const policiesPath = '/policies/path';
  const namespacePath = 'path/to/project';
  let wrapper;
  let limitsHandler;

  const factory = (
    provide = {},
    stubs = {},
    handler = jest.fn().mockResolvedValue(limitsResponse()),
  ) => {
    limitsHandler = handler;
    wrapper = shallowMountExtended(PolicyTypeSelector, {
      apolloProvider: createMockApollo([[securityPolicyLimitsQuery, limitsHandler]]),
      stubs: { GlCard: true, ...stubs },
      provide: {
        namespacePath,
        policiesPath,
        ...provide,
      },
    });
  };

  const findSkeletons = () => wrapper.findByTestId('policy-type-skeletons');
  const findCards = () => wrapper.findByTestId('policy-selection-wizard');
  const findLimitsAlert = () => wrapper.findComponent(GlAlert);
  const findDescription = (title) => wrapper.findByTestId(`${title}-card`).findComponent(GlSprintf);
  const findPolicyButton = (urlParameter) => wrapper.findByTestId(`select-policy-${urlParameter}`);
  const findMaxAllowedPolicyText = (urlParameter) =>
    wrapper.findByTestId(`max-allowed-text-${urlParameter}`);

  describe('cards', () => {
    describe.each`
      title                                                         | description
      ${PolicyTypeSelector.i18n.scanResultPolicyTitle}              | ${PolicyTypeSelector.i18n.scanResultPolicyDesc}
      ${PolicyTypeSelector.i18n.scanExecutionPolicyTitle}           | ${PolicyTypeSelector.i18n.scanExecutionPolicyDesc}
      ${PolicyTypeSelector.i18n.pipelineExecutionPolicyTitle}       | ${PolicyTypeSelector.i18n.pipelineExecutionPolicyDesc}
      ${PolicyTypeSelector.i18n.vulnerabilityManagementPolicyTitle} | ${PolicyTypeSelector.i18n.vulnerabilityManagementPolicyDesc}
    `('selection card: $title', ({ title, description }) => {
      beforeEach(async () => {
        factory();
        await waitForPromises();
      });

      it(`displays the title`, () => {
        expect(wrapper.findByText(title).exists()).toBe(true);
      });

      it(`displays the description`, () => {
        expect(findDescription(title).attributes('message')).toBe(description);
      });
    });

    describe('navigation button', () => {
      beforeEach(async () => {
        factory();
        await waitForPromises();
      });

      it('requests the limits of the current namespace', () => {
        expect(limitsHandler).toHaveBeenCalledWith({ fullPath: namespacePath });
      });

      it('displays the button for policy types that have not reached their max number allowed', () => {
        expect(findPolicyButton(APPROVAL_POLICY_TYPE).exists()).toBe(true);

        expect(findPolicyButton(APPROVAL_POLICY_TYPE).attributes('href')).toContain(
          `?type=${APPROVAL_POLICY_TYPE}`,
        );

        expect(findMaxAllowedPolicyText(APPROVAL_POLICY_TYPE).exists()).toBe(false);
      });

      it('displays warning text for policy types that have reached their max number allowed', () => {
        expect(findPolicyButton(SCAN_EXECUTION_POLICY_TYPE).exists()).toBe(false);
        expect(findMaxAllowedPolicyText(SCAN_EXECUTION_POLICY_TYPE).exists()).toBe(true);
        expect(findMaxAllowedPolicyText(SCAN_EXECUTION_POLICY_TYPE).text()).toBe('');
      });

      it('displays warning text for pipeline execution policy type', async () => {
        factory(
          {},
          { GlSprintf },
          jest
            .fn()
            .mockResolvedValue(limitsResponse({ pipelineExecution: { maxActiveReached: true } })),
        );
        await waitForPromises();
        expect(findMaxAllowedPolicyText(PIPELINE_EXECUTION_POLICY_TYPE).exists()).toBe(true);
        expect(findMaxAllowedPolicyText(PIPELINE_EXECUTION_POLICY_TYPE).text()).toBe(
          'You already have the maximum 3 pipeline execution policies.',
        );
        expect(findPolicyButton(PIPELINE_EXECUTION_POLICY_TYPE).exists()).toBe(false);
      });

      it('displays warning text for vulnerability management policy type', async () => {
        factory(
          {},
          { GlSprintf },
          jest
            .fn()
            .mockResolvedValue(
              limitsResponse({ vulnerabilityManagement: { maxActiveReached: true } }),
            ),
        );
        await waitForPromises();
        expect(findMaxAllowedPolicyText(VULNERABILITY_MANAGEMENT_POLICY_TYPE).exists()).toBe(true);
        expect(findMaxAllowedPolicyText(VULNERABILITY_MANAGEMENT_POLICY_TYPE).text()).toBe(
          'You already have the maximum 3 vulnerability management policies.',
        );
        expect(findPolicyButton(VULNERABILITY_MANAGEMENT_POLICY_TYPE).exists()).toBe(false);
      });
    });
  });

  describe('while the limits load', () => {
    beforeEach(() => {
      factory();
    });

    it('renders a skeleton per card instead of cards that could lock once they load', () => {
      expect(findSkeletons().findAllComponents(GlSkeletonLoader)).toHaveLength(4);
      expect(findCards().exists()).toBe(false);
      expect(findLimitsAlert().exists()).toBe(false);
    });
  });

  describe.each`
    description                       | handler
    ${'securityPolicyLimits is null'} | ${() => jest.fn().mockResolvedValue({ data: { namespace: { __typename: 'Namespace', id: 'gid://gitlab/Namespaces::ProjectNamespace/1', securityPolicyLimits: null } } })}
    ${'namespace is null'}            | ${() => jest.fn().mockResolvedValue({ data: { namespace: null } })}
  `('when $description', ({ handler }) => {
    beforeEach(async () => {
      factory({}, {}, handler());
      await waitForPromises();
    });

    it.each([
      APPROVAL_POLICY_TYPE,
      SCAN_EXECUTION_POLICY_TYPE,
      PIPELINE_EXECUTION_POLICY_TYPE,
      VULNERABILITY_MANAGEMENT_POLICY_TYPE,
    ])('offers the %s card without a limit warning', (type) => {
      expect(limitsHandler).toHaveBeenCalledWith({ fullPath: namespacePath });
      expect(findPolicyButton(type).exists()).toBe(true);
      expect(findMaxAllowedPolicyText(type).exists()).toBe(false);
    });

    it('does not warn that the limits failed to load', () => {
      expect(findLimitsAlert().exists()).toBe(false);
    });
  });

  describe('when the request fails with a server error', () => {
    beforeEach(async () => {
      factory({}, {}, jest.fn().mockRejectedValue(serverError()));
      await waitForPromises();
    });

    it('keeps the skeletons while it retries', async () => {
      expect(limitsHandler).toHaveBeenCalledTimes(1);

      jest.advanceTimersByTime(1000);
      await waitForPromises();

      expect(limitsHandler).toHaveBeenCalledTimes(2);
      expect(findSkeletons().exists()).toBe(true);
      expect(findLimitsAlert().exists()).toBe(false);
    });

    describe('after the retries fail', () => {
      beforeEach(async () => {
        jest.advanceTimersByTime(1000);
        await waitForPromises();
        jest.advanceTimersByTime(3000);
        await waitForPromises();
      });

      it('stops after two retries', async () => {
        jest.runOnlyPendingTimers();
        await waitForPromises();

        expect(limitsHandler).toHaveBeenCalledTimes(3);
      });

      it('warns that the limits failed to load', () => {
        expect(findLimitsAlert().text()).toBe(
          "Couldn't load policy limits. GitLab still checks action and schedule limits when you save.",
        );
        expect(findLimitsAlert().props()).toMatchObject({ variant: 'warning', dismissible: false });
      });

      it.each([
        APPROVAL_POLICY_TYPE,
        SCAN_EXECUTION_POLICY_TYPE,
        PIPELINE_EXECUTION_POLICY_TYPE,
        VULNERABILITY_MANAGEMENT_POLICY_TYPE,
      ])('offers the %s card without a limit warning', (type) => {
        expect(findPolicyButton(type).exists()).toBe(true);
        expect(findMaxAllowedPolicyText(type).exists()).toBe(false);
      });
    });
  });

  describe('when the request fails once and then succeeds', () => {
    beforeEach(async () => {
      factory(
        {},
        {},
        jest.fn().mockRejectedValueOnce(serverError()).mockResolvedValue(limitsResponse()),
      );
      await waitForPromises();
      jest.advanceTimersByTime(1000);
      await waitForPromises();
    });

    it('applies the limits from the retry', () => {
      expect(limitsHandler).toHaveBeenCalledTimes(2);
      expect(findPolicyButton(SCAN_EXECUTION_POLICY_TYPE).exists()).toBe(false);
      expect(findMaxAllowedPolicyText(SCAN_EXECUTION_POLICY_TYPE).exists()).toBe(true);
      expect(findLimitsAlert().exists()).toBe(false);
    });
  });

  describe('when the query returns a GraphQL error', () => {
    beforeEach(async () => {
      factory({}, {}, jest.fn().mockResolvedValue({ errors: [{ message: 'Something failed' }] }));
      await waitForPromises();
    });

    it('does not retry', async () => {
      jest.runOnlyPendingTimers();
      await waitForPromises();

      expect(limitsHandler).toHaveBeenCalledTimes(1);
    });

    it('warns that the limits failed to load and offers every card', () => {
      expect(findLimitsAlert().exists()).toBe(true);
      expect(findPolicyButton(SCAN_EXECUTION_POLICY_TYPE).exists()).toBe(true);
    });
  });

  describe('dependency firewall policy card', () => {
    it('does not display when dependencyFirewallAccess feature flag is disabled', async () => {
      factory({ features: { dependency_firewall_access: false } });
      await waitForPromises();
      expect(wrapper.findByTestId(`${DEPENDENCY_FIREWALL_POLICY_TYPE}-card`).exists()).toBe(false);
    });

    it('displays when dependencyFirewallAccess feature flag is enabled', async () => {
      factory({ features: { dependency_firewall_access: true } });
      await waitForPromises();
      expect(wrapper.findByTestId(`${DEPENDENCY_FIREWALL_POLICY_TYPE}-card`).exists()).toBe(true);
    });

    it('displays selection button with correct href when FF is enabled', async () => {
      factory({ features: { dependency_firewall_access: true } });
      await waitForPromises();
      expect(findPolicyButton(DEPENDENCY_FIREWALL_POLICY_TYPE).exists()).toBe(true);
      expect(findPolicyButton(DEPENDENCY_FIREWALL_POLICY_TYPE).attributes('href')).toContain(
        `?type=${DEPENDENCY_FIREWALL_POLICY_TYPE}`,
      );
    });
  });

  describe('malware blocking badge', () => {
    const findMalwareBadge = () => wrapper.findByTestId(`${APPROVAL_POLICY_TYPE}-badge`);

    beforeEach(async () => {
      factory();
      await waitForPromises();
    });

    it('renders on the approval card', () => {
      expect(findMalwareBadge().exists()).toBe(true);
      expect(findMalwareBadge().text()).toBe('New: Malware blocking');
    });

    it('exposes the full detail in a tooltip on the badge', () => {
      expect(findMalwareBadge().attributes('title')).toBe(
        'Blocks dependency and container packages flagged as malware.',
      );
    });

    it('does not render on other policy cards', () => {
      expect(wrapper.findByTestId(`${SCAN_EXECUTION_POLICY_TYPE}-badge`).exists()).toBe(false);
    });
  });

  it('displays a cancel button which brings back to policies page', () => {
    factory();
    expect(wrapper.findByTestId('back-button').attributes('href')).toBe(policiesPath);
  });
});
