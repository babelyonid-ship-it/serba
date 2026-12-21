<script>
import { GlAlert, GlBadge, GlButton, GlDisclosureDropdown, GlLoadingIcon } from '@gitlab/ui';
import claudeLogo from 'ee_images/agent_logos/claude.svg?url';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { s__ } from '~/locale';
import getClaudeIntegrationQuery from '../graphql/claude_integration.query.graphql';

export default {
  name: 'ClaudeCard',
  components: {
    GlAlert,
    GlBadge,
    GlButton,
    GlDisclosureDropdown,
    GlLoadingIcon,
  },
  props: {
    groupFullPath: {
      type: String,
      required: true,
    },
    canManage: {
      type: Boolean,
      required: false,
      default: false,
    },
    setupPath: {
      type: String,
      required: true,
    },
    editPath: {
      type: String,
      required: true,
    },
    usersPath: {
      type: String,
      required: true,
    },
  },
  data() {
    return {
      integration: null,
      loadError: false,
    };
  },
  apollo: {
    integration: {
      query: getClaudeIntegrationQuery,
      variables() {
        return { fullPath: this.groupFullPath };
      },
      update(data) {
        return data.claudeIntegration ?? null;
      },
      error(error) {
        // Without the current state, offering Enable could set up Claude a second time.
        this.loadError = true;
        Sentry.captureException(error);
      },
    },
  },
  computed: {
    isLoading() {
      return this.$apollo.queries.integration.loading;
    },
    isEnabled() {
      return Boolean(this.integration?.enabled);
    },
    showEnableButton() {
      return this.canManage && !this.isLoading && !this.loadError && !this.isEnabled;
    },
    actionItems() {
      const usersItem = { text: s__('AiGovernance|Manage member access'), href: this.usersPath };

      if (!this.canManage) return [usersItem];

      return [{ text: s__('AiGovernance|Edit configuration'), href: this.editPath }, usersItem];
    },
  },
  claudeLogo,
};
</script>

<template>
  <article
    class="gl-border gl-flex gl-flex-col gl-gap-5 gl-rounded-lg gl-border-default gl-bg-default gl-p-6 gl-shadow-sm"
    data-testid="claude-integration"
  >
    <div class="gl-flex gl-items-start gl-gap-4">
      <span
        class="gl-border gl-flex gl-h-9 gl-w-9 gl-shrink-0 gl-items-center gl-justify-center gl-rounded-lg gl-border-default gl-bg-subtle"
      >
        <img :src="$options.claudeLogo" :alt="''" class="gl-h-7 gl-w-7" />
      </span>

      <div class="gl-min-w-0 gl-grow">
        <!-- Only the name row shares a line with the actions, so showing Enable doesn't rewrap the text below. -->
        <div class="gl-flex gl-items-start gl-gap-4">
          <div class="gl-min-w-0 gl-grow">
            <div class="gl-flex gl-flex-wrap gl-items-center gl-gap-3">
              <h2 class="gl-m-0 gl-text-size-h2 gl-font-semibold">
                {{ s__('AiGovernance|Claude') }}
              </h2>
              <gl-badge
                v-if="integration"
                :variant="isEnabled ? 'success' : 'neutral'"
                :icon="isEnabled ? 'check-circle' : null"
                data-testid="claude-integration-state"
              >
                {{ isEnabled ? s__('AiGovernance|Active') : s__('AiGovernance|Inactive') }}
              </gl-badge>
            </div>
            <div class="gl-text-lg gl-text-subtle">{{ s__('AiGovernance|Anthropic') }}</div>
          </div>

          <div class="gl-flex gl-shrink-0 gl-items-center gl-gap-2">
            <gl-loading-icon v-if="isLoading" size="sm" />
            <gl-button
              v-else-if="showEnableButton"
              :href="setupPath"
              data-testid="claude-integration-enable"
            >
              {{ s__('AiGovernance|Enable') }}
            </gl-button>
            <gl-disclosure-dropdown
              v-else-if="isEnabled"
              icon="ellipsis_v"
              category="tertiary"
              no-caret
              text-sr-only
              placement="bottom-end"
              :toggle-text="s__('AiGovernance|More options for Claude')"
              :items="actionItems"
              data-testid="claude-integration-actions"
            />
          </div>
        </div>

        <p class="gl-mb-0 gl-mt-3 gl-line-clamp-2">
          {{
            s__(
              'AiGovernance|Your team can use Claude with your GitLab projects, with access and tool permissions you control.',
            )
          }}
        </p>
      </div>
    </div>

    <gl-alert
      v-if="loadError"
      variant="danger"
      :dismissible="false"
      data-testid="claude-integration-load-error"
    >
      {{
        s__('AiGovernance|Could not load the Claude integration. Refresh the page to try again.')
      }}
    </gl-alert>
  </article>
</template>
