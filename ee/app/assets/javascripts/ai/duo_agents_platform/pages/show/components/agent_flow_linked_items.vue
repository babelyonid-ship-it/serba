<script>
import { GlBadge } from '@gitlab/ui';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { __, n__, s__, sprintf } from '~/locale';
import { groupAutomatePath } from 'ee/lib/utils/path_helpers/group';
import { projectAutomatePath } from 'ee/lib/utils/path_helpers/project';
import { SESSION_TRIGGER_SOURCE_SCHEDULED } from 'ee/ai/shared/widgets/constants';
import { formatAgentStatus, formatSessionLabel } from 'ee/ai/duo_agents_platform/utils';
import { getCreatedLinks, getSourceLinks } from 'ee/ai/duo_agents_platform/utils/linked_items';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import { STATUS_CLOSED, STATUS_MERGED } from '~/issues/constants';
import { STATE_CLOSED } from '~/work_items/constants';
import { AGENTS_PLATFORM_SHOW_ROUTE } from 'ee/ai/duo_agents_platform/router/constants';
import AgentFlowLinkedItemsBadges from './agent_flow_linked_items_badges.vue';
import AgentFlowLinkedItemsList from './agent_flow_linked_items_list.vue';

const DEFAULT_WORK_ITEM_ICON = 'work-item-issue';
const MERGE_REQUEST_ICON = 'git-merge';
const NOTE_ICON = 'comment';
const PIPELINE_ICON = 'pipeline';
const SCHEDULE_ICON = 'clock';
const SESSION_ICON = 'tanuki-ai';
const TRIGGER_ICON = 'trigger-source';

const MERGE_REQUEST_STATUSES = {
  [STATUS_CLOSED]: { variant: 'danger', text: __('Closed') },
  [STATUS_MERGED]: { variant: 'info', text: __('Merged') },
};

const CREATED_BY_MESSAGE = s__('DuoAgentsPlatform|Created by %{author}');
const TRIGGERED_BY_MESSAGE = s__('DuoAgentsPlatform|Triggered by %{author}');

