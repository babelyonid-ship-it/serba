import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlEmptyState, GlAlert, GlSprintf } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import waitForPromises from 'helpers/wait_for_promises';
import { stubComponent } from 'helpers/stub_component';
import createMockApollo from 'helpers/mock_apollo_helper';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import { createAlert } from '~/alert';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import WorkloadDetailsDrawer from '~/kubernetes_dashboard/components/workload_details_drawer.vue';
import KubernetesOverview from '~/environments/environment_details/components/kubernetes/kubernetes_overview.vue';
import KubernetesStatusBar from '~/environments/environment_details/components/kubernetes/kubernetes_status_bar.vue';
import KubernetesAgentInfo from '~/environments/environment_details/components/kubernetes/kubernetes_agent_info.vue';
import KubernetesTabs from '~/environments/environment_details/components/kubernetes/kubernetes_tabs.vue';
import DeletePodModal from '~/environments/environment_details/components/kubernetes/delete_pod_modal.vue';
import { k8sResourceType } from '~/environments/graphql/resolvers/kubernetes/constants';
import { mockPodsTableItems } from 'jest/kubernetes_dashboard/graphql/mock_data';
import {
  FLUX_RECONCILE_ACTION,
  FLUX_SUSPEND_ACTION,
  FLUX_RESUME_ACTION,
} from '~/environments/constants';
import { agent, kubernetesNamespace } from '../../../graphql/mock_data';
import { mockKasTunnelUrl, fluxResourceStatus, fluxKustomization } from '../../../mock_data';

Vue.use(VueApollo);
jest.mock('~/alert');

