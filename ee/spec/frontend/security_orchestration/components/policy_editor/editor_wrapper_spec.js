import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import {
  APPROVAL_POLICY_TYPE,
  PIPELINE_EXECUTION_POLICY_TYPE,
  POLICY_TYPE_COMPONENT_OPTIONS,
  SCAN_EXECUTION_POLICY_TYPE,
  VULNERABILITY_MANAGEMENT_POLICY_TYPE,
} from 'ee/security_orchestration/components/constants';
import { SECURITY_POLICY_ACTIONS } from 'ee/security_orchestration/components/policy_editor/constants';
import { goToPolicyMR } from 'ee/security_orchestration/components/policy_editor/utils';
import getSecurityPolicyProjectSub from 'ee/security_orchestration/graphql/queries/security_policy_project_created.subscription.graphql';
import securityPolicyPermissionsQuery from 'ee/security_orchestration/graphql/queries/security_policy_permissions.query.graphql';
import EditorWrapper from 'ee/security_orchestration/components/policy_editor/editor_wrapper.vue';
import DependencyFirewallPolicyEditor from 'ee/security_orchestration/components/policy_editor/dependency_firewall/editor_component.vue';
import PipelineExecutionPolicyEditor from 'ee/security_orchestration/components/policy_editor/pipeline_execution/editor_component.vue';
import ScanExecutionPolicyEditor from 'ee/security_orchestration/components/policy_editor/scan_execution/editor_component.vue';
import ScanResultPolicyEditor from 'ee/security_orchestration/components/policy_editor/scan_result/editor_component.vue';
import VulnerabilityManagementPolicyEditor from 'ee/security_orchestration/components/policy_editor/vulnerability_management/editor_component.vue';
import {
  mockDastScanExecutionManifest,
  mockDastScanExecutionObject,
} from '../../mocks/mock_scan_execution_policy_data';

jest.mock('ee/security_orchestration/components/policy_editor/utils', () => ({
  ...jest.requireActual('ee/security_orchestration/components/policy_editor/utils'),
  goToPolicyMR: jest.fn().mockResolvedValue(),
}));

Vue.use(VueApollo);

