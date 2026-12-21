import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import SecurityPolicyViolations from 'ee/vue_merge_request_widget/components/checks/security_policy_violations.vue';
import SecurityPolicyViolationsModal from 'ee/vue_merge_request_widget/components/checks/security_policy_violations_modal.vue';
import SecurityPolicyBypassStatusesModal from 'ee/vue_merge_request_widget/components/checks/security_policy_bypass_statuses_modal.vue';
import SecurityPolicyViolationsSelector from 'ee/vue_merge_request_widget/components/checks/security_policy_violations_selector.vue';
import ActionButtons from '~/vue_merge_request_widget/components/action_buttons.vue';
import getPolicyViolations from 'ee/merge_requests/reports/queries/policy_violations.query.graphql';
import { EXCEPTION_MODE } from 'ee/vue_merge_request_widget/components/checks/constants';
import {
  mockEnforcedSecurityPolicyViolation,
  mockWarnSecurityPolicyViolation,
} from '../../mock_data';

Vue.use(VueApollo);

describe('SecurityPolicyViolations merge checks component', () => {
  let wrapper;
  const policiesPath = '/security-path';
  let resolver;

  const defaultPolicies = [
    mockEnforcedSecurityPolicyViolation,
    mockWarnSecurityPolicyViolation,
    mockWarnSecurityPolicyViolation,
  ];

  const getApolloProvider = ({
    policies,
    allowBypass = false,
    bypassed = false,
    policyBypassStatuses = [
      {
        allowBypass,
        automaticallyBypassed: false,
        bypassed,
        id: '2',
        name: 'Prevent Critical Vulnerabilities',
      },
    ],
  } = {}) => {
    resolver = jest.fn().mockResolvedValue({
      data: {
        project: {
          id: 'gid://gitlab/Project/25',
          mergeRequest: {
            id: 'gid://gitlab/MergeRequest/598',
            targetBranch: 'main',
            sourceBranch: 'root-main-patch-82768',
            headPipeline: {
              id: 'gid://gitlab/Ci::Pipeline/101891',
              iid: '19776',
              updatedAt: '2025-08-20T22:13:19Z',
              path: '/gitlab-org/security-reports/-/pipelines/101891',
              __typename: 'Pipeline',
            },
            policyBypassStatuses,
            policyViolations: {
              comparisonPipelines: [],
              anyMergeRequest: [],
              licenseScanning: [],
              newScanFinding: [],
              policies,
              previousScanFinding: [],
              __typename: 'PolicyViolationDetails',
            },
            __typename: 'MergeRequest',
          },
          __typename: 'Project',
        },
      },
    });

    return createMockApollo(
      [[getPolicyViolations, resolver]],
      {},
      { typePolicies: { Query: { fields: { project: { merge: false } } } } },
    );
  };

  function createComponent({
    allowBypass = false,
    bypassed = false,
    status = 'SUCCESS',
    securityPoliciesPath = null,
    policies = defaultPolicies,
    policyBypassStatuses,
  } = {}) {
    wrapper = mountExtended(SecurityPolicyViolations, {
      apolloProvider: getApolloProvider({ policies, allowBypass, bypassed, policyBypassStatuses }),
      propsData: {
        mr: {
          securityPoliciesPath,
          iid: 123,
          targetProjectFullPath: 'group/project',
        },
        check: {
          identifier: 'security_policy_violations',
          status,
        },
      },
      stubs: { ActionButtons },
    });
  }

  const findActionLink = () => wrapper.findByTestId('view-policies-button');
  const findBypassButton = () => wrapper.findComponentByTestId('bypass-button');
  const findIcon = () => wrapper.findByTestId('security-policy-help-icon');
  const findWarnModeModal = () => wrapper.findComponent(SecurityPolicyViolationsModal);
  const findBypassStatusesModal = () => wrapper.findComponent(SecurityPolicyBypassStatusesModal);
  const findSecurityPolicyViolationsSelector = () =>
    wrapper.findComponent(SecurityPolicyViolationsSelector);
  const findPopover = () => wrapper.findByTestId('security-policy-help-popover');
  const findViewPoliciesLink = () => wrapper.find('[href="/security-path"]');
  const findAutomaticBypassButton = () => wrapper.findComponentByTestId('automatic-bypass-button');
  const findAutomaticBypassHelpText = () => wrapper.findByTestId('automatic-bypass-help-text');

  const automaticBypassStatus = {
    allowBypass: false,
    automaticallyBypassed: true,
    bypassed: true,
    id: '3',
    name: 'Require security approval',
  };

  describe('action buttons', () => {
    describe.each`
      status        | path            | exists   | rendersText
      ${'SUCCESS'}  | ${policiesPath} | ${true}  | ${'renders'}
      ${'SUCCESS'}  | ${''}           | ${false} | ${'does not render'}
      ${'SUCCESS'}  | ${null}         | ${false} | ${'does not render'}
      ${'FAILED'}   | ${policiesPath} | ${true}  | ${'renders'}
      ${'FAILED'}   | ${''}           | ${false} | ${'does not render'}
      ${'FAILED'}   | ${null}         | ${false} | ${'does not render'}
      ${'INACTIVE'} | ${policiesPath} | ${false} | ${'does not render'}
      ${'INACTIVE'} | ${''}           | ${false} | ${'does not render'}
      ${'INACTIVE'} | ${null}         | ${false} | ${'does not render'}
    `('when status is $status and path is "$path"', ({ status, path, exists, rendersText }) => {
      beforeEach(() => {
        createComponent({ status, securityPoliciesPath: path });
      });

      it(`${rendersText} link to security policies`, () => {
        expect(findActionLink().exists()).toBe(exists);

        if (exists) {
          expect(findActionLink().attributes('href')).toBe(path);
        }
      });
    });

    describe('when securityPoliciesPath is provided', () => {
      beforeEach(() => {
        createComponent({ securityPoliciesPath: policiesPath });
      });

      it('renders View policies link', () => {
        expect(findViewPoliciesLink().exists()).toBe(true);
        expect(findViewPoliciesLink().attributes('href')).toBe(policiesPath);
        expect(findViewPoliciesLink().text()).toBe('View policies');
      });
    });
  });

  describe('bypass functionality', () => {
    describe.each`
      title                                                             | securityPoliciesPath | policies
      ${'there is not a security path and there are no policies'}       | ${''}                | ${[]}
      ${'there is not a security path and there are enforced policies'} | ${''}                | ${[mockEnforcedSecurityPolicyViolation]}
      ${'there is not a security path and there are warn policies'}     | ${''}                | ${[mockWarnSecurityPolicyViolation]}
      ${'there is a security path and there are no policies'}           | ${policiesPath}      | ${[]}
      ${'there is a security path and there are enforced policies'}     | ${policiesPath}      | ${[mockEnforcedSecurityPolicyViolation]}
    `('when $title', ({ securityPoliciesPath, policies }) => {
      beforeEach(async () => {
        createComponent({ securityPoliciesPath, policies });
        await waitForPromises();
      });

      it('does not show the bypass button', () => {
        expect(findBypassButton().exists()).toBe(false);
      });
    });

    describe.each`
      policiesTitle                                             | policies
      ${'there are warn policies that have not been dismissed'} | ${[mockWarnSecurityPolicyViolation]}
      ${'there are warn policies that have been dismissed'}     | ${[{ ...mockWarnSecurityPolicyViolation, dismissed: true }]}
    `('when there is a security path and $policiesTitle', ({ policies }) => {
      beforeEach(async () => {
        createComponent({
          securityPoliciesPath: policiesPath,
          policies,
        });
        await waitForPromises();
      });

      it('shows the bypass button', () => {
        expect(findBypassButton().exists()).toBe(true);
      });
    });

    it('does not disable the bypass button if all warn policies have been dismissed', async () => {
      createComponent({
        securityPoliciesPath: policiesPath,
        policies: [mockWarnSecurityPolicyViolation],
      });
      await waitForPromises();

      expect(findBypassButton().props('disabled')).toBe(false);
    });

    it('disables the bypass button if all warn policies have been dismissed', async () => {
      createComponent({
        securityPoliciesPath: policiesPath,
        policies: [{ ...mockWarnSecurityPolicyViolation, dismissed: true }],
      });
      await waitForPromises();

      expect(findBypassButton().props('disabled')).toBe(true);
    });

    it('shows info icon with popover', async () => {
      await createComponent({
        securityPoliciesPath: policiesPath,
      });
      await waitForPromises();

      expect(findIcon().exists()).toBe(true);
      expect(findPopover().exists()).toBe(true);
    });

    it('opens modal after the bypass button is clicked', async () => {
      const securityPoliciesPath = policiesPath;
      createComponent({
        securityPoliciesPath,
      });
      await waitForPromises();

      await findBypassButton().vm.$emit('click');

      expect(findWarnModeModal().exists()).toBe(true);
      expect(findWarnModeModal().props('visible')).toBe(true);

      await findBypassButton().vm.$emit('click');

      expect(findWarnModeModal().exists()).toBe(true);
      expect(findWarnModeModal().props('visible')).toBe(true);

      expect(findWarnModeModal().props()).toEqual(
        expect.objectContaining({
          mr: {
            securityPoliciesPath,
            iid: 123,
            targetProjectFullPath: 'group/project',
          },
          policies: [mockWarnSecurityPolicyViolation],
          visible: true,
        }),
      );
    });

    it('closes modal after the close event is emitted', async () => {
      createComponent({
        securityPoliciesPath: policiesPath,
      });
      await waitForPromises();

      await findBypassButton().vm.$emit('click');
      expect(findWarnModeModal().exists()).toBe(true);
      expect(findWarnModeModal().props('visible')).toBe(true);

      await findWarnModeModal().vm.$emit('close');

      expect(findWarnModeModal().exists()).toBe(false);
    });

    describe('when a user cannot bypass a policy', () => {
      beforeEach(async () => {
        createComponent({
          allowBypass: false,
          securityPoliciesPath: policiesPath,
          policies: [mockEnforcedSecurityPolicyViolation],
        });
        await waitForPromises();
      });

      it('does not show bypass button', () => {
        expect(findBypassButton().exists()).toBe(false);
      });
    });

    it('shows and enables the bypass button for bypass statuses', async () => {
      createComponent({
        allowBypass: true,
        securityPoliciesPath: policiesPath,
        policies: [mockEnforcedSecurityPolicyViolation],
      });
      await waitForPromises();

      await findBypassButton().vm.$emit('click');

      expect(findBypassStatusesModal().props('policies')).toEqual([
        {
          allowBypass: true,
          automaticallyBypassed: false,
          bypassed: false,
          id: '2',
          name: 'Prevent Critical Vulnerabilities',
        },
      ]);
      expect(findBypassButton().exists()).toBe(true);
      expect(findBypassButton().props('disabled')).toBe(false);
    });

    it('deduplicates policy bypass statuses by id', async () => {
      const duplicateBypassStatuses = [
        {
          allowBypass: true,
          automaticallyBypassed: false,
          bypassed: false,
          id: '2',
          name: 'Prevent Critical Vulnerabilities',
        },
        {
          allowBypass: true,
          automaticallyBypassed: false,
          bypassed: false,
          id: '2',
          name: 'Prevent Critical Vulnerabilities',
        },
      ];

      createComponent({
        allowBypass: true,
        securityPoliciesPath: policiesPath,
        policies: [mockEnforcedSecurityPolicyViolation],
        policyBypassStatuses: duplicateBypassStatuses,
      });
      await waitForPromises();

      await findBypassButton().vm.$emit('click');

      expect(findBypassStatusesModal().props('policies')).toEqual([
        {
          allowBypass: true,
          automaticallyBypassed: false,
          bypassed: false,
          id: '2',
          name: 'Prevent Critical Vulnerabilities',
        },
      ]);
    });

    it('refetches the policies after policies are bypassed', async () => {
      createComponent({
        allowBypass: true,
        bypassed: true,
        securityPoliciesPath: policiesPath,
      });
      await waitForPromises();

      expect(resolver).toHaveBeenCalledTimes(1);
      await findBypassButton().vm.$emit('click');
      expect(findWarnModeModal().props('policies')).toEqual([mockWarnSecurityPolicyViolation]);

      await findWarnModeModal().vm.$emit('saved');
      expect(resolver).toHaveBeenCalledTimes(2);
    });

    it('disables bypass button after policies bypassed by user', async () => {
      createComponent({
        securityPoliciesPath: policiesPath,
        allowBypass: true,
        policies: [],
      });
      await waitForPromises();
      expect(resolver).toHaveBeenCalledTimes(1);
      await findBypassButton().vm.$emit('click');

      expect(findBypassButton().props('disabled')).toBe(false);

      findBypassStatusesModal().vm.$emit('saved');
      await waitForPromises();

      expect(resolver).toHaveBeenCalledTimes(2);
    });

    describe('automatic bypass', () => {
      describe('when no policy was bypassed automatically', () => {
        beforeEach(async () => {
          createComponent({ securityPoliciesPath: policiesPath, bypassed: true });
          await waitForPromises();
        });

        it('does not render the automatic bypass button', () => {
          expect(findAutomaticBypassButton().exists()).toBe(false);
          expect(findAutomaticBypassHelpText().exists()).toBe(false);
        });
      });

      it('renders a disabled automatic bypass button, even if the user cannot bypass', async () => {
        createComponent({
          status: 'WARNING',
          policies: [],
          policyBypassStatuses: [automaticBypassStatus],
        });
        await waitForPromises();

        expect(findAutomaticBypassButton().text()).toBe('Automatically bypassed');
        expect(findAutomaticBypassButton().props('disabled')).toBe(true);
      });

      it('renders the help icon with the automatic bypass help text', async () => {
        createComponent({
          status: 'WARNING',
          policies: [],
          policyBypassStatuses: [automaticBypassStatus],
        });
        await waitForPromises();

        expect(findIcon().exists()).toBe(true);
        expect(findAutomaticBypassHelpText().text()).toBe(
          'Policies are bypassed automatically for merge requests created by a service account or access token listed in the bypass settings of the policy.',
        );
      });

      it('does not offer automatically bypassed policies for manual bypass', async () => {
        createComponent({
          securityPoliciesPath: policiesPath,
          policies: [mockEnforcedSecurityPolicyViolation],
          policyBypassStatuses: [{ ...automaticBypassStatus, allowBypass: true }],
        });
        await waitForPromises();

        expect(findBypassButton().exists()).toBe(false);
        expect(findAutomaticBypassButton().exists()).toBe(true);
      });

      it('offers only the manually bypassable policies with an automatic bypass', async () => {
        const manualBypassStatus = {
          allowBypass: true,
          automaticallyBypassed: false,
          bypassed: false,
          id: '2',
          name: 'Prevent Critical Vulnerabilities',
        };

        createComponent({
          securityPoliciesPath: policiesPath,
          policies: [mockEnforcedSecurityPolicyViolation],
          policyBypassStatuses: [automaticBypassStatus, manualBypassStatus],
        });
        await waitForPromises();

        expect(findAutomaticBypassButton().exists()).toBe(true);
        expect(findBypassButton().props('disabled')).toBe(false);

        await findBypassButton().vm.$emit('click');

        expect(findBypassStatusesModal().props('policies')).toEqual([manualBypassStatus]);
      });
    });

    describe('selector modal', () => {
      it('shows the exception modal after it is selected from the selector modal', async () => {
        createComponent({
          securityPoliciesPath: policiesPath,
          allowBypass: true,
        });
        await waitForPromises();

        await findBypassButton().vm.$emit('click');

        expect(findSecurityPolicyViolationsSelector().exists()).toBe(true);

        await findSecurityPolicyViolationsSelector().vm.$emit('select', EXCEPTION_MODE);

        expect(findSecurityPolicyViolationsSelector().exists()).toBe(false);
        expect(findBypassStatusesModal().exists()).toBe(true);
      });

      it.each`
        title                                                                                             | allowException | exceptionPolicyBypassed | policies                                                     | hasSelectorModal | hasExceptionModal | hasWarnModeModal
        ${'shows the selector modal when there are exception policies and warn mode policies'}            | ${true}        | ${false}                | ${defaultPolicies}                                           | ${true}          | ${false}          | ${false}
        ${'shows the exception modal when there are exception policies and no active warn mode policies'} | ${true}        | ${false}                | ${[{ ...mockWarnSecurityPolicyViolation, dismissed: true }]} | ${false}         | ${true}           | ${false}
        ${'shows the warn mode modal when there are no active exception policies and warn mode policies'} | ${true}        | ${true}                 | ${defaultPolicies}                                           | ${false}         | ${false}          | ${true}
      `(
        '$title',
        async ({
          allowException,
          exceptionPolicyBypassed,
          policies,
          hasSelectorModal,
          hasExceptionModal,
          hasWarnModeModal,
        }) => {
          createComponent({
            allowBypass: allowException,
            bypassed: exceptionPolicyBypassed,
            policies,
            securityPoliciesPath: policiesPath,
          });
          await waitForPromises();
          await findBypassButton().vm.$emit('click');

          expect(findSecurityPolicyViolationsSelector().exists()).toBe(hasSelectorModal);
          expect(findBypassStatusesModal().exists()).toBe(hasExceptionModal);
          expect(findWarnModeModal().exists()).toBe(hasWarnModeModal);
        },
      );
    });
  });
});
