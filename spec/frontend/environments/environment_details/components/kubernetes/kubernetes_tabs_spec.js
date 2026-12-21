import { nextTick } from 'vue';
import { shallowMount } from '@vue/test-utils';
import { GlTabs } from '@gitlab/ui';
import KubernetesTabs from '~/environments/environment_details/components/kubernetes/kubernetes_tabs.vue';
import KubernetesPods from '~/environments/environment_details/components/kubernetes/kubernetes_pods.vue';
import KubernetesServices from '~/environments/environment_details/components/kubernetes/kubernetes_services.vue';
import KubernetesSummary from '~/environments/environment_details/components/kubernetes/kubernetes_summary.vue';
import { k8sResourceType } from '~/environments/graphql/resolvers/kubernetes/constants';
import { mockKasTunnelUrl, fluxKustomization } from 'jest/environments/mock_data';
import { mockPodsTableItems } from 'jest/kubernetes_dashboard/graphql/mock_data';

describe('~/environments/environment_details/components/kubernetes/kubernetes_tabs.vue', () => {
  let wrapper;

  const namespace = 'my-kubernetes-namespace';
  const configuration = {
    basePath: mockKasTunnelUrl,
    baseOptions: {
      headers: { 'GitLab-Agent-Id': '1' },
    },
  };

  const findTabs = () => wrapper.findComponent(GlTabs);
  const findKubernetesPods = () => wrapper.findComponent(KubernetesPods);
  const findKubernetesServices = () => wrapper.findComponent(KubernetesServices);
  const findKubernetesSummary = () => wrapper.findComponent(KubernetesSummary);

  const createWrapper = ({
    activeTab = k8sResourceType.k8sPods,
    k8sTreeViewEnabled = false,
  } = {}) => {
    wrapper = shallowMount(KubernetesTabs, {
      provide: {
        glFeatures: { k8sTreeView: k8sTreeViewEnabled },
      },
      propsData: { configuration, namespace, fluxKustomization, value: activeTab },
    });
  };

  describe('mounted', () => {
    describe('when `k8sTreeView feature flag is enabled', () => {
      beforeEach(() => {
        createWrapper({ k8sTreeViewEnabled: true });
      });

      it('shows tabs', () => {
        expect(findTabs().exists()).toBe(true);
      });

      it('renders pods tab', () => {
        expect(findKubernetesPods().props()).toEqual({ namespace, configuration });
      });

      it('renders services tab', () => {
        expect(findKubernetesServices().props()).toEqual({ namespace, configuration });
      });

      it('renders summary tab', () => {
        expect(findKubernetesSummary().props()).toEqual({
          namespace,
          configuration,
          fluxKustomization,
        });
      });
    });

    it('renders summary tab if the feature flag is disabled', () => {
      createWrapper();

      expect(findKubernetesSummary().exists()).toBe(false);
    });
  });

  describe('active tab tracking', () => {
    describe('when `k8sTreeView feature flag is enabled', () => {
      const summaryTab = 'summary';

      describe.each([
        [k8sResourceType.k8sPods, 1, 2, k8sResourceType.k8sServices],
        [k8sResourceType.k8sServices, 2, 1, k8sResourceType.k8sPods],
        [summaryTab, 0, 2, k8sResourceType.k8sServices],
        // eslint-disable-next-line max-params
      ])('when activeTab is %s', (activeTab, tabIndex, newTabIndex, newActiveTab) => {
        beforeEach(() => {
          createWrapper({ k8sTreeViewEnabled: true, activeTab });
        });

        it('activates the right tab', () => {
          const tabsComponent = findTabs();
          expect(tabsComponent.props('value')).toBe(tabIndex);
        });

        describe('when switching to another tab', () => {
          beforeEach(async () => {
            findTabs().vm.$emit('input', newTabIndex);
            await nextTick();
          });

          it('emits the new tab name', () => {
            expect(wrapper.emitted('input')).toEqual([[newActiveTab]]);
          });
        });
      });
    });

    describe('when `k8sTreeView feature flag is disabled', () => {
      describe.each([
        [k8sResourceType.k8sPods, 0, 1, k8sResourceType.k8sServices],
        [k8sResourceType.k8sServices, 1, 0, k8sResourceType.k8sPods],
        // eslint-disable-next-line max-params
      ])('when activeTab is %s', (activeTab, tabIndex, newTabIndex, newActiveTab) => {
        beforeEach(async () => {
          createWrapper({ activeTab });
          await nextTick();
          await nextTick();
        });

        it('activates the right tab', () => {
          const tabsComponent = findTabs();
          expect(tabsComponent.props('value')).toBe(tabIndex);
        });

        describe('when switching to another tab', () => {
          beforeEach(async () => {
            findTabs().vm.$emit('input', newTabIndex);
            await nextTick();
          });

          it('emits the new tab name', () => {
            expect(wrapper.emitted('input')).toEqual([[newActiveTab]]);
          });
        });
      });
    });
  });

  describe('services tab', () => {
    beforeEach(() => {
      createWrapper();
    });

    describe('when the services component emits a cluster error', () => {
      const errorMessage = 'Error from the cluster_client API';

      beforeEach(() => {
        findKubernetesServices().vm.$emit('cluster-error', errorMessage);
      });

      it('emits a cluster error event', () => {
        expect(wrapper.emitted('cluster-error')).toEqual([[errorMessage]]);
      });
    });
  });

  describe('pods tab', () => {
    beforeEach(() => {
      createWrapper();
    });

    describe('when the pods component emits a cluster state update', () => {
      beforeEach(() => {
        findKubernetesPods().vm.$emit('update-cluster-state', 'needs-attention');
      });

      it('emits cluster state event', () => {
        expect(wrapper.emitted('update-cluster-state')[0]).toEqual(['needs-attention']);
      });

      describe('and then emits another cluster state update', () => {
        beforeEach(() => {
          findKubernetesPods().vm.$emit('update-cluster-state', 'success');
        });

        it('emits the new cluster state event after the first one', () => {
          expect(wrapper.emitted('update-cluster-state')[1]).toEqual(['success']);
        });
      });
    });

    describe('when the pods component emits select-item', () => {
      beforeEach(() => {
        findKubernetesPods().vm.$emit('select-item', mockPodsTableItems[0]);
      });

      it('emits select-item event', () => {
        expect(wrapper.emitted('select-item')).toEqual([[mockPodsTableItems[0]]]);
      });
    });

    describe('when the pods component emits a cluster error', () => {
      const errorMessage = 'Error from the cluster_client API';

      beforeEach(() => {
        findKubernetesPods().vm.$emit('cluster-error', errorMessage);
      });

      it('emits a cluster error event', () => {
        expect(wrapper.emitted('cluster-error')).toEqual([[errorMessage]]);
      });
    });

    it('does not emit delete pod event before the pods component emits it', () => {
      expect(wrapper.emitted('delete-pod')).toBeUndefined();
    });

    describe('when the pods component emits delete-pod', () => {
      beforeEach(() => {
        findKubernetesPods().vm.$emit('delete-pod', mockPodsTableItems[0]);
      });

      it('emits delete pod event', () => {
        expect(wrapper.emitted('delete-pod')).toEqual([[mockPodsTableItems[0]]]);
      });
    });
  });
});
