<script>
import {
  GlBadge,
  GlIcon,
  GlIntersperse,
  GlLink,
  GlTooltipDirective,
  GlSkeletonLoader,
} from '@gitlab/ui';
import { localeDateFormat, newDate } from '~/lib/utils/datetime_utility';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import AgentFlowTriggeredUser from '../../../components/common/agent_flow_triggered_user.vue';

export default {
  name: 'AgentFlowDetailsSectionRow',
  components: {
    GlBadge,
    GlIcon,
    GlIntersperse,
    GlLink,
    GlSkeletonLoader,
    AgentFlowTriggeredUser,
    TimeAgoTooltip,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  props: {
    row: {
      type: Object,
      required: true,
    },
    isLoading: {
      type: Boolean,
      required: false,
      default: false,
    },
    user: {
      type: Object,
      required: false,
      default: () => ({}),
    },
    isReadOnlySession: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  methods: {
    formatDateTime(time) {
      return localeDateFormat.asDateTime.format(newDate(time));
    },
  },
};
</script>

<template>
  <div class="gl-flex gl-flex-col gl-gap-2 gl-py-3" :data-testid="`row-${row.label}`">
    <dt class="gl-text-sm gl-font-semibold gl-text-subtle">
      {{ row.label }}
    </dt>
    <dd v-if="isLoading">
      <gl-skeleton-loader :width="290" :lines="1" />
    </dd>
    <dd v-else class="gl-m-0" data-testid="detail-value">
      <agent-flow-triggered-user
        v-if="row.type === 'triggeredUser'"
        :user="user"
        :avatar-size="24"
        full-name
      />
      <time-ago-tooltip v-else-if="row.type === 'timeago'" :time="row.time">{{
        formatDateTime(row.time)
      }}</time-ago-tooltip>
      <span v-else-if="row.type === 'model'">
        <gl-badge v-gl-tooltip="row.tooltip" class="gl-font-monospace" data-testid="model-badge">
          {{ row.text }}
        </gl-badge>
      </span>
      <span v-else-if="row.type === 'jobItems'" class="gl-min-w-0">
        <template v-if="row.jobItems.length">
          <gl-intersperse>
            <gl-link
              v-for="jobItem in row.jobItems"
              :key="jobItem.iid"
              :href="jobItem.webPath"
              variant="meta"
              >{{ jobItem.iid }}</gl-link
            >
          </gl-intersperse>
        </template>
        <template v-else-if="isReadOnlySession">{{ __('Not applicable') }}</template>
        <template v-else>{{ __('None') }}</template>
        <p v-if="!isReadOnlySession" class="gl-mb-0 gl-mt-1 gl-text-sm gl-text-subtle">
          {{ s__('DuoAgentsPlatform|Raw runner output') }}
        </p>
      </span>
      <span
        v-else-if="row.type === 'location'"
        class="gl-inline-flex gl-min-w-0 gl-items-center gl-gap-2"
      >
        <gl-icon :name="row.icon" variant="subtle" :size="14" class="gl-shrink-0" />
        <gl-intersperse v-if="row.items.length" separator=" / ">
          <component
            :is="item.link ? 'gl-link' : 'span'"
            v-for="(item, itemIndex) in row.items"
            :key="itemIndex"
            :href="item.link"
            :variant="item.link ? 'meta' : null"
            data-testid="location-item"
            >{{ item.text }}</component
          >
        </gl-intersperse>
        <template v-else>{{ __('None') }}</template>
      </span>
      <span v-else class="gl-inline-flex gl-items-center gl-gap-2">
        <gl-icon v-if="row.icon" :name="row.icon" variant="subtle" :size="14" />
        <gl-link v-if="row.link" :href="row.link" variant="meta">{{ row.text }}</gl-link>
        <template v-else>{{ row.text }}</template>
      </span>
    </dd>
  </div>
</template>
