import { GlButton } from '@gitlab/ui';
import AddPanelDrawer from './add_panel_drawer.vue';

export default {
  component: AddPanelDrawer,
  title: 'ee/explore/analytics_dashboards/components/add_panel_drawer',
};

const Template = (args, { argTypes }) => ({
  components: { AddPanelDrawer, GlButton },
  // Running a query mounts an analytics dashboard panel, which needs these.
  provide: {
    namespaceFullPath: 'gitlab-org',
    dataSourceClickhouse: false,
    overviewCountsAggregationEnabled: true,
  },
  props: Object.keys(argTypes),
  data() {
    return {
      isDrawerOpen: false,
    };
  },
  template: `
    <div class="gl-min-h-31">
      <gl-button @click="isDrawerOpen = true">Add panel</gl-button>
      <add-panel-drawer
        :open="isDrawerOpen"
        v-bind="$props"
        @close="isDrawerOpen = false"
      />
    </div>
  `,
});

export const Default = Template.bind({});
Default.args = {};