describe('EditorWrapper component', () => {
  let wrapper;
  const getSecurityPolicyProjectSubscriptionErrorAsDataHandlerMock = jest.fn().mockResolvedValue({
    data: {
      securityPolicyProjectCreated: {
        project: null,
        status: null,
        errors: ['There was an error', 'error reason'],
      },
    },
  });

  const getSecurityPolicyProjectSubscriptionHandlerMock = jest.fn().mockResolvedValue({
    data: {
      securityPolicyProjectCreated: {
        project: {
          name: 'New security policy project',
          fullPath: 'path/to/new-project',
          id: '01',
          branch: {
            rootRef: 'main',
          },
        },
        status: null,
        errors: [],
      },
    },
  });

  const getSecurityPolicyProjectSubscriptionPartialErrorHandlerMock = jest.fn().mockResolvedValue({
    data: {
      securityPolicyProjectCreated: {
        project: {
          name: 'New security policy project',
          fullPath: 'path/to/new-project',
          id: '01',
          branch: {
            rootRef: 'main',
          },
        },
        status: 'ERROR',
        errors: ['Failed adding users'],
      },
    },
  });

  const defaultProjectPath = 'path/to/project';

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

  let permissionsHandlerMock;

  const findErrorAlert = () => wrapper.findComponentByTestId('error-alert');
  const findPipelineExecutionPolicyEditor = () =>
    wrapper.findComponent(PipelineExecutionPolicyEditor);
  const findScanExecutionPolicyEditor = () => wrapper.findComponent(ScanExecutionPolicyEditor);
  const findScanResultPolicyEditor = () => wrapper.findComponent(ScanResultPolicyEditor);
  const findVulnerabilityManagementPolicyEditor = () =>
    wrapper.findComponent(VulnerabilityManagementPolicyEditor);
  const findDependencyFirewallPolicyEditor = () =>
    wrapper.findComponent(DependencyFirewallPolicyEditor);

  const factory = ({
    propsData = {},
    provide = {},
    subscriptionMock = getSecurityPolicyProjectSubscriptionHandlerMock,
    permissionsHandler = jest
      .fn()
      .mockResolvedValue(mockPermissionsResponse({ modifySecurityPolicy: true })),
  } = {}) => {
    permissionsHandlerMock = permissionsHandler;
    wrapper = shallowMountExtended(EditorWrapper, {
      propsData: {
        selectedPolicy: POLICY_TYPE_COMPONENT_OPTIONS.scanExecution,
        ...propsData,
      },
      provide: {
        namespacePath: defaultProjectPath,
        policyType: undefined,
        ...provide,
      },
      apolloProvider: createMockApollo([
        [getSecurityPolicyProjectSub, subscriptionMock],
        [securityPolicyPermissionsQuery, permissionsHandler],
      ]),
    });
  };

  const createComponent = async (options) => {
    factory(options);
    await waitForPromises();
  };

  describe('when there is no existingPolicy', () => {
    describe('project-level', () => {
      beforeEach(() => createComponent());

      it.each`
        component        | findComponent
        ${'error alert'} | ${findErrorAlert}
      `('does not display the $component', ({ findComponent }) => {
        expect(findComponent().exists()).toBe(false);
      });

      it('renders the policy editor component', () => {
        expect(findScanExecutionPolicyEditor().props('existingPolicy')).toBe(null);
      });

      it('shows an alert when "error" is emitted from the component', async () => {
        const errorMessage = 'test';
        await findScanExecutionPolicyEditor().vm.$emit('error', errorMessage);
        const alert = findErrorAlert();
        expect(alert.exists()).toBe(true);
        expect(alert.props('title')).toBe(errorMessage);
      });

      it('shows an alert with details when multiline "error" is emitted from the component', async () => {
        const errorMessages = 'title\ndetail1';
        await findScanExecutionPolicyEditor().vm.$emit('error', errorMessages);
        const alert = findErrorAlert();
        expect(alert.exists()).toBe(true);
        expect(alert.props('title')).toBe('title');
        expect(alert.text()).toBe('detail1');
      });

      it.each`
        policyType                                               | findComponent                              | selectedPolicyType
        ${POLICY_TYPE_COMPONENT_OPTIONS.pipelineExecution}       | ${findPipelineExecutionPolicyEditor}       | ${PIPELINE_EXECUTION_POLICY_TYPE}
        ${POLICY_TYPE_COMPONENT_OPTIONS.scanExecution}           | ${findScanExecutionPolicyEditor}           | ${SCAN_EXECUTION_POLICY_TYPE}
        ${POLICY_TYPE_COMPONENT_OPTIONS.approval}                | ${findScanResultPolicyEditor}              | ${APPROVAL_POLICY_TYPE}
        ${POLICY_TYPE_COMPONENT_OPTIONS.vulnerabilityManagement} | ${findVulnerabilityManagementPolicyEditor} | ${VULNERABILITY_MANAGEMENT_POLICY_TYPE}
      `(
        'renders the policy editor of type $policyType when selected',
        async ({ findComponent, policyType, selectedPolicyType }) => {
          await createComponent({ propsData: { selectedPolicy: policyType } });
          const component = findComponent();
          expect(component.exists()).toBe(true);
          expect(component.props('isEditing')).toBe(false);
          expect(component.props('selectedPolicyType')).toBe(selectedPolicyType);
        },
      );
    });
  });

  describe('when there is existingPolicy attached', () => {
    beforeEach(async () => {
      await createComponent({
        provide: {
          existingPolicy: mockDastScanExecutionObject,
        },
        subscriptionMock: getSecurityPolicyProjectSubscriptionHandlerMock,
      });
    });

    it('renders the policy editor for editing', () => {
      expect(findScanExecutionPolicyEditor().props('isEditing')).toBe(true);
    });
  });

  describe('security policy permissions', () => {
    const allowedResponse = mockPermissionsResponse({ modifySecurityPolicy: true });
    const serverError = () =>
      Object.assign(new Error('Internal Server Error'), { statusCode: 500 });

    const findPermissionsLoader = () => wrapper.findByTestId('permissions-loader');
    const findPermissionsErrorAlert = () =>
      wrapper.findComponentByTestId('permissions-error-alert');

    const advanceRetry = async (delay) => {
      jest.advanceTimersByTime(delay);
      await waitForPromises();
    };

    beforeEach(() => {
      jest.spyOn(Sentry, 'captureException');
    });

    it('requests the permissions of the namespace', async () => {
      await createComponent();

      expect(permissionsHandlerMock).toHaveBeenCalledWith({ fullPath: defaultProjectPath });
    });

    it('shows the skeleton instead of the editor while the permissions load', () => {
      factory({ permissionsHandler: jest.fn().mockReturnValue(new Promise(() => {})) });

      expect(findPermissionsLoader().exists()).toBe(true);
      expect(findScanExecutionPolicyEditor().exists()).toBe(false);
    });

    it.each`
      createSecurityPolicy | modifySecurityPolicy | disableScanPolicyUpdate
      ${false}             | ${false}             | ${true}
      ${true}              | ${false}             | ${false}
      ${false}             | ${true}              | ${false}
      ${true}              | ${true}              | ${false}
    `(
      'passes disableScanPolicyUpdate $disableScanPolicyUpdate with createSecurityPolicy $createSecurityPolicy and modifySecurityPolicy $modifySecurityPolicy',
      async ({ createSecurityPolicy, modifySecurityPolicy, disableScanPolicyUpdate }) => {
        await createComponent({
          permissionsHandler: jest
            .fn()
            .mockResolvedValue(
              mockPermissionsResponse({ createSecurityPolicy, modifySecurityPolicy }),
            ),
        });

        expect(findPermissionsLoader().exists()).toBe(false);
        expect(findScanExecutionPolicyEditor().props('disableScanPolicyUpdate')).toBe(
          disableScanPolicyUpdate,
        );
      },
    );

    it('treats a namespace the user cannot read as no permission', async () => {
      await createComponent({
        permissionsHandler: jest.fn().mockResolvedValue(mockPermissionsResponse(null)),
      });

      expect(findScanExecutionPolicyEditor().props('disableScanPolicyUpdate')).toBe(true);
    });

    describe('with a server error', () => {
      it('retries and shows the editor once a retry succeeds', async () => {
        const permissionsHandler = jest
          .fn()
          .mockRejectedValueOnce(serverError())
          .mockResolvedValue(allowedResponse);
        await createComponent({ permissionsHandler });

        expect(findPermissionsLoader().exists()).toBe(true);

        await advanceRetry(1000);

        expect(permissionsHandler).toHaveBeenCalledTimes(2);
        expect(findPermissionsLoader().exists()).toBe(false);
        expect(findScanExecutionPolicyEditor().props('disableScanPolicyUpdate')).toBe(false);
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });

      describe('that keeps failing', () => {
        let permissionsHandler;

        beforeEach(async () => {
          permissionsHandler = jest.fn().mockRejectedValue(serverError());
          await createComponent({ permissionsHandler });
          await advanceRetry(1000);
          await advanceRetry(3000);
        });

        it('stops after two retries and shows the warning alert instead of the editor', async () => {
          await advanceRetry(10000);

          expect(permissionsHandler).toHaveBeenCalledTimes(3);
          expect(findPermissionsErrorAlert().props()).toMatchObject({
            variant: 'warning',
            dismissible: false,
            primaryButtonText: 'Retry',
          });
          expect(findPermissionsErrorAlert().text()).toBe(
            "Couldn't check your permissions. Editing is off until your permissions load.",
          );
          expect(findPermissionsLoader().exists()).toBe(false);
          expect(findScanExecutionPolicyEditor().exists()).toBe(false);
          expect(Sentry.captureException).toHaveBeenCalledTimes(1);
        });

        it('shows the editor once Retry succeeds', async () => {
          permissionsHandler.mockResolvedValue(allowedResponse);
          findPermissionsErrorAlert().vm.$emit('primary-action');
          await waitForPromises();

          expect(permissionsHandler).toHaveBeenCalledTimes(4);
          expect(findPermissionsErrorAlert().exists()).toBe(false);
          expect(findScanExecutionPolicyEditor().props('disableScanPolicyUpdate')).toBe(false);
        });
      });
    });

    describe('with a GraphQL error', () => {
      let permissionsHandler;

      beforeEach(async () => {
        permissionsHandler = jest
          .fn()
          .mockResolvedValue({ errors: [{ message: 'Something went wrong' }] });
        await createComponent({ permissionsHandler });
      });

      it('shows the warning alert without retrying', async () => {
        const requestCount = permissionsHandler.mock.calls.length;
        await advanceRetry(4000);

        expect(permissionsHandler).toHaveBeenCalledTimes(requestCount);
        expect(findPermissionsErrorAlert().exists()).toBe(true);
        expect(findScanExecutionPolicyEditor().exists()).toBe(false);
        expect(Sentry.captureException).toHaveBeenCalledTimes(1);
      });
    });

    describe('without permission', () => {
      const permissionsHandler = jest.fn().mockResolvedValue(mockPermissionsResponse({}));

      it.each`
        selectedPolicy                                     | findComponent
        ${POLICY_TYPE_COMPONENT_OPTIONS.pipelineExecution} | ${findPipelineExecutionPolicyEditor}
        ${POLICY_TYPE_COMPONENT_OPTIONS.scanExecution}     | ${findScanExecutionPolicyEditor}
        ${POLICY_TYPE_COMPONENT_OPTIONS.approval}          | ${findScanResultPolicyEditor}
      `(
        'passes disableScanPolicyUpdate to the $selectedPolicy.value editor',
        async ({ selectedPolicy, findComponent }) => {
          await createComponent({ propsData: { selectedPolicy }, permissionsHandler });

          expect(findComponent().props('disableScanPolicyUpdate')).toBe(true);
        },
      );

      it.each`
        selectedPolicy                                           | findComponent
        ${POLICY_TYPE_COMPONENT_OPTIONS.vulnerabilityManagement} | ${findVulnerabilityManagementPolicyEditor}
        ${POLICY_TYPE_COMPONENT_OPTIONS.dependencyFirewall}      | ${findDependencyFirewallPolicyEditor}
      `(
        'does not pass disableScanPolicyUpdate to the $selectedPolicy.value editor, which does not declare the prop',
        async ({ selectedPolicy, findComponent }) => {
          await createComponent({ propsData: { selectedPolicy }, permissionsHandler });

          expect(findComponent().exists()).toBe(true);
          expect(findComponent().attributes('disable-scan-policy-update')).toBeUndefined();
        },
      );
    });
  });

  describe('subscription', () => {
    it('subscribes to the newlyCreatedPolicyProject subscription', async () => {
      await createComponent();
      expect(getSecurityPolicyProjectSubscriptionHandlerMock).toHaveBeenCalledTimes(1);
    });

    it('updates the project when the subscription fulfills with a project', async () => {
      await createComponent({
        provide: {
          namespacePath: 'path/to/namespace',
        },
      });
      await waitForPromises();
      expect(findScanExecutionPolicyEditor().props('errorMessages')).toBe(undefined);
      expect(goToPolicyMR).not.toHaveBeenCalled();
    });

    it('shows the errors when the subscription fails to create due to an SPP already existing with the same name, but not linked', async () => {
      await createComponent({
        subscriptionMock: getSecurityPolicyProjectSubscriptionErrorAsDataHandlerMock,
      });
      await waitForPromises();
      const alert = findErrorAlert();
      expect(alert.exists()).toBe(true);
      expect(alert.props('title')).toBe('There was an error');
      expect(alert.text()).toBe('error reason');
    });

    it('shows the errors when the subscription fails due to a configuration issue', async () => {
      const getSecurityPolicyProjectSubscriptionErrorHandlerMock = jest
        .fn()
        .mockRejectedValue({ message: 'error' });
      await createComponent({
        subscriptionMock: getSecurityPolicyProjectSubscriptionErrorHandlerMock,
      });
      await waitForPromises();
      const alert = findErrorAlert();

      expect(alert.exists()).toBe(true);
      expect(alert.props('title')).toBe('error');
      expect(alert.text()).toBe('');
    });

    it('uses the new security policy project if creating a policy fails the first time', async () => {
      goToPolicyMR.mockRejectedValueOnce([{}]);
      await createComponent();
      await waitForPromises();
      expect(getSecurityPolicyProjectSubscriptionHandlerMock).toHaveBeenCalledTimes(1);
      findScanExecutionPolicyEditor().vm.$emit('save', {
        action: SECURITY_POLICY_ACTIONS.APPEND,
        policy: mockDastScanExecutionManifest,
      });
      await waitForPromises();
      expect(getSecurityPolicyProjectSubscriptionHandlerMock).toHaveBeenCalledTimes(1);
      expect(goToPolicyMR).toHaveBeenCalledTimes(1);
      findScanExecutionPolicyEditor().vm.$emit('save', {
        action: SECURITY_POLICY_ACTIONS.APPEND,
        policy: mockDastScanExecutionManifest,
      });
      await waitForPromises();
      expect(getSecurityPolicyProjectSubscriptionHandlerMock).toHaveBeenCalledTimes(1);
      expect(goToPolicyMR).toHaveBeenCalledTimes(2);
      expect(goToPolicyMR).toHaveBeenCalledWith({
        action: SECURITY_POLICY_ACTIONS.APPEND,
        alerts: [],
        assignedPolicyProject: {
          branch: 'main',
          fullPath: 'path/to/new-project',
          id: '01',
          name: 'New security policy project',
        },
        extraMergeRequestInput: null,
        name: mockDastScanExecutionObject.name,
        namespacePath: defaultProjectPath,
        yamlEditorValue: mockDastScanExecutionManifest,
      });
    });
  });

  describe('when the policy project is created with errors', () => {
    let resolveSubscription;

    beforeEach(async () => {
      const subscriptionMock = jest.fn(
        () =>
          new Promise((resolve) => {
            resolveSubscription = resolve;
          }),
      );
      await createComponent({ subscriptionMock });
    });

    const createPolicyProject = async () => {
      resolveSubscription(await getSecurityPolicyProjectSubscriptionPartialErrorHandlerMock());
      await waitForPromises();
    };

    it('creates the MR and shows the errors on the MR page', async () => {
      findScanExecutionPolicyEditor().vm.$emit('save', {
        action: SECURITY_POLICY_ACTIONS.APPEND,
        policy: mockDastScanExecutionManifest,
      });
      await createPolicyProject();

      expect(goToPolicyMR).toHaveBeenCalledWith(
        expect.objectContaining({
          alerts: [
            {
              id: 'security-policy-project-errors',
              message: 'Failed adding users',
              variant: 'warning',
            },
          ],
          assignedPolicyProject: expect.objectContaining({ fullPath: 'path/to/new-project' }),
        }),
      );
    });

    it('does not carry the errors over when retrying after the MR creation fails', async () => {
      goToPolicyMR.mockRejectedValueOnce(new Error('MR creation failed'));
      findScanExecutionPolicyEditor().vm.$emit('save', {
        action: SECURITY_POLICY_ACTIONS.APPEND,
        policy: mockDastScanExecutionManifest,
      });
      await createPolicyProject();

      findScanExecutionPolicyEditor().vm.$emit('save', {
        action: SECURITY_POLICY_ACTIONS.APPEND,
        policy: mockDastScanExecutionManifest,
      });
      await waitForPromises();

      expect(goToPolicyMR).toHaveBeenCalledTimes(2);
      expect(goToPolicyMR).toHaveBeenLastCalledWith(expect.objectContaining({ alerts: [] }));
    });
  });

  describe('creating an MR with the policy changes', () => {
    describe('without an assigned policy project', () => {
      it('does not make the request to create the MR without an assigned policy project', async () => {
        await createComponent({
          subscriptionMock: getSecurityPolicyProjectSubscriptionErrorAsDataHandlerMock,
        });
        findScanExecutionPolicyEditor().vm.$emit('save', {
          action: SECURITY_POLICY_ACTIONS.APPEND,
          policy: mockDastScanExecutionManifest,
        });
        await waitForPromises();
        expect(goToPolicyMR).not.toHaveBeenCalled();
      });
    });

    describe('existing policy', () => {
      it.each`
        status                            | action
        ${'to update an existing policy'} | ${SECURITY_POLICY_ACTIONS.REPLACE}
        ${'to delete an existing policy'} | ${SECURITY_POLICY_ACTIONS.REMOVE}
      `('makes the request to "goToPolicyMR" $status', async ({ action }) => {
        await createComponent({
          provide: {
            existingPolicy: mockDastScanExecutionObject,
          },
          subscriptionMock: getSecurityPolicyProjectSubscriptionHandlerMock,
        });
        findScanExecutionPolicyEditor().vm.$emit('save', {
          action,
          policy: mockDastScanExecutionManifest,
        });
        await waitForPromises();
        expect(goToPolicyMR).toHaveBeenCalledTimes(1);
        expect(goToPolicyMR).toHaveBeenCalledWith({
          action,
          alerts: [],
          assignedPolicyProject: {
            name: 'New security policy project',
            fullPath: 'path/to/new-project',
            id: '01',
            branch: 'main',
          },
          extraMergeRequestInput: null,
          name: mockDastScanExecutionObject.name,
          namespacePath: defaultProjectPath,
          yamlEditorValue: mockDastScanExecutionManifest,
        });
      });
    });

    describe('compliance framework migration', () => {
      it('passes extra merge request input to goToPolicyMR', async () => {
        await createComponent({
          provide: {
            existingPolicy: mockDastScanExecutionObject,
          },
          subscriptionMock: getSecurityPolicyProjectSubscriptionHandlerMock,
        });
        const extraMergeRequestInput = {
          title: 'test',
          description: 'test',
        };
        findScanExecutionPolicyEditor().vm.$emit('save', {
          action: undefined,
          policy: mockDastScanExecutionManifest,
          extraMergeRequestInput,
        });
        await waitForPromises();
        expect(goToPolicyMR).toHaveBeenCalledTimes(1);
        expect(goToPolicyMR).toHaveBeenCalledWith(
          expect.objectContaining({ extraMergeRequestInput }),
        );
      });
    });

    describe('error handling', () => {
      const createError = (cause) => ({ message: 'There was an error', cause });
      const approverCause = { field: 'actions' };
      const branchesCause = { field: 'branches' };
      const unknownCause = { field: 'unknown' };

      it('passes down an error with the cause of `approvers_ids` and does not display an error', async () => {
        const error = createError([approverCause]);
        goToPolicyMR.mockRejectedValue(error);
        await createComponent();
        await findScanExecutionPolicyEditor().vm.$emit('save', {
          action: SECURITY_POLICY_ACTIONS.APPEND,
          policy: mockDastScanExecutionManifest,
          isRuleMode: true,
        });
        await waitForPromises();
        await nextTick();
        expect(findScanExecutionPolicyEditor().props('errorSources')).toEqual([
          ['action', '0', 'actions', [approverCause]],
        ]);
        expect(findErrorAlert().exists()).toBe(false);
      });

      it('passes down an error with the cause of `action` and does not display an error', async () => {
        const error = createError([approverCause]);
        goToPolicyMR.mockRejectedValue(error);
        await createComponent();
        await findScanExecutionPolicyEditor().vm.$emit('save', {
          action: SECURITY_POLICY_ACTIONS.APPEND,
          policy: mockDastScanExecutionManifest,
          isRuleMode: true,
        });
        await waitForPromises();
        await nextTick();
        expect(findScanExecutionPolicyEditor().props('errorSources')).toEqual([
          ['action', '0', 'actions', [approverCause]],
        ]);
        expect(findErrorAlert().exists()).toBe(false);
      });

      it('passes errors with the cause of `branches` and displays an error', async () => {
        const branchesError = {
          message:
            "Invalid policy YAML\n property '/approval_policy/5/rules/0/branches' is missing required keys: branches ",
          cause: { field: 'branches' },
        };
        goToPolicyMR.mockRejectedValue(branchesError);
        await createComponent();
        await findScanExecutionPolicyEditor().vm.$emit('save', {
          action: SECURITY_POLICY_ACTIONS.APPEND,
          policy: mockDastScanExecutionManifest,
        });
        await waitForPromises();
        expect(findScanExecutionPolicyEditor().props('errorSources')).toEqual([
          ['rules', '0', 'branches'],
        ]);
        const alert = findErrorAlert();
        expect(alert.exists()).toBe(true);
        expect(alert.props('title')).toBe('Invalid policy YAML');
        expect(alert.text()).toBe(
          "property '/approval_policy/5/rules/0/branches' is missing required keys: branches",
        );
      });

      it('does not pass down an error with an unknown cause and displays an error', async () => {
        goToPolicyMR.mockRejectedValue(createError([unknownCause]));
        await createComponent();
        await findScanExecutionPolicyEditor().vm.$emit('save', {
          action: SECURITY_POLICY_ACTIONS.APPEND,
          policy: mockDastScanExecutionManifest,
        });
        await waitForPromises();
        expect(findScanExecutionPolicyEditor().props('errorSources')).toEqual([]);
        const alert = findErrorAlert();
        expect(alert.exists()).toBe(true);
        expect(alert.props('title')).toBe('There was an error');
        expect(alert.text()).toBe('');
      });

      it('clears errorSources when a new save is initiated after a previous failure', async () => {
        const timeWindowError = {
          message:
            "Invalid policy\nSchedule time window value exceeds the maximum allowed duration of approximately 30 days\nproperty '/pipeline_execution_schedule_policy/0/schedules/0/time_window/value' is invalid",
          cause: [{ field: 'time_window', index: 0 }],
        };
        goToPolicyMR.mockRejectedValueOnce(timeWindowError);
        await createComponent();

        findScanExecutionPolicyEditor().vm.$emit('save', {
          action: SECURITY_POLICY_ACTIONS.APPEND,
          policy: mockDastScanExecutionManifest,
        });
        await waitForPromises();

        expect(findScanExecutionPolicyEditor().props('errorSources')).toEqual([
          ['schedules', '0', 'time_window'],
        ]);

        findScanExecutionPolicyEditor().vm.$emit('save', {
          action: SECURITY_POLICY_ACTIONS.APPEND,
          policy: mockDastScanExecutionManifest,
        });
        await nextTick();

        expect(findScanExecutionPolicyEditor().props('errorSources')).toEqual([]);
      });

      it('handles mixed errors', async () => {
        const error = createError([approverCause, branchesCause, unknownCause]);
        goToPolicyMR.mockRejectedValue(error);
        await createComponent();
        await findScanExecutionPolicyEditor().vm.$emit('save', {
          action: SECURITY_POLICY_ACTIONS.APPEND,
          policy: mockDastScanExecutionManifest,
          isRuleMode: true,
        });
        await waitForPromises();
        expect(findScanExecutionPolicyEditor().props('errorSources')).toEqual([
          ['action', '0', 'actions', [approverCause]],
        ]);
        const alert = findErrorAlert();
        expect(alert.exists()).toBe(true);
        expect(alert.props('title')).toBe('There was an error');
        expect(alert.text()).toBe('');
      });
    });
  });
});
