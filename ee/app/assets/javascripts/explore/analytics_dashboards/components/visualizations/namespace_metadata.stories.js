import {
  GROUP_VISIBILITY_TYPE,
  PROJECT_VISIBILITY_TYPE,
  VISIBILITY_LEVEL_INTERNAL_STRING,
  VISIBILITY_LEVEL_LABELS,
  VISIBILITY_LEVEL_PRIVATE_STRING,
  VISIBILITY_LEVEL_PUBLIC_STRING,
  VISIBILITY_TYPE_ICON,
} from '~/visibility_level/constants';
import NamespaceMetadata from './namespace_metadata.vue';

export default {
  component: NamespaceMetadata,
  title: 'ee/explore/analytics_dashboards/components/visualizations/namespace_metadata',
};

const groupNamespace = {
  id: 225,
  avatarUrl: '',
  fullName: 'GitLab Org',
  namespaceType: 'Group',
  namespaceTypeIcon: 'group',
  visibilityLevelIcon: VISIBILITY_TYPE_ICON[VISIBILITY_LEVEL_PUBLIC_STRING],
  visibilityLevelTooltip: GROUP_VISIBILITY_TYPE[VISIBILITY_LEVEL_PUBLIC_STRING],
};

const Template = (args, { argTypes }) => ({
  components: { NamespaceMetadata },
  props: Object.keys(argTypes),
  template: `
    <div class="gl-max-w-75">
      <namespace-metadata :data="data" />
    </div>`,
});

export const Default = Template.bind({});
Default.args = {
  data: groupNamespace,
};

export const Project = Template.bind({});
Project.args = {
  data: {
    id: 7,
    avatarUrl: '',
    fullName: 'GitLab Org / GitLab',
    namespaceType: 'Project',
    namespaceTypeIcon: 'project',
    visibilityLevelIcon: VISIBILITY_TYPE_ICON[VISIBILITY_LEVEL_INTERNAL_STRING],
    visibilityLevelTooltip: PROJECT_VISIBILITY_TYPE[VISIBILITY_LEVEL_INTERNAL_STRING],
  },
};

export const LongName = Template.bind({});
LongName.args = {
  data: {
    ...groupNamespace,
    fullName:
      'GitLab Org / Analytics / Optimize / Value Stream Management / Dashboards / Experimental prototypes',
  },
};

const VisibilityLevelsTemplate = (args, { argTypes }) => ({
  components: { NamespaceMetadata },
  props: Object.keys(argTypes),
  template: `
    <div class="gl-flex gl-flex-col gl-gap-5">
      <namespace-metadata v-for="namespace in namespaces" :key="namespace.id" :data="namespace" />
    </div>`,
});

export const VisibilityLevels = VisibilityLevelsTemplate.bind({});
VisibilityLevels.args = {
  namespaces: [
    VISIBILITY_LEVEL_PUBLIC_STRING,
    VISIBILITY_LEVEL_INTERNAL_STRING,
    VISIBILITY_LEVEL_PRIVATE_STRING,
  ].map((level, index) => ({
    ...groupNamespace,
    id: index + 1,
    fullName: `${VISIBILITY_LEVEL_LABELS[level]} group`,
    visibilityLevelIcon: VISIBILITY_TYPE_ICON[level],
    visibilityLevelTooltip: GROUP_VISIBILITY_TYPE[level],
  })),
};
