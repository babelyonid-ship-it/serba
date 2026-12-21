import {
  GROUP_VISIBILITY_TYPE,
  PROJECT_VISIBILITY_TYPE,
  VISIBILITY_LEVEL_INTERNAL_STRING,
  VISIBILITY_LEVEL_LABELS,
  VISIBILITY_LEVEL_PRIVATE_STRING,
  VISIBILITY_LEVEL_PUBLIC_STRING,
  VISIBILITY_TYPE_ICON,
} from '~/visibility_level/constants';
import UsageOverview from './usage_overview.vue';

export default {
  component: UsageOverview,
  title: 'ee/explore/analytics_dashboards/components/visualizations/usage_overview',
  argTypes: {
    // Provided once when the story mounts, so changing it live has no effect.
    // The AggregationDisabled story shows the disabled state.
    aggregationEnabled: { control: false },
  },
};

const groupNamespace = {
  id: 225,
  avatarUrl: '',
  fullName: 'GitLab Org',
  namespaceType: 'Group',
  visibilityLevelIcon: VISIBILITY_TYPE_ICON[VISIBILITY_LEVEL_PUBLIC_STRING],
  visibilityLevelTooltip: GROUP_VISIBILITY_TYPE[VISIBILITY_LEVEL_PUBLIC_STRING],
};

const groupMetrics = [
  ['groups', 'Groups', 'group', 58],
  ['projects', 'Projects', 'project', 97],
  ['users', 'Users', 'user', 90],
  ['issues', 'Issues', 'work-item-issue', 123],
  ['merge_requests', 'Merge requests', 'merge-request', 183],
  ['pipelines', 'Pipelines', 'pipeline', 1234],
].map(([identifier, title, metricIcon, value]) => ({
  identifier,
  value,
  options: { title, metricIcon },
}));

const Template = (args, { argTypes }) => ({
  components: { UsageOverview },
  props: Object.keys(argTypes),
  provide() {
    return { overviewCountsAggregationEnabled: this.aggregationEnabled };
  },
  template: `<usage-overview :data="data" />`,
});

const defaultArgs = {
  aggregationEnabled: true,
  data: { namespace: groupNamespace, metrics: groupMetrics },
};

export const Default = Template.bind({});
Default.args = defaultArgs;

export const Project = Template.bind({});
Project.args = {
  ...defaultArgs,
  data: {
    namespace: {
      id: 7,
      avatarUrl: '',
      fullName: 'GitLab Org / GitLab',
      namespaceType: 'Project',
      visibilityLevelIcon: VISIBILITY_TYPE_ICON[VISIBILITY_LEVEL_INTERNAL_STRING],
      visibilityLevelTooltip: PROJECT_VISIBILITY_TYPE[VISIBILITY_LEVEL_INTERNAL_STRING],
    },
    metrics: groupMetrics.slice(3),
  },
};

export const AggregationDisabled = Template.bind({});
AggregationDisabled.args = {
  aggregationEnabled: false,
  data: {
    namespace: groupNamespace,
    metrics: groupMetrics.map((item) => ({ ...item, value: 0 })),
  },
};

export const LongName = Template.bind({});
LongName.args = {
  ...defaultArgs,
  data: {
    namespace: {
      ...groupNamespace,
      fullName:
        'GitLab Org / Analytics / Optimize / Value Stream Management / Dashboards / Experimental prototypes',
    },
    metrics: groupMetrics.slice(0, 3),
  },
};

const VisibilityLevelsTemplate = (args, { argTypes }) => ({
  components: { UsageOverview },
  props: Object.keys(argTypes),
  provide: { overviewCountsAggregationEnabled: true },
  template: `
    <div class="gl-flex gl-flex-col gl-gap-5">
      <usage-overview v-for="item in items" :key="item.namespace.id" :data="item" />
    </div>`,
});

export const VisibilityLevels = VisibilityLevelsTemplate.bind({});
VisibilityLevels.args = {
  items: [
    VISIBILITY_LEVEL_PUBLIC_STRING,
    VISIBILITY_LEVEL_INTERNAL_STRING,
    VISIBILITY_LEVEL_PRIVATE_STRING,
  ].map((level, index) => ({
    namespace: {
      ...groupNamespace,
      id: index + 1,
      fullName: `${VISIBILITY_LEVEL_LABELS[level]} group`,
      visibilityLevelIcon: VISIBILITY_TYPE_ICON[level],
      visibilityLevelTooltip: GROUP_VISIBILITY_TYPE[level],
    },
    metrics: groupMetrics.slice(0, 2),
  })),
};