export default {
  name: 'AgentFlowLinkedItems',
  components: {
    AgentFlowLinkedItemsBadges,
    AgentFlowLinkedItemsList,
    CrudComponent,
    GlBadge,
  },
  inject: {
    isSidePanelView: { default: false },
  },
  props: {
    workItemLinks: {
      type: Array,
      required: false,
      default: () => [],
    },
    mergeRequestLinks: {
      type: Array,
      required: false,
      default: () => [],
    },
    noteLinks: {
      type: Array,
      required: false,
      default: () => [],
    },
    pipelineLinks: {
      type: Array,
      required: false,
      default: () => [],
    },
    workflowLinks: {
      type: Array,
      required: false,
      default: () => [],
    },
    workItem: {
      type: Object,
      required: false,
      default: null,
    },
    mergeRequest: {
      type: Object,
      required: false,
      default: null,
    },
    triggerSource: {
      type: String,
      required: false,
      default: '',
    },
    flowTrigger: {
      type: Object,
      required: false,
      default: null,
    },
  },
  computed: {
    sourceItems() {
      const links = getSourceLinks(this.$props);
      const items = [
        ...this.workItemItems(links.workItemLinks),
        ...this.mergeRequestItems(links.mergeRequestLinks),
        ...this.noteItems(links.noteLinks),
        ...this.pipelineItems(links.pipelineLinks),
        ...this.workflowItems(links.workflowLinks),
      ];

      return [...this.flowTriggerItems, ...(items.length ? items : this.legacySourceItems)];
    },
    flowTriggerItems() {
      if (!this.flowTrigger) return [];

      const isScheduled = this.triggerSource === SESSION_TRIGGER_SOURCE_SCHEDULED;
      const text = isScheduled
        ? s__('DuoAgentsPlatform|Schedule: %{description}')
        : s__('DuoAgentsPlatform|Trigger: %{description}');

      return [
        {
          id: this.flowTrigger.id,
          icon: isScheduled ? SCHEDULE_ICON : TRIGGER_ICON,
          text: sprintf(text, { description: this.flowTrigger.description }, false),
          href: this.flowTriggerPath,
        },
      ];
    },
    flowTriggerPath() {
      const { id, project, group } = this.flowTrigger;
      const vueroute = `triggers/${getIdFromGraphQLId(id)}`;

      if (project) return projectAutomatePath(project.fullPath, { vueroute });
      if (group) return groupAutomatePath(group.fullPath, { vueroute });

      return undefined;
    },
    legacySourceItems() {
      const items = [];

      if (this.workItem) {
        items.push({
          id: this.workItem.id,
          icon: DEFAULT_WORK_ITEM_ICON,
          text: `#${this.workItem.iid} ${this.workItem.title}`,
          title: this.workItem.title,
          reference: `#${this.workItem.iid}`,
          href: this.workItem.webPath,
        });
      }

      if (this.mergeRequest) {
        items.push({
          id: this.mergeRequest.id,
          icon: MERGE_REQUEST_ICON,
          text: `!${this.mergeRequest.iid} ${this.mergeRequest.title}`,
          title: this.mergeRequest.title,
          reference: `!${this.mergeRequest.iid}`,
          href: this.mergeRequest.webPath,
        });
      }

      return items;
    },
    createdItems() {
      const links = getCreatedLinks(this.$props);

      return [
        ...this.workItemItems(links.workItemLinks),
        ...this.mergeRequestItems(links.mergeRequestLinks),
        ...this.noteItems(links.noteLinks),
        ...this.pipelineItems(links.pipelineLinks),
      ];
    },
    rows() {
      return [
        { label: __('Source'), items: this.sourceItems, id: 'linked-items-source' },
        { label: __('Created'), items: this.createdItems, id: 'linked-items-created' },
      ].filter((row) => row.items.length);
    },
    itemsCount() {
      return this.sourceItems.length + this.createdItems.length;
    },
    itemsCountText() {
      return n__('%d item', '%d items', this.itemsCount);
    },
    hasItems() {
      return this.itemsCount > 0;
    },
    container() {
      if (this.isSidePanelView) return { is: 'section', attrs: {} };

      return {
        is: 'crud-component',
        attrs: { title: s__('DuoAgentsPlatform|Linked items'), isCollapsible: true },
      };
    },
  },
  methods: {
    workItemItems(links) {
      return links.map(({ workItem }) => ({
        id: workItem.id,
        icon: workItem.workItemType?.iconName || DEFAULT_WORK_ITEM_ICON,
        text: `${workItem.reference} ${workItem.title}`,
        title: workItem.title,
        reference: workItem.reference,
        href: workItem.webPath,
        status: workItem.state === STATE_CLOSED && {
          is: 'gl-badge',
          props: { variant: 'info' },
          text: __('Closed'),
        },
        author: workItem.author,
        authorMessage: CREATED_BY_MESSAGE,
      }));
    },
    mergeRequestItems(links) {
      return links.map(({ mergeRequest }) => ({
        id: mergeRequest.id,
        icon: MERGE_REQUEST_ICON,
        text: `${mergeRequest.reference} ${mergeRequest.title}`,
        title: mergeRequest.title,
        reference: mergeRequest.reference,
        href: mergeRequest.webPath,
        status: this.mergeRequestStatus(mergeRequest.state),
        author: mergeRequest.author,
        authorMessage: CREATED_BY_MESSAGE,
      }));
    },
    noteItems(links) {
      return links.map(({ note }) => ({
        id: note.id,
        icon: NOTE_ICON,
        text: this.noteText(note),
        href: note.url,
        author: note.author,
        authorMessage: CREATED_BY_MESSAGE,
      }));
    },
    pipelineItems(links) {
      return links.map(({ pipeline }) => ({
        id: pipeline.id,
        icon: PIPELINE_ICON,
        text: `#${getIdFromGraphQLId(pipeline.id)} ${pipeline.name || ''}`.trim(),
        title: pipeline.name || `#${getIdFromGraphQLId(pipeline.id)}`,
        reference: pipeline.name ? `#${getIdFromGraphQLId(pipeline.id)}` : '',
        href: pipeline.path,
        status: pipeline.detailedStatus && {
          is: 'ci-icon',
          props: { status: pipeline.detailedStatus, showStatusText: true, useLink: false },
        },
        author: pipeline.user,
        authorMessage: TRIGGERED_BY_MESSAGE,
      }));
    },
    workflowItems(links) {
      return links.map(({ linkedWorkflow }) => {
        const id = getIdFromGraphQLId(linkedWorkflow.id);

        return {
          id: linkedWorkflow.id,
          icon: SESSION_ICON,
          text: formatSessionLabel({
            title: linkedWorkflow.title,
            agentDefinition: linkedWorkflow.workflowDefinition,
            flowName: linkedWorkflow.workflowDefinition,
            id,
          }),
          href: linkedWorkflow.webPath,
          route: { name: AGENTS_PLATFORM_SHOW_ROUTE, params: { id } },
          status: linkedWorkflow.status && {
            is: 'agent-status-badge',
            props: {
              status: linkedWorkflow.status,
              humanStatus: formatAgentStatus(linkedWorkflow.humanStatus),
            },
          },
          author: linkedWorkflow.user,
          authorMessage: TRIGGERED_BY_MESSAGE,
        };
      });
    },
    mergeRequestStatus(state) {
      const status = MERGE_REQUEST_STATUSES[state];

      return status && { is: 'gl-badge', props: { variant: status.variant }, text: status.text };
    },
    noteText(note) {
      const reference = note.discussion?.noteable?.reference;

      return reference
        ? sprintf(s__('DuoAgentsPlatform|Note on %{reference}'), { reference })
        : __('Note');
    },
  },
};
</script>
<template>
  <component
    :is="container.is"
    v-if="hasItems"
    v-bind="container.attrs"
    :class="
      isSidePanelView
        ? 'gl-border-b -gl-mx-[--container-padding-x] gl-px-[--container-padding-x] gl-pb-5'
        : ''
    "
    data-testid="linked-items-section"
  >
    <template v-if="!isSidePanelView" #count>
      <gl-badge :aria-label="itemsCountText" variant="neutral" data-testid="linked-items-count">
        {{ itemsCount }}
      </gl-badge>
    </template>
    <template v-if="isSidePanelView">
      <div class="gl-mb-3 gl-flex gl-items-center gl-justify-between gl-gap-3">
        <h4 class="gl-my-0 gl-text-base gl-font-bold" data-testid="linked-items-heading">
          {{ s__('DuoAgentsPlatform|Linked items') }}
        </h4>
        <span class="gl-text-sm gl-text-subtle" data-testid="linked-items-count">
          {{ itemsCountText }}
        </span>
      </div>
      <agent-flow-linked-items-badges :rows="rows" />
    </template>
    <agent-flow-linked-items-list v-else :rows="rows" />
  </component>
</template>
