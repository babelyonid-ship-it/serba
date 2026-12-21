import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import ListHeader from 'ee/security_orchestration/components/policies/list_header.vue';
import ListComponent from 'ee/security_orchestration/components/policies/list_component.vue';
import App from 'ee/security_orchestration/components/policies/app.vue';
import {
  MAX_SCAN_EXECUTION_POLICY_SCHEDULED_RULES_COUNT,
  NAMESPACE_TYPES,
} from 'ee/security_orchestration/constants';
import {
  DEPRECATED_CUSTOM_SCAN_PROPERTY,
  POLICY_SOURCE_OPTIONS,
  POLICY_TYPE_FILTER_OPTIONS,
} from 'ee/security_orchestration/components/policies/constants';
import getSppLinkedProjectsGroups from 'ee/security_orchestration/graphql/queries/get_spp_linked_projects_groups.graphql';
import projectSecurityPoliciesQuery from 'ee/security_orchestration/graphql/queries/project_security_policies.query.graphql';
import namespaceSecurityPoliciesQuery from 'ee/security_orchestration/graphql/queries/security_policies.query.graphql';
import securityPolicyPermissionsQuery from 'ee/security_orchestration/graphql/queries/security_policy_permissions.query.graphql';
import {
  APPROVAL_POLICY_TYPE,
  DEPENDENCY_FIREWALL_POLICY_TYPE,
  PIPELINE_EXECUTION_POLICY_TYPE,
  PIPELINE_EXECUTION_SCHEDULE_POLICY_TYPE,
  SCAN_EXECUTION_POLICY_TYPE,
  VULNERABILITY_MANAGEMENT_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import * as urlUtils from '~/lib/utils/url_utility';
import {
  mockGroupPipelineExecutionPolicyList,
  mockGroupPipelineExecutionSchedulePolicyList,
  mockProjectPipelineExecutionPolicyList,
  mockProjectPipelineExecutionSchedulePolicyList,
} from '../../mocks/mock_pipeline_execution_policy_data';
import { mockProjectVulnerabilityManagementPolicyList } from '../../mocks/mock_vulnerability_management_policy_data';
import {
  mockLinkedSppItemsResponse,
  groupSecurityPolicies,
  projectSecurityPolicies,
  groupByType,
  defaultPageInfo,
} from '../../mocks/mock_apollo';
import {
  mockGroupScanExecutionPolicyList,
  mockProjectScanExecutionPolicyList,
  mockScanExecutionPoliciesWithSameNamesDifferentSourcesResponse,
} from '../../mocks/mock_scan_execution_policy_data';
import {
  mockGroupScanResultPolicyList,
  mockProjectScanResultPolicyList,
} from '../../mocks/mock_scan_result_policy_data';
import { mockProjectDependencyFirewallPolicyList } from '../../mocks/mock_dependency_firewall_policy_data';

jest.mock('~/alert');

const groupPolicyList = [
  mockProjectVulnerabilityManagementPolicyList,
  mockGroupPipelineExecutionPolicyList,
  mockGroupPipelineExecutionSchedulePolicyList,
  mockGroupScanResultPolicyList,
  mockGroupScanExecutionPolicyList,
];

const projectPolicyList = [
  mockProjectVulnerabilityManagementPolicyList,
  mockProjectPipelineExecutionPolicyList,
  mockProjectPipelineExecutionSchedulePolicyList,
  mockProjectScanResultPolicyList,
  mockProjectScanExecutionPolicyList,
];

const groupSecurityPoliciesSpy = groupSecurityPolicies(groupPolicyList);
const projectSecurityPoliciesSpy = projectSecurityPolicies(projectPolicyList);

const flattenedProjectSecurityPolicies = groupByType(projectPolicyList);

const mockPermissionsResponse = (userPermissions) => ({
  data: {
    namespace: userPermissions
      ? {
          id: 'gid://gitlab/Namespaces::ProjectNamespace/1',
          __typename: 'Namespace',
          userPermissions: {
            createSecurityPolicy: false,
            modifySecurityPolicy: false,
            updateSecurityOrchestrationPolicyProject: false,
            ...userPermissions,
            __typename: 'NamespacePermissions',
          },
        }
      : null,
  },
});

const linkedSppItemsResponseSpy = mockLinkedSppItemsResponse();
const defaultRequestHandlers = {
  linkedSppItemsResponse: linkedSppItemsResponseSpy,
  groupSecurityPolicies: groupSecurityPoliciesSpy,
  projectSecurityPolicies: projectSecurityPoliciesSpy,
  securityPolicyPermissions: jest.fn().mockResolvedValue(
    mockPermissionsResponse({
      modifySecurityPolicy: true,
      updateSecurityOrchestrationPolicyProject: true,
    }),
  ),
};

const expectedPolicyList = {
  [POLICY_TYPE_FILTER_OPTIONS.SCAN_EXECUTION.value]:
    flattenedProjectSecurityPolicies[SCAN_EXECUTION_POLICY_TYPE],
  [POLICY_TYPE_FILTER_OPTIONS.APPROVAL.value]:
    flattenedProjectSecurityPolicies[APPROVAL_POLICY_TYPE],
  [POLICY_TYPE_FILTER_OPTIONS.PIPELINE_EXECUTION.value]:
    flattenedProjectSecurityPolicies[PIPELINE_EXECUTION_POLICY_TYPE],
  [POLICY_TYPE_FILTER_OPTIONS.PIPELINE_EXECUTION_SCHEDULE.value]:
    flattenedProjectSecurityPolicies[PIPELINE_EXECUTION_SCHEDULE_POLICY_TYPE],
  [POLICY_TYPE_FILTER_OPTIONS.VULNERABILITY_MANAGEMENT.value]:
    flattenedProjectSecurityPolicies[VULNERABILITY_MANAGEMENT_POLICY_TYPE],
};

describe('App', () => {
  let wrapper;
  let requestHandlers;
  const namespacePath = 'path/to/project/or/group';

  const createWrapper = ({ assignedPolicyProject = null, handlers = {}, provide = {} } = {}) => {
    requestHandlers = {
      ...defaultRequestHandlers,
      ...handlers,
    };

    wrapper = shallowMountExtended(App, {
      provide: {
        assignedPolicyProject,
        features: { dependency_firewall_access: false },
        namespacePath,
        namespaceType: NAMESPACE_TYPES.PROJECT,
        maxScanExecutionPolicySchedules: MAX_SCAN_EXECUTION_POLICY_SCHEDULED_RULES_COUNT,
        ...provide,
      },
      apolloProvider: createMockApollo(
        [
          [getSppLinkedProjectsGroups, requestHandlers.linkedSppItemsResponse],

          [namespaceSecurityPoliciesQuery, requestHandlers.groupSecurityPolicies],
          [projectSecurityPoliciesQuery, requestHandlers.projectSecurityPolicies],
          [securityPolicyPermissionsQuery, requestHandlers.securityPolicyPermissions],
        ],
        {},
        { typePolicies: { ScanExecutionPolicy: { keyFields: ['name', 'updatedAt'] } } },
      ),
    });
  };

  const findPoliciesHeader = () => wrapper.findComponent(ListHeader);
  const findPoliciesList = () => wrapper.findComponent(ListComponent);

  describe('loading', () => {
    it('renders the policies list correctly', () => {
      createWrapper();
      expect(findPoliciesList().props('isLoadingPolicies')).toBe(true);
    });
  });

  describe('security policy permissions', () => {
    const expectPermissionProps = ({ disableScanPolicyUpdate, disableSecurityPolicyProject }) => {
      expect(findPoliciesHeader().props()).toMatchObject({
        disableScanPolicyUpdate,
        disableSecurityPolicyProject,
      });
      expect(findPoliciesList().props('disableScanPolicyUpdate')).toBe(disableScanPolicyUpdate);
    };

    it('requests the permissions of the namespace', async () => {
      createWrapper();
      await waitForPromises();

      expect(requestHandlers.securityPolicyPermissions).toHaveBeenCalledWith({
        fullPath: namespacePath,
      });
    });

    it('hides write actions while the permissions load, without the missing-role message', () => {
      createWrapper({
        handlers: { securityPolicyPermissions: jest.fn().mockReturnValue(new Promise(() => {})) },
      });

      expectPermissionProps({ disableScanPolicyUpdate: true, disableSecurityPolicyProject: true });
      expect(findPoliciesList().props('permissionsDenied')).toBe(false);
    });

    it.each`
      createSecurityPolicy | modifySecurityPolicy | updateSecurityOrchestrationPolicyProject | disableScanPolicyUpdate | disableSecurityPolicyProject
      ${false}             | ${false}             | ${false}                                 | ${true}                 | ${true}
      ${true}              | ${false}             | ${false}                                 | ${false}                | ${true}
      ${false}             | ${true}              | ${false}                                 | ${false}                | ${true}
      ${true}              | ${true}              | ${true}                                  | ${false}                | ${false}
      ${false}             | ${false}             | ${true}                                  | ${true}                 | ${false}
    `(
      'passes disableScanPolicyUpdate $disableScanPolicyUpdate and disableSecurityPolicyProject $disableSecurityPolicyProject for create $createSecurityPolicy, modify $modifySecurityPolicy, update project $updateSecurityOrchestrationPolicyProject',
      async ({
        createSecurityPolicy,
        modifySecurityPolicy,
        updateSecurityOrchestrationPolicyProject,
        disableScanPolicyUpdate,
        disableSecurityPolicyProject,
      }) => {
        createWrapper({
          handlers: {
            securityPolicyPermissions: jest.fn().mockResolvedValue(
              mockPermissionsResponse({
                createSecurityPolicy,
                modifySecurityPolicy,
                updateSecurityOrchestrationPolicyProject,
              }),
            ),
          },
        });
        await waitForPromises();

        expectPermissionProps({ disableScanPolicyUpdate, disableSecurityPolicyProject });
        expect(findPoliciesList().props('permissionsDenied')).toBe(disableScanPolicyUpdate);
      },
    );

    it('treats a namespace the user cannot read as no permission', async () => {
      createWrapper({
        handlers: {
          securityPolicyPermissions: jest.fn().mockResolvedValue(mockPermissionsResponse(null)),
        },
      });
      await waitForPromises();

      expectPermissionProps({ disableScanPolicyUpdate: true, disableSecurityPolicyProject: true });
    });

    describe('with a server error', () => {
      const allowedResponse = mockPermissionsResponse({ modifySecurityPolicy: true });
      const serverError = () =>
        Object.assign(new Error('Internal Server Error'), { statusCode: 500 });

      const findPermissionsErrorAlert = () =>
        wrapper.findComponentByTestId('permissions-error-alert');

      const advanceRetry = async (delay) => {
        jest.advanceTimersByTime(delay);
        await waitForPromises();
      };

      beforeEach(() => {
        jest.spyOn(Sentry, 'captureException');
      });

      it('retries and allows write actions once a retry succeeds', async () => {
        const securityPolicyPermissions = jest
          .fn()
          .mockRejectedValueOnce(serverError())
          .mockResolvedValue(allowedResponse);
        createWrapper({ handlers: { securityPolicyPermissions } });
        await waitForPromises();
        await advanceRetry(1000);

        expect(securityPolicyPermissions).toHaveBeenCalledTimes(2);
        expect(findPoliciesList().props('disableScanPolicyUpdate')).toBe(false);
        expect(findPermissionsErrorAlert().exists()).toBe(false);
      });

      describe('that keeps failing', () => {
        let securityPolicyPermissions;

        beforeEach(async () => {
          securityPolicyPermissions = jest.fn().mockRejectedValue(serverError());
          createWrapper({ handlers: { securityPolicyPermissions } });
          await waitForPromises();
          await advanceRetry(1000);
          await advanceRetry(3000);
        });

        it('stops after two retries, keeps write actions hidden and shows the warning alert', async () => {
          await advanceRetry(10000);

          expect(securityPolicyPermissions).toHaveBeenCalledTimes(3);
          expectPermissionProps({
            disableScanPolicyUpdate: true,
            disableSecurityPolicyProject: true,
          });
          expect(findPermissionsErrorAlert().props()).toMatchObject({
            variant: 'warning',
            dismissible: false,
            primaryButtonText: 'Retry',
          });
          expect(findPermissionsErrorAlert().text()).toBe(
            "Couldn't check your permissions. You can view policies, but editing is off until your permissions load.",
          );
          expect(Sentry.captureException).toHaveBeenCalledTimes(1);
          expect(createAlert).not.toHaveBeenCalled();
        });

        it('does not tell the user they lack a role', () => {
          expect(findPoliciesList().props('permissionsDenied')).toBe(false);
        });

        it('allows write actions once Retry succeeds', async () => {
          securityPolicyPermissions.mockResolvedValue(allowedResponse);
          findPermissionsErrorAlert().vm.$emit('primary-action');
          await waitForPromises();

          expect(securityPolicyPermissions).toHaveBeenCalledTimes(4);
          expect(findPermissionsErrorAlert().exists()).toBe(false);
          expect(findPoliciesList().props('disableScanPolicyUpdate')).toBe(false);
        });
      });

      it('shows the warning alert without retrying a GraphQL error', async () => {
        const securityPolicyPermissions = jest
          .fn()
          .mockResolvedValue({ errors: [{ message: 'Something went wrong' }] });
        createWrapper({ handlers: { securityPolicyPermissions } });
        await waitForPromises();

        // The alert and Sentry report only happen when no retry is scheduled, so seeing them
        // before any timer runs rules out an app retry (Vue Apollo still resubscribes once).
        expect(findPermissionsErrorAlert().exists()).toBe(true);
        expect(Sentry.captureException).toHaveBeenCalledTimes(1);

        await advanceRetry(10000);

        expect(findPermissionsErrorAlert().exists()).toBe(true);
        expect(findPoliciesList().props('disableScanPolicyUpdate')).toBe(true);
      });
    });
  });

  describe('default', () => {
    beforeEach(async () => {
      createWrapper();
      await waitForPromises();
    });

    it('renders the policies list correctly', () => {
      expect(findPoliciesList().props()).toEqual(
        expect.objectContaining({
          shouldUpdatePolicyList: false,
          hasPolicyProject: false,
          selectedPolicySource: POLICY_SOURCE_OPTIONS.ALL.value,
          selectedPolicyType: POLICY_TYPE_FILTER_OPTIONS.ALL.value,
        }),
      );

      expect(findPoliciesList().props('policiesByType')).toEqual(expectedPolicyList);
    });

    it('renders the policy header correctly', () => {
      expect(findPoliciesHeader().props('hasInvalidPolicies')).toBe(false);
    });

    it('fetches linked SPP items', () => {
      expect(linkedSppItemsResponseSpy).toHaveBeenCalledTimes(1);
    });

    describe('when the security policy project is changed', () => {
      it('updates the policy list', async () => {
        expect(projectSecurityPoliciesSpy).toHaveBeenCalledTimes(1);
        expect(findPoliciesList().props('shouldUpdatePolicyList')).toBe(false);
        expect(findPoliciesList().props('hasPolicyProject')).toBe(false);
        findPoliciesHeader().vm.$emit('update-policy-list', {
          shouldUpdatePolicyList: true,
          hasPolicyProject: true,
        });
        await nextTick();
        expect(findPoliciesList().props('shouldUpdatePolicyList')).toBe(true);
        expect(findPoliciesList().props('hasPolicyProject')).toBe(true);
        expect(projectSecurityPoliciesSpy).toHaveBeenCalledTimes(2);
      });
    });
  });

  it('renders scan execution policies with different sources and same name', async () => {
    const projectSecurityPoliciesWitSameNameSpy = projectSecurityPolicies([
      ...projectPolicyList,
      mockScanExecutionPoliciesWithSameNamesDifferentSourcesResponse[1],
    ]);

    createWrapper({
      handlers: { projectSecurityPolicies: projectSecurityPoliciesWitSameNameSpy },
    });
    await waitForPromises();

    expect(findPoliciesList().props('policiesByType').SCAN_EXECUTION[0].source).toEqual({
      __typename: 'ProjectSecurityPolicySource',
      project: {
        fullPath: 'project/path',
      },
    });

    expect(findPoliciesList().props('policiesByType').SCAN_EXECUTION[1].source).toEqual({
      __typename: 'GroupSecurityPolicySource',
      inherited: true,
      namespace: {
        __typename: 'Namespace',
        id: '1',
        fullPath: 'parent-group-path',
        name: 'parent-group-name',
      },
    });
  });

  describe('when a policy project is linked', () => {
    beforeEach(async () => {
      createWrapper({ assignedPolicyProject: { id: '1' } });

      await nextTick();
    });

    it('renders correctly', () => {
      expect(findPoliciesList().props('hasPolicyProject')).toBe(true);
    });
  });

  describe('network errors', () => {
    beforeEach(async () => {
      const errorHandlers = Object.keys(defaultRequestHandlers).reduce((acc, curr) => {
        acc[curr] = jest.fn().mockRejectedValue();
        return acc;
      }, {});
      createWrapper({ handlers: errorHandlers });
      await waitForPromises();
    });

    it('shows an alert', () => {
      expect(createAlert).toHaveBeenCalledTimes(2);
      expect(createAlert).toHaveBeenCalledWith({
        message: 'Something went wrong, unable to fetch policies',
      });
    });

    it('uses an empty array as the default value', () => {
      expect(findPoliciesList().props()).toEqual(
        expect.objectContaining({
          linkedSppItems: [],
          policiesByType: {
            APPROVAL: [],
            PIPELINE_EXECUTION: [],
            PIPELINE_EXECUTION_SCHEDULE: [],
            SCAN_EXECUTION: [],
            VULNERABILITY_MANAGEMENT: [],
          },
        }),
      );
    });
  });

  describe('group-level policies', () => {
    beforeEach(async () => {
      createWrapper({ provide: { namespaceType: NAMESPACE_TYPES.GROUP } });
      await waitForPromises();
    });

    it('does not fetch linked SPP items', () => {
      expect(linkedSppItemsResponseSpy).toHaveBeenCalledTimes(0);
    });
  });

  describe('invalid policies', () => {
    describe('when there are deprecated properties in scan result policies that are not "type: scan_result_policy"', () => {
      // Setup stays in the test: it asserts the state before the query resolves.
      it('updates "hasInvalidPolicies"', async () => {
        const securityPolicy = projectPolicyList[3];

        const { policyAttributes } = securityPolicy;

        createWrapper({
          handlers: {
            projectSecurityPolicies: projectSecurityPolicies([
              {
                ...securityPolicy,
                policyAttributes: {
                  ...policyAttributes,
                  deprecatedProperties: ['test', 'test1'],
                },
              },
            ]),
          },
        });

        expect(findPoliciesHeader().props('hasInvalidPolicies')).toEqual(false);
        await waitForPromises();
        expect(findPoliciesHeader().props('hasInvalidPolicies')).toEqual(true);
      });
    });

    describe('when there are deprecated properties in scan result policies that are "type: scan_result_policy"', () => {
      beforeEach(async () => {
        createWrapper();

        await waitForPromises();
      });

      it('does not emit that a policy is invalid', () => {
        expect(findPoliciesHeader().props('hasInvalidPolicies')).toEqual(false);
      });
    });
  });

  describe('deprecated custom scan action policies', () => {
    describe('when there are deprecated properties in scan execution policies', () => {
      // Setup stays in the test: it asserts the state before the query resolves.
      it('updates "hasDeprecatedCustomScanPolicies"', async () => {
        const securityPolicy = projectPolicyList[4];

        const { policyAttributes } = securityPolicy;

        createWrapper({
          handlers: {
            projectSecurityPolicies: projectSecurityPolicies([
              {
                ...securityPolicy,
                policyAttributes: {
                  ...policyAttributes,
                  deprecatedProperties: [DEPRECATED_CUSTOM_SCAN_PROPERTY],
                },
              },
            ]),
          },
        });

        expect(findPoliciesHeader().props('hasDeprecatedCustomScanPolicies')).toEqual(false);
        await waitForPromises();
        expect(findPoliciesHeader().props('hasDeprecatedCustomScanPolicies')).toEqual(true);
      });
    });

    describe('when there are no deprecated properties', () => {
      beforeEach(async () => {
        createWrapper();

        await waitForPromises();
      });

      it('does not emit that a policy is invalid', () => {
        expect(findPoliciesHeader().props('hasDeprecatedCustomScanPolicies')).toEqual(false);
      });
    });
  });

  describe('policy list', () => {
    it('loads policy list without scheduled policies', async () => {
      createWrapper();

      await waitForPromises();

      expect(requestHandlers.projectSecurityPolicies).toHaveBeenCalledTimes(1);

      expect(findPoliciesList().props('policiesByType')).toEqual(expectedPolicyList);
    });

    describe('when dependencyFirewallAccess is enabled', () => {
      it('includes DEPENDENCY_FIREWALL in policiesByType', async () => {
        createWrapper({
          provide: {
            features: { dependency_firewall_access: true },
          },
        });

        await waitForPromises();

        expect(findPoliciesList().props('policiesByType')).toEqual({
          ...expectedPolicyList,
          [POLICY_TYPE_FILTER_OPTIONS.DEPENDENCY_FIREWALL.value]: [],
        });
      });

      it('renders DependencyFirewall policy with policyAttributes', async () => {
        createWrapper({
          provide: { features: { dependency_firewall_access: true } },
          handlers: {
            projectSecurityPolicies: projectSecurityPolicies([
              ...projectPolicyList,
              mockProjectDependencyFirewallPolicyList,
            ]),
          },
        });

        await waitForPromises();

        const dependencyFirewallPolicies =
          findPoliciesList().props('policiesByType')[
            POLICY_TYPE_FILTER_OPTIONS.DEPENDENCY_FIREWALL.value
          ];
        expect(dependencyFirewallPolicies).toHaveLength(1);
        expect(dependencyFirewallPolicies[0].type).toBe(DEPENDENCY_FIREWALL_POLICY_TYPE);
        expect(dependencyFirewallPolicies[0].source).toEqual(
          mockProjectDependencyFirewallPolicyList.policyAttributes.source,
        );
      });
    });

    describe('when dependencyFirewallAccess is disabled', () => {
      beforeEach(async () => {
        createWrapper();

        await waitForPromises();
      });

      it('does not include DEPENDENCY_FIREWALL in policiesByType', () => {
        expect(findPoliciesList().props('policiesByType')).not.toHaveProperty(
          POLICY_TYPE_FILTER_OPTIONS.DEPENDENCY_FIREWALL.value,
        );
      });

      it('renders existing policy variants correctly', () => {
        expect(findPoliciesList().props('policiesByType')).toEqual(expectedPolicyList);
      });
    });

    it('loads full policy list', async () => {
      createWrapper();
      await waitForPromises();

      expect(requestHandlers.projectSecurityPolicies).toHaveBeenCalledTimes(1);

      expect(findPoliciesList().props()).toEqual(
        expect.objectContaining({
          shouldUpdatePolicyList: false,
          hasPolicyProject: false,
          selectedPolicySource: POLICY_SOURCE_OPTIONS.ALL.value,
          selectedPolicyType: POLICY_TYPE_FILTER_OPTIONS.ALL.value,
        }),
      );

      expect(findPoliciesList().props('policiesByType')).toEqual(expectedPolicyList);
    });
  });

  describe('filtering policies', () => {
    describe.each`
      emittedType                      | expectedType
      ${'APPROVAL'}                    | ${'APPROVAL_POLICY'}
      ${'SCAN_EXECUTION'}              | ${'SCAN_EXECUTION_POLICY'}
      ${'PIPELINE_EXECUTION'}          | ${'PIPELINE_EXECUTION_POLICY'}
      ${'PIPELINE_EXECUTION_SCHEDULE'} | ${'PIPELINE_EXECUTION_SCHEDULE_POLICY'}
      ${'VULNERABILITY_MANAGEMENT'}    | ${'VULNERABILITY_MANAGEMENT_POLICY'}
      ${'DEPENDENCY_FIREWALL'}         | ${'DEPENDENCY_FIREWALL_POLICY'}
    `('filters policies by type', ({ emittedType, expectedType }) => {
      it('filters policies by type', async () => {
        createWrapper();

        await waitForPromises();

        await findPoliciesList().vm.$emit('update-policy-type', emittedType);

        expect(requestHandlers.projectSecurityPolicies).toHaveBeenNthCalledWith(
          2,
          expect.objectContaining({
            fullPath: namespacePath,
            relationship: POLICY_SOURCE_OPTIONS.ALL.value,
            type: expectedType,
          }),
        );
        expect(findPoliciesList().props('selectedPolicyType')).toBe(emittedType);
      });

      it('sets correct selected from query type', async () => {
        jest.spyOn(urlUtils, 'getParameterByName').mockReturnValue(emittedType.toLowerCase());

        createWrapper({
          provide: {
            features: {
              dependency_firewall_access:
                emittedType === POLICY_TYPE_FILTER_OPTIONS.DEPENDENCY_FIREWALL.value,
            },
          },
        });

        await waitForPromises();

        expect(requestHandlers.projectSecurityPolicies).toHaveBeenCalledWith(
          expect.objectContaining({
            fullPath: namespacePath,
            relationship: POLICY_SOURCE_OPTIONS.ALL.value,
            type: expectedType,
          }),
        );
        expect(findPoliciesList().props('selectedPolicyType')).toBe(emittedType);
      });
    });

    describe('when the query type is dependency_firewall and dependencyFirewallAccess is disabled', () => {
      beforeEach(async () => {
        jest.spyOn(urlUtils, 'getParameterByName').mockReturnValue('dependency_firewall');

        createWrapper({ provide: { features: { dependency_firewall_access: false } } });

        await waitForPromises();
      });

      it('falls back to ALL', () => {
        expect(requestHandlers.projectSecurityPolicies).toHaveBeenCalledWith(
          expect.objectContaining({
            fullPath: namespacePath,
            relationship: POLICY_SOURCE_OPTIONS.ALL.value,
          }),
        );
        expect(requestHandlers.projectSecurityPolicies).not.toHaveBeenCalledWith(
          expect.objectContaining({ type: expect.anything() }),
        );
        expect(findPoliciesList().props('selectedPolicyType')).toBe(
          POLICY_TYPE_FILTER_OPTIONS.ALL.value,
        );
      });
    });
  });

  describe('pagination', () => {
    describe('when policy list emits next-page event', () => {
      beforeEach(async () => {
        createWrapper({
          handlers: {
            projectSecurityPolicies: projectSecurityPolicies(projectPolicyList, {
              ...defaultPageInfo,
              hasNextPage: true,
              endCursor: 'next',
            }),
          },
        });

        await waitForPromises();
      });

      it('fetches next page', async () => {
        expect(findPoliciesList().props('policiesByType')).toEqual(expectedPolicyList);
        expect(findPoliciesList().props('pageInfo').hasNextPage).toBe(true);

        await findPoliciesList().vm.$emit('next-page');

        expect(requestHandlers.projectSecurityPolicies).toHaveBeenNthCalledWith(2, {
          fullPath: namespacePath,
          relationship: POLICY_SOURCE_OPTIONS.ALL.value,
          includeAttributeScopes: true,
          after: 'next',
          before: '',
          first: 50,
        });
      });
    });

    describe('when policy list emits prev-page event', () => {
      beforeEach(async () => {
        createWrapper({
          handlers: {
            projectSecurityPolicies: projectSecurityPolicies(projectPolicyList, {
              ...defaultPageInfo,
              hasPreviousPage: true,
              startCursor: 'previous',
            }),
          },
        });

        await waitForPromises();
      });

      it('fetches previous page', async () => {
        expect(findPoliciesList().props('policiesByType')).toEqual(expectedPolicyList);
        expect(findPoliciesList().props('pageInfo').hasPreviousPage).toBe(true);

        await findPoliciesList().vm.$emit('prev-page');

        expect(requestHandlers.projectSecurityPolicies).toHaveBeenNthCalledWith(2, {
          fullPath: namespacePath,
          relationship: POLICY_SOURCE_OPTIONS.ALL.value,
          includeAttributeScopes: true,
          after: '',
          before: 'previous',
          first: null,
          last: 50,
        });
      });
    });
  });
});