describe('~/environments/environment_details/components/kubernetes/kubernetes_overview.vue', () => {
  let wrapper;

  const defaultProps = {
    environmentName: 'production',
    environmentId: '1',
    kubernetesNamespace,
  };

  const provide = {
    kasTunnelUrl: mockKasTunnelUrl,
    projectPath: 'path/to/project',
  };

  const configuration = {
    basePath: provide.kasTunnelUrl.replace(/\/$/, ''),
    headers: {
      'GitLab-Agent-Id': '1',
      'Content-Type': 'application/json',
      Accept: 'application/json',
    },
    credentials: 'include',
  };

  const kustomizationResourcePath =
    'kustomize.toolkit.fluxcd.io/v1/namespaces/my-namespace/kustomizations/app';

  const toggleDetailsDrawerSpy = jest.fn();
  const closeDetailsDrawerSpy = jest.fn();

  let updateFluxResourceMutationMock;
  let fluxKustomizationQuery;
  let fluxHelmReleaseQuery;

  const createApolloProvider = () => {
    const mockResolvers = {
      Query: {
        fluxKustomization: fluxKustomizationQuery,
        fluxHelmRelease: fluxHelmReleaseQuery,
      },
      Mutation: {
        updateFluxResource: updateFluxResourceMutationMock,
      },
    };

    return createMockApollo([], mockResolvers);
  };

  const createWrapper = ({
    clusterAgent = agent,
    fluxResourcePath = kustomizationResourcePath,
    apolloProvider = createApolloProvider(),
  } = {}) => {
    return shallowMount(KubernetesOverview, {
      provide,
      propsData: {
        ...defaultProps,
        clusterAgent,
        fluxResourcePath,
      },
      apolloProvider,
      stubs: {
        GlSprintf,
        WorkloadDetailsDrawer: stubComponent(WorkloadDetailsDrawer, {
          methods: { toggle: toggleDetailsDrawerSpy, close: closeDetailsDrawerSpy },
        }),
      },
    });
  };

  const findAgentInfo = () => wrapper.findComponent(KubernetesAgentInfo);
  const findKubernetesStatusBar = () => wrapper.findComponent(KubernetesStatusBar);
  const findKubernetesTabs = () => wrapper.findComponent(KubernetesTabs);
  const findEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findAlert = () => wrapper.findComponent(GlAlert);
  const findWorkloadDetailsDrawer = () => wrapper.findComponent(WorkloadDetailsDrawer);
  const findDeletePodModal = () => wrapper.findComponent(DeletePodModal);

  const itemHasAction = (action) => {
    const { lastCall } = toggleDetailsDrawerSpy.mock;
    const itemActions = lastCall?.[0]?.actions;
    return Array.isArray(itemActions) && itemActions.includes(action);
  };

  beforeEach(() => {
    updateFluxResourceMutationMock = jest.fn().mockResolvedValue({ errors: [] });
    fluxKustomizationQuery = jest.fn().mockReturnValue({});
    fluxHelmReleaseQuery = jest.fn().mockReturnValue({});
  });

  describe('when the agent data is present', () => {
    it('renders kubernetes agent info', () => {
      wrapper = createWrapper();

      expect(findAgentInfo().props('clusterAgent')).toEqual(agent);
    });

    it('renders kubernetes tabs', () => {
      wrapper = createWrapper();

      expect(findKubernetesTabs().props()).toMatchObject({
        namespace: kubernetesNamespace,
        configuration,
        value: k8sResourceType.k8sPods,
        fluxKustomization: {},
      });
    });

    it('renders kubernetes status bar', () => {
      wrapper = createWrapper();

      expect(findKubernetesStatusBar().props()).toEqual({
        clusterHealthStatus: '',
        configuration,
        environmentName: defaultProps.environmentName,
        fluxResourcePath: kustomizationResourcePath,
        fluxNamespace: '',
        namespace: kubernetesNamespace,
        resourceType: k8sResourceType.k8sPods,
        fluxApiError: '',
        fluxResourceStatus: { conditions: [] },
      });
    });

    describe('Kubernetes health status', () => {
      beforeEach(() => {
        wrapper = createWrapper();
      });

      describe.each(['', 'success'])(
        'when receives cluster state update event "%s" from tabs',
        (clusterState) => {
          beforeEach(async () => {
            findKubernetesTabs().vm.$emit('update-cluster-state', clusterState);
            await nextTick();
          });

          it('sets cluster `clusterHealthStatus` status', () => {
            expect(findKubernetesStatusBar().props('clusterHealthStatus')).toBe(clusterState);
          });
        },
      );
    });

    describe('Flux resource', () => {
      describe('when no flux resource path is provided', () => {
        beforeEach(() => {
          wrapper = createWrapper({ fluxResourcePath: '' });
        });

        it("doesn't request Kustomizations and HelmReleases", () => {
          expect(fluxKustomizationQuery).not.toHaveBeenCalled();
          expect(fluxHelmReleaseQuery).not.toHaveBeenCalled();
        });

        it('provides empty `fluxResourceStatus` to KubernetesStatusBar', () => {
          expect(findKubernetesStatusBar().props('fluxResourceStatus')).toEqual({ conditions: [] });
        });

        it('provides empty `fluxKustomization` to KubernetesTabs', () => {
          expect(findKubernetesTabs().props('fluxKustomization')).toEqual({});
        });
      });

      describe('when flux resource path is provided', () => {
        describe('if the provided resource is a Kustomization', () => {
          beforeEach(() => {
            wrapper = createWrapper({ fluxResourcePath: kustomizationResourcePath });
          });

          it('requests the Kustomization resource status', () => {
            expect(fluxKustomizationQuery).toHaveBeenCalledWith(
              {},
              expect.objectContaining({
                configuration,
                fluxResourcePath: kustomizationResourcePath,
              }),
              expect.any(Object),
              expect.any(Object),
            );
          });

          it("doesn't request HelmRelease resource status", () => {
            expect(fluxHelmReleaseQuery).not.toHaveBeenCalled();
          });
        });

        describe('if the provided resource is a helmRelease', () => {
          const helmResourcePath =
            'helm.toolkit.fluxcd.io/v2beta1/namespaces/my-namespace/helmreleases/app';

          beforeEach(() => {
            createWrapper({ fluxResourcePath: helmResourcePath });
          });

          it('requests the HelmRelease resource status', () => {
            expect(fluxHelmReleaseQuery).toHaveBeenCalledWith(
              {},
              expect.objectContaining({
                configuration,
                fluxResourcePath: helmResourcePath,
              }),
              expect.any(Object),
              expect.any(Object),
            );
          });

          it("doesn't request Kustomization resource status", () => {
            expect(fluxKustomizationQuery).not.toHaveBeenCalled();
          });
        });

        describe('with Flux Kustomizations available', () => {
          beforeEach(async () => {
            fluxKustomizationQuery = jest.fn().mockReturnValue(fluxKustomization);
            wrapper = createWrapper({
              apolloProvider: createApolloProvider(),
            });
            await waitForPromises();
          });
          it('provides correct `fluxResourceStatus` to KubernetesStatusBar', () => {
            expect(findKubernetesStatusBar().props('fluxResourceStatus')).toEqual({
              conditions: fluxResourceStatus,
            });
          });

          it('provides correct `fluxNamespace` to KubernetesStatusBar', () => {
            expect(findKubernetesStatusBar().props('fluxNamespace')).toBe(
              fluxKustomization.metadata.namespace,
            );
          });

          it('provides correct `fluxKustomization` to KubernetesTabs', () => {
            expect(findKubernetesTabs().props('fluxKustomization')).toEqual(fluxKustomization);
          });
        });

        describe('when Flux API errored', () => {
          const error = new Error('Error from the cluster_client API');

          beforeEach(async () => {
            fluxKustomizationQuery = jest.fn().mockRejectedValueOnce(error);
            fluxHelmReleaseQuery = jest.fn().mockRejectedValueOnce(error);
            wrapper = createWrapper({
              apolloProvider: createApolloProvider(),
              fluxResourcePath:
                'kustomize.toolkit.fluxcd.io/v1/namespaces/my-namespace/kustomizations/app',
            });
            await waitForPromises();
          });

          it('provides api error to KubernetesStatusBar', () => {
            expect(findKubernetesStatusBar().props('fluxApiError')).toEqual(error.message);
          });
        });
      });
    });

    describe('resource details drawer', () => {
      beforeEach(() => {
        wrapper = createWrapper();
      });

      it('renders workload-details-drawer', () => {
        expect(findWorkloadDetailsDrawer().props('configuration')).toEqual(configuration);
      });

      describe('when receives select-item event from the tabs', () => {
        beforeEach(() => {
          findKubernetesTabs().vm.$emit('select-item', mockPodsTableItems[0]);
        });

        it('toggles the details drawer', () => {
          expect(toggleDetailsDrawerSpy).toHaveBeenCalledWith(mockPodsTableItems[0], undefined);
        });
      });

      describe('when receives show-flux-resource-details event from the status bar', () => {
        beforeEach(async () => {
          fluxKustomizationQuery = jest.fn().mockReturnValue(fluxKustomization);
          wrapper = createWrapper({
            fluxResourcePath: kustomizationResourcePath,
            apolloProvider: createApolloProvider(),
          });
          await waitForPromises();

          findKubernetesStatusBar().vm.$emit('show-flux-resource-details', 'actions');
        });

        it('toggles the details drawer', () => {
          const selectedItem = {
            name: fluxKustomization.metadata.name,
            namespace: fluxKustomization.metadata.namespace,
            status: 'reconciled',
            labels: fluxKustomization.metadata.labels,
            annotations: fluxKustomization.metadata.annotations,
            kind: fluxKustomization.kind,
            spec: fluxKustomization.spec,
            fullStatus: fluxKustomization.status.conditions,
            actions: [FLUX_RECONCILE_ACTION, FLUX_SUSPEND_ACTION],
          };

          expect(toggleDetailsDrawerSpy).toHaveBeenCalledWith(selectedItem, 'actions');
        });
      });
    });

    describe('flux actions', () => {
      const { bindInternalEventDocument } = useMockInternalEventsTracking();

      it('contains reconcile action for the Flux resource', async () => {
        fluxKustomizationQuery = jest.fn().mockReturnValue(fluxKustomization);
        wrapper = createWrapper({
          apolloProvider: createApolloProvider(),
          fluxResourcePath: kustomizationResourcePath,
        });
        await waitForPromises();

        findKubernetesStatusBar().vm.$emit('show-flux-resource-details', fluxKustomization);
        await nextTick();

        expect(itemHasAction(FLUX_RECONCILE_ACTION)).toBe(true);
      });

      it("contains suspend action for the Flux resource if it's not already suspended", async () => {
        fluxKustomizationQuery = jest.fn().mockReturnValue(fluxKustomization);
        wrapper = createWrapper({
          apolloProvider: createApolloProvider(),
          fluxResourcePath: kustomizationResourcePath,
        });
        await waitForPromises();

        findKubernetesStatusBar().vm.$emit('show-flux-resource-details', fluxKustomization);
        await nextTick();

        expect(itemHasAction(FLUX_SUSPEND_ACTION)).toBe(true);
        expect(itemHasAction(FLUX_RESUME_ACTION)).toBe(false);
      });

      it('contains resume action for the Flux resource if it is already suspended', async () => {
        const suspendedKustomization = {
          ...fluxKustomization,
          spec: {
            ...fluxKustomization.spec,
            suspend: true,
          },
        };
        fluxKustomizationQuery = jest.fn().mockReturnValue(suspendedKustomization);
        wrapper = createWrapper({
          apolloProvider: createApolloProvider(),
          fluxResourcePath: kustomizationResourcePath,
        });
        await waitForPromises();

        findKubernetesStatusBar().vm.$emit('show-flux-resource-details', suspendedKustomization);
        await nextTick();

        expect(itemHasAction(FLUX_SUSPEND_ACTION)).toBe(false);
        expect(itemHasAction(FLUX_RESUME_ACTION)).toBe(true);
      });

      const fluxReconcileUpdateData = {
        path: '/metadata/annotations',
        value: { 'reconcile.fluxcd.io/requestedAt': new Date() },
      };

      describe.each`
        action              | event                                  | updateData
        ${'flux-reconcile'} | ${'click_trigger_flux_reconciliation'} | ${fluxReconcileUpdateData}
        ${'flux-suspend'}   | ${'click_trigger_flux_suspend'}        | ${{ path: '/spec/suspend', value: true }}
        ${'flux-resume'}    | ${'click_trigger_flux_resume'}         | ${{ path: '/spec/suspend', value: false }}
      `('with $action action', ({ action, event, updateData }) => {
        describe('when successful', () => {
          beforeEach(async () => {
            fluxKustomizationQuery = jest.fn().mockReturnValue(fluxKustomization);
            updateFluxResourceMutationMock = jest.fn().mockResolvedValue({ errors: [] });
            wrapper = createWrapper({
              apolloProvider: createApolloProvider(),
              fluxResourcePath: kustomizationResourcePath,
            });
            await waitForPromises();

            findKubernetesStatusBar().vm.$emit('show-flux-resource-details', fluxKustomization);
            await nextTick();
            findWorkloadDetailsDrawer().vm.$emit(action, fluxKustomization);
          });

          it(`tracks '${event}' event`, () => {
            const { trackEventSpy } = bindInternalEventDocument(wrapper.element);
            expect(trackEventSpy).toHaveBeenCalledWith(event, {}, undefined);
          });

          it('calls the mutation', () => {
            const body = JSON.stringify([
              {
                op: 'replace',
                ...updateData,
              },
            ]);

            expect(updateFluxResourceMutationMock).toHaveBeenCalledWith(
              {},
              {
                configuration,
                fluxResourcePath: kustomizationResourcePath,
                data: body,
              },
              expect.anything(),
              expect.anything(),
            );
          });

          it('does not close the details drawer before the mutation resolves', () => {
            expect(closeDetailsDrawerSpy).not.toHaveBeenCalled();
          });

          describe('when the mutation has resolved', () => {
            beforeEach(async () => {
              await waitForPromises();
            });

            it('closes the details drawer', () => {
              expect(closeDetailsDrawerSpy).toHaveBeenCalledTimes(1);
            });
          });
        });

        describe('when errored', () => {
          const errorMessage = 'kustomizations "my-app" is forbidden';

          beforeEach(async () => {
            fluxKustomizationQuery = jest.fn().mockReturnValue(fluxKustomization);
            updateFluxResourceMutationMock = jest
              .fn()
              .mockResolvedValue({ errors: [errorMessage] });
            wrapper = createWrapper({
              apolloProvider: createApolloProvider(),
              fluxResourcePath: kustomizationResourcePath,
            });
            await waitForPromises();

            findKubernetesStatusBar().vm.$emit('show-flux-resource-details', fluxKustomization);
            await nextTick();
            findWorkloadDetailsDrawer().vm.$emit(action, fluxKustomization);
            await waitForPromises();
          });

          it(`tracks '${event}' event`, () => {
            const { trackEventSpy } = bindInternalEventDocument(wrapper.element);
            expect(trackEventSpy).toHaveBeenCalledWith(event, {}, undefined);
          });

          it('shows error alert', () => {
            expect(createAlert).toHaveBeenCalledWith({
              message: `Error: ${errorMessage}`,
              variant: 'danger',
            });
          });
        });
      });

      describe.each`
        state               | annotations                       | updateData                                                                               | updated
        ${'no annotations'} | ${{}}                             | ${fluxReconcileUpdateData}                                                               | ${'the annotations'}
        ${'annotations'}    | ${{ 'some-annotation': 'value' }} | ${{ path: '/metadata/annotations/reconcile.fluxcd.io~1requestedAt', value: new Date() }} | ${'the requestedAt field'}
      `(
        'when it receives flux-reconcile event and the resource has $state',
        ({ annotations, updateData, updated }) => {
          beforeEach(async () => {
            const kustomization = {
              ...fluxKustomization,
              metadata: { ...fluxKustomization.metadata, annotations },
            };
            fluxKustomizationQuery = jest.fn().mockReturnValue(kustomization);

            wrapper = createWrapper({
              apolloProvider: createApolloProvider(),
              fluxResourcePath: kustomizationResourcePath,
            });
            await waitForPromises();

            findKubernetesStatusBar().vm.$emit('show-flux-resource-details', fluxKustomization);
            await nextTick();
            findWorkloadDetailsDrawer().vm.$emit('flux-reconcile', fluxKustomization);
            await waitForPromises();
          });

          it(`updates ${updated}`, () => {
            const body = JSON.stringify([
              {
                op: 'replace',
                ...updateData,
              },
            ]);

            expect(updateFluxResourceMutationMock).toHaveBeenCalledWith(
              {},
              {
                configuration,
                fluxResourcePath: kustomizationResourcePath,
                data: body,
              },
              expect.anything(),
              expect.anything(),
            );
          });
        },
      );
    });

    describe('pod delete modal', () => {
      beforeEach(() => {
        wrapper = createWrapper();
      });

      it('is rendered with correct props', () => {
        const agentId = getIdFromGraphQLId(agent.id).toString();
        expect(findDeletePodModal().props()).toEqual({
          pod: {},
          configuration,
          agentId,
          environmentId: '1',
        });
      });

      describe('when emitted from the tabs', () => {
        const podToDelete = mockPodsTableItems[0];

        beforeEach(async () => {
          findKubernetesTabs().vm.$emit('delete-pod', podToDelete);
          await nextTick();
        });

        it('provides correct pod', () => {
          expect(findDeletePodModal().props('pod')).toEqual(podToDelete);
        });
      });

      describe('when emitted from the details drawer', () => {
        const podToDelete = mockPodsTableItems[1];

        beforeEach(async () => {
          findKubernetesTabs().vm.$emit('show-resource-details', mockPodsTableItems[1]);
          await nextTick();
          findWorkloadDetailsDrawer().vm.$emit('delete-pod', podToDelete);
          await nextTick();
        });

        it('provides correct pod', () => {
          expect(findDeletePodModal().props('pod')).toEqual(podToDelete);
        });
      });

      it('does not close the details drawer before a pod is deleted', () => {
        expect(closeDetailsDrawerSpy).not.toHaveBeenCalled();
      });

      describe('when pod is deleted', () => {
        beforeEach(async () => {
          findDeletePodModal().vm.$emit('pod-deleted');
          await nextTick();
        });

        it('closes the details drawer', () => {
          expect(closeDetailsDrawerSpy).toHaveBeenCalledTimes(1);
        });
      });
    });

    describe('on child component error', () => {
      beforeEach(() => {
        wrapper = createWrapper();
      });

      it.each([
        [findKubernetesTabs, 'cluster-error'],
        [findKubernetesStatusBar, 'error'],
      ])('shows alert with the error message', async (findFunc, emittedError) => {
        const error = 'Error message from pods';

        findFunc().vm.$emit(emittedError, error);
        await nextTick();

        expect(findAlert().text()).toBe(error);
      });
    });
  });

  describe('when there is no cluster agent data', () => {
    beforeEach(() => {
      wrapper = createWrapper({ clusterAgent: null, fluxResourcePath: '' });
    });

    it('renders empty state component', () => {
      expect(findEmptyState().props()).toMatchObject({
        title: 'No Kubernetes clusters configured',
        primaryButtonText: 'Get started',
        primaryButtonLink: '/help/ci/environments/kubernetes_dashboard',
      });
    });

    it("doesn't render Kubernetes related components", () => {
      expect(findAgentInfo().exists()).toBe(false);
      expect(findKubernetesStatusBar().exists()).toBe(false);
      expect(findKubernetesTabs().exists()).toBe(false);
    });
  });
});
