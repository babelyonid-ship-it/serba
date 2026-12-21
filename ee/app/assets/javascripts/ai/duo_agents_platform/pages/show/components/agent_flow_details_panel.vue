<script>
import { __, s__ } from '~/locale';
import { SESSION_DETAILS_LABELS } from 'ee/ai/duo_agents_platform/constants';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import {
  ciJobsLabel,
  formatFlowLabel,
  parseExecutorLogUrls,
  shouldShowAgent,
} from 'ee/ai/duo_agents_platform/utils';
import { sessionLocationQuery } from 'ee/ai/duo_agents_platform/utils/session_location_query';
import AgentFlowDetailsSectionRow from './agent_flow_details_section_row.vue';

export default {
  name: 'AgentFlowDetailsPanel',
  components: {
    AgentFlowDetailsSectionRow,
  },
  mixins: [glFeatureFlagsMixin()],
  props: {
    isLoading: {
      required: true,
      type: Boolean,
    },
    agentFlowDefinition: {
      type: String,
      required: true,
    },
    aiCatalogItemPath: {
      type: String,
      required: false,
      default: '',
    },
    flowVersion: {
      type: String,
      required: false,
      default: '',
    },
    project: {
      type: Object,
      required: true,
    },
    user: {
      type: Object,
      required: false,
      default: () => ({}),
    },
    createdAt: {
      type: String,
      required: false,
      default: '',
    },
    updatedAt: {
      type: String,
      required: false,
      default: '',
    },
    agentName: {
      type: String,
      required: false,
      default: '',
    },
    modelName: {
      type: String,
      required: false,
      default: '',
    },
    modelIdentifier: {
      type: String,
      required: false,
      default: '',
    },
    allExecutorUrls: {
      type: Array,
      required: false,
      default: () => [],
    },
    sessionId: {
      type: String,
      required: true,
    },
    isReadOnlySession: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  data() {
    return {
      sessionLocation: {},
    };
  },
  apollo: {
    sessionLocation: sessionLocationQuery('sessionId'),
  },
  computed: {
    sessionUrl() {
      if (!this.project?.id && !this.glFeatures.dapGroupSessionLinks) return '';
      return this.sessionLocation?.webPath || '';
    },
    group() {
      return this.project?.namespace || this.sessionLocation?.namespace;
    },
    locationRow() {
      const hasProject = Boolean(this.project?.name);
      const items = [
        this.group?.name && { text: this.group.name, link: this.group.webPath || null },
        hasProject && { text: this.project.name, link: this.project.webPath || null },
      ].filter(Boolean);

      return {
        label: hasProject || !this.group?.name ? __('Project') : __('Group'),
        type: 'location',
        icon: hasProject || !this.group?.name ? 'project' : 'group',
        items,
      };
    },
    flowName() {
      return formatFlowLabel(this.agentFlowDefinition, this.flowVersion);
    },
    isEnhancedFeaturesEnabled() {
      return Boolean(this.glFeatures.sessionDetailsEnhancements);
    },
    showAgent() {
      return (
        this.isEnhancedFeaturesEnabled && shouldShowAgent(this.agentName, this.agentFlowDefinition)
      );
    },
    identityRows() {
      return this.showAgent ? [{ label: SESSION_DETAILS_LABELS.agent, text: this.agentName }] : [];
    },
    modelLabel() {
      return this.isEnhancedFeaturesEnabled
        ? SESSION_DETAILS_LABELS.model
        : SESSION_DETAILS_LABELS.defaultModel;
    },
    jobItems() {
      return parseExecutorLogUrls(this.allExecutorUrls);
    },
    sections() {
      return [
        {
          label: s__('DuoAgentsPlatform|Identity'),
          text: '',
          rows: [
            {
              label: s__('DuoAgentsPlatform|Session'),
              text: this.sessionId,
              link: this.sessionUrl || null,
              icon: 'session-ai',
            },
            {
              label: s__('AI|Flow'),
              text: this.flowName,
              link: this.aiCatalogItemPath || null,
            },
            ...this.identityRows,
            this.locationRow,
          ],
        },
        {
          label: s__('DuoAgentsPlatform|Execution'),
          text: '',
          rows: [
            {
              label: __('Triggered by'),
              type: 'triggeredUser',
            },
            ...(this.createdAt
              ? [{ label: __('Started'), type: 'timeago', time: this.createdAt }]
              : []),
            ...(this.updatedAt
              ? [
                  {
                    label: __('Last updated'),
                    type: 'timeago',
                    time: this.updatedAt,
                  },
                ]
              : []),
          ],
        },
        {
          label: s__('DuoAgentsPlatform|Additional details'),
          text: '',
          rows: [
            ...(this.modelName
              ? [
                  {
                    label: this.modelLabel,
                    type: 'model',
                    text: this.modelName,
                    tooltip: this.modelIdentifier,
                  },
                ]
              : []),
            {
              label: this.ciJobsLabel,
              type: 'jobItems',
              jobItems: this.jobItems,
            },
          ],
        },
      ];
    },
    ciJobsLabel() {
      return ciJobsLabel(this.jobItems.length);
    },
  },
};
</script>

<template>
  <div class="gl-@container">
    <div class="@sm:gl-grid @sm:gl-grid-cols-2 @sm:gl-gap-x-7">
      <section
        v-for="(section, index) in sections"
        :key="section.label"
        class="gl-detail-layout-sidebar-item last:!gl-mb-0"
        :class="{ '@sm:!gl-border-t-0 @sm:!gl-pt-0': index === 1 }"
        data-testid="session-details-section"
      >
        <h2 class="gl-heading-5 gl-mb-0 gl-leading-24">{{ section.label }}</h2>
        <dl class="gl-m-0">
          <agent-flow-details-section-row
            v-for="row in section.rows"
            :key="row.label"
            :row="row"
            :is-loading="isLoading"
            :user="user"
            :is-read-only-session="isReadOnlySession"
          />
        </dl>
      </section>
    </div>
  </div>
</template>
