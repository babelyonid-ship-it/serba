<script>
import { DuoChatContextConversation as DuoChatConversation } from '@gitlab/duo-ui';
import { s__, sprintf } from '~/locale';
import { isSessionWithinRetention } from '../../utils';
import { getSessionProgressItems } from '../../utils/session_progress_items';
import AgentFlowNoActivity from './agent_flow_no_activity.vue';

export default {
  name: 'AgentFlowEmptyState',
  components: {
    AgentFlowNoActivity,
    DuoChatConversation,
  },
  props: {
    createdAt: {
      type: String,
      required: true,
    },
    hasLogs: {
      type: Boolean,
      required: true,
    },
    updatedAt: {
      type: String,
      required: true,
    },
    status: {
      type: String,
      required: true,
    },
    user: {
      type: Object,
      required: false,
      default: () => ({}),
    },
    showCreatedSession: {
      type: Boolean,
      required: false,
      default: true,
    },
  },
  computed: {
    isWithinRetention() {
      return isSessionWithinRetention(this.updatedAt);
    },
    emptyStateItems() {
      return getSessionProgressItems({
        createdAt: this.createdAt,
        updatedAt: this.updatedAt,
        status: this.status,
        hasLogs: this.hasLogs,
        showCreatedSession: this.showCreatedSession,
      });
    },
    messages() {
      return this.emptyStateItems.map((item) => {
        let { text } = item;
        if (item.showUser && this.user?.name) {
          text = sprintf(s__('DuoAgentPlatform|%{text} by %{name}'), {
            text,
            name: this.user.name,
          });
        }

        return {
          role: 'system',
          message_type: 'agent',
          content: item.content ? `**${text}** ${item.content}` : text,
          requestId: item.id,
          timestamp: item.timestamp,
          status: 'success',
        };
      });
    },
    showRetentionMessage() {
      return !this.isWithinRetention && !this.hasLogs;
    },
    showNoActivity() {
      return this.showRetentionMessage || (!this.hasLogs && !this.messages.length);
    },
  },
  messageRenderers: [],
};
</script>

<template>
  <div>
    <agent-flow-no-activity v-if="showNoActivity" :show-retention-message="showRetentionMessage" />

    <duo-chat-conversation
      v-else-if="messages.length"
      :messages="messages"
      :message-renderers="$options.messageRenderers"
      :show-delimiter="false"
      :with-feedback="false"
      :enable-code-insertion="false"
      data-testid="empty-state-chat-bubbles"
    />
  </div>
</template>
