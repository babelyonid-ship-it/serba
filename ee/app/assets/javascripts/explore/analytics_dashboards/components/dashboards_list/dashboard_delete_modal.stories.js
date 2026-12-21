import { ref } from 'vue';
import { GlButton } from '@gitlab/ui';
import { createDeleteDashboardApollo, deleteDashboardResponse } from './stories_constants';
import DashboardDeleteModal from './dashboard_delete_modal.vue';

export default {
  component: DashboardDeleteModal,
  title: 'ee/explore/analytics_dashboards/components/dashboards_list/dashboard_delete_modal',
  argTypes: {
    onDelete: { action: 'delete' },
  },
};

const createStory = (handler) => (args) => ({
  components: { DashboardDeleteModal, GlButton },
  apolloProvider: createDeleteDashboardApollo(handler),
  setup() {
    const modalRef = ref(null);
    const showModal = () => {
      modalRef.value?.show();
    };
    // The modal leaves closing to its parent once the delete succeeds.
    const hideModal = () => {
      modalRef.value?.hide();
    };
    return { args, modalRef, showModal, hideModal };
  },
  template: `
    <div>
      <gl-button @click="showModal">Delete</gl-button>
      <dashboard-delete-modal ref="modalRef" v-bind="args" @delete="hideModal" />
    </div>
  `,
});

const defaultArgs = {
  dashboardId: '1',
  dashboardName: 'My dashboard',
};

export const Default = createStory().bind({});
Default.args = defaultArgs;

export const Deleting = createStory(() => new Promise(() => {})).bind({});
Deleting.args = defaultArgs;

export const WithError = createStory(() =>
  Promise.resolve(
    deleteDashboardResponse(['You do not have permission to delete this dashboard.']),
  ),
).bind({});
WithError.args = defaultArgs;
