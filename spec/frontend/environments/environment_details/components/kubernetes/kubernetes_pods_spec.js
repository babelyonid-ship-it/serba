import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlLoadingIcon, GlTab, GlSearchBoxByType, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import KubernetesPods from '~/environments/environment_details/components/kubernetes/kubernetes_pods.vue';
import WorkloadStats from '~/kubernetes_dashboard/components/workload_stats.vue';
import WorkloadTable from '~/kubernetes_dashboard/components/workload_table.vue';
import { useFakeDate } from 'helpers/fake_date';
import { mockKasTunnelUrl } from 'jest/environments/mock_data';
import {
  k8sPodsMock,
  mockPodStats,
  mockPodsTableItems,
} from 'jest/kubernetes_dashboard/graphql/mock_data';

Vue.use(VueApollo);

describe('~/environments/environment_details/components/kubernetes/kubernetes_pods.vue', () => {
  let wrapper;

  const namespace = 'my-kubernetes-namespace';
  const configuration = {
    basePath: mockKasTunnelUrl,
    baseOptions: {
      headers: { 'GitLab-Agent-Id': '1' },
    },
  };

  const resetPaginationSpy = jest.fn();

  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findTab = () => wrapper.findComponent(GlTab);
  const findWorkloadStats = () => wrapper.findComponent(WorkloadStats);
  const findWorkloadTable = () => wrapper.findComponent(WorkloadTable);
  const findSearchBox = () => wrapper.findComponent(GlSearchBoxByType);
  const findFilteredMessage = () => wrapper.findByTestId('pods-filtered-message');

  const createApolloProvider = () => {
    const mockResolvers = {
      Query: {
        k8sPods: jest.fn().mockReturnValue(k8sPodsMock),
      },
    };

    return createMockApollo([], mockResolvers);
  };

  const createWrapper = (apolloProvider = createApolloProvider()) => {
    wrapper = shallowMountExtended(KubernetesPods, {
      propsData: { namespace, configuration },
      apolloProvider,
      stubs: {
        GlTab: stubComponent(GlTab, { template: '<div><slot name="title" /><slot /></div>' }),
        GlSprintf,
        WorkloadTable: stubComponent(WorkloadTable, {
          methods: {
            resetPagination: resetPaginationSpy,
          },
        }),
      },
    });
  };

  describe('mounted', () => {
    it('renders pods tab', () => {
      createWrapper();

      expect(findTab().text()).toMatchInterpolatedText('Pods 0');
    });

    it('shows the loading icon', () => {
      createWrapper();

      expect(findLoadingIcon().exists()).toBe(true);
    });

    describe('when the list of pods loaded', () => {
      beforeEach(async () => {
        createWrapper();
        await waitForPromises();
      });

      it('hides the loading icon', () => {
        expect(findLoadingIcon().exists()).toBe(false);
      });
    });
  });

  describe('when gets pods data', () => {
    useFakeDate(2023, 10, 23, 10, 10);

    beforeEach(async () => {
      createWrapper();
      await waitForPromises();
    });

    it('renders workload stats with the correct data', () => {
      expect(findWorkloadStats().props('stats')).toEqual(mockPodStats);
    });

    it('renders workload table with the correct data', () => {
      expect(findWorkloadTable().props('items')).toMatchObject(mockPodsTableItems);
    });

    it('provides correct actions data to the workload table', () => {
      const actions = [
        {
          name: 'delete-pod',
          text: 'Delete pod',
          icon: 'remove',
          variant: 'danger',
        },
      ];
      const items = findWorkloadTable().props('items');

      items.forEach((item) => {
        expect(item.actions).toEqual(actions);
      });
    });

    it('emits a update-cluster-state event', () => {
      expect(wrapper.emitted('update-cluster-state')).toEqual([['error']]);
    });

    it('does not emit select-item event before an item is selected', () => {
      expect(wrapper.emitted('select-item')).toBeUndefined();
    });

    describe('when an item is selected', () => {
      beforeEach(() => {
        findWorkloadTable().vm.$emit('select-item', mockPodsTableItems[0]);
      });

      it('emits select-item event', () => {
        expect(wrapper.emitted('select-item')).toEqual([[mockPodsTableItems[0]]]);
      });
    });

    it('does not emit delete-pod event before a pod is deleted', () => {
      expect(wrapper.emitted('delete-pod')).toBeUndefined();
    });

    describe('when the WorkloadTable component emits delete-pod', () => {
      beforeEach(() => {
        findWorkloadTable().vm.$emit('delete-pod', mockPodsTableItems[0]);
      });

      it('emits delete-pod event', () => {
        expect(wrapper.emitted('delete-pod')).toHaveLength(1);
      });
    });

    describe('when a status is selected in the workload stats', () => {
      const status = 'Failed';

      beforeEach(async () => {
        findWorkloadStats().vm.$emit('select', status);
        await nextTick();
      });

      it('filters pods', () => {
        const filteredPods = mockPodsTableItems.filter((pod) => pod.status === status);
        expect(findWorkloadTable().props('items')).toMatchObject(filteredPods);
      });

      it('resets pagination', () => {
        expect(resetPaginationSpy).toHaveBeenCalled();
      });
    });

    describe('searching pods', () => {
      describe('when the search term changes', () => {
        beforeEach(async () => {
          findSearchBox().vm.$emit('input', 'pod-2');
          await nextTick();
        });

        it('filters pods', () => {
          const filteredPods = [
            {
              name: 'pod-2',
              namespace: 'new-namespace',
              status: 'Pending',
              age: '1d',
              labels: { key: 'value' },
              annotations: { annotation: 'text', another: 'text' },
              kind: 'Pod',
              spec: {},
            },
          ];
          expect(findWorkloadTable().props('items')).toMatchObject(filteredPods);
        });

        it('resets pagination', () => {
          expect(resetPaginationSpy).toHaveBeenCalled();
        });
      });

      describe('when searching for a pod with no matches in other statuses', () => {
        beforeEach(async () => {
          findSearchBox().vm.$emit('input', 'pod-4');
          await nextTick();
        });

        it('shows the correct pod counters in the workload stats', () => {
          const expectedStats = [
            { title: 'Running', value: 0 },
            { title: 'Pending', value: 0 },
            { title: 'Succeeded', value: 0 },
            { title: 'Failed', value: 2 },
          ];

          expect(findWorkloadStats().props('stats')).toEqual(expectedStats);
        });
      });

      describe('when a status is selected', () => {
        const searchTerm = 'pod';
        const status = 'Pending';

        beforeEach(async () => {
          findWorkloadStats().vm.$emit('select', status);
          await nextTick();
        });

        it('does not show a filtered message before searching', () => {
          expect(findFilteredMessage().exists()).toBe(false);
        });

        describe('when the search term changes', () => {
          beforeEach(async () => {
            findSearchBox().vm.$emit('input', searchTerm);
            await nextTick();
          });

          it('filter search results for the selected status', () => {
            const filteredPods = [
              {
                name: 'pod-2',
                namespace: 'new-namespace',
                status: 'Pending',
                age: '1d',
                labels: { key: 'value' },
                annotations: { annotation: 'text', another: 'text' },
                kind: 'Pod',
                spec: {},
              },
            ];
            expect(findWorkloadTable().props('items')).toMatchObject(filteredPods);
          });

          it('shows a message', () => {
            expect(findFilteredMessage().text()).toBe(
              `Showing search results with the status ${status}.`,
            );
          });
        });
      });
    });
  });

  describe('when gets an error from the cluster_client API', () => {
    const error = new Error('Error from the cluster_client API');
    const createErroredApolloProvider = () => {
      const mockResolvers = {
        Query: {
          k8sPods: jest.fn().mockRejectedValueOnce(error),
        },
      };

      return createMockApollo([], mockResolvers);
    };

    beforeEach(async () => {
      createWrapper(createErroredApolloProvider());
      await waitForPromises();
    });

    it("doesn't show pods stats", () => {
      expect(findWorkloadStats().exists()).toBe(false);
    });

    it("doesn't show pods table", () => {
      expect(findWorkloadTable().exists()).toBe(false);
    });

    it('emits an error message', () => {
      expect(wrapper.emitted('cluster-error')).toMatchObject([[error.message]]);
    });
  });
});
