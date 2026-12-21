<script>
import { GlEmptyState, GlLink, GlSprintf } from '@gitlab/ui';
import EMPTY_ACTIVITY_SVG_URL from '@gitlab/svgs/dist/illustrations/empty-state/empty-activity-md.svg?url';
import { helpPagePath } from '~/helpers/help_page_helper';

export default {
  name: 'AgentFlowNoActivity',
  components: {
    GlEmptyState,
    GlLink,
    GlSprintf,
  },
  props: {
    showRetentionMessage: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  EMPTY_ACTIVITY_SVG_URL,
  sessionRetentionPath: helpPagePath('user/duo_agent_platform/sessions/_index', {
    anchor: '#session-retention',
  }),
};
</script>

<template>
  <gl-empty-state
    :title="s__('DuoAgentPlatform|No activity')"
    :svg-path="$options.EMPTY_ACTIVITY_SVG_URL"
    data-testid="no-activity-empty-state"
  >
    <template v-if="showRetentionMessage" #description>
      <gl-sprintf
        :message="
          s__(
            'DuoAgentPlatform|Activity deleted after 30 days of inactivity. %{linkStart}Learn more.%{linkEnd}',
          )
        "
      >
        <template #link="{ content }">
          <gl-link :href="$options.sessionRetentionPath" target="_blank">{{ content }}</gl-link>
        </template>
      </gl-sprintf>
    </template>
  </gl-empty-state>
</template>
