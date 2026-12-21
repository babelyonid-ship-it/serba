<script>
import {
  GlAlert,
  GlBadge,
  GlButton,
  GlDisclosureDropdown,
  GlLoadingIcon,
  GlTab,
  GlTabs,
} from '@gitlab/ui';
import claudeLogo from 'ee_images/agent_logos/claude.svg?url';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { s__ } from '~/locale';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import { CLAUDE_TAB_CONFIGURATION, CLAUDE_TAB_CONNECTED_USERS } from '../constants';
import getClaudeIntegrationQuery from '../graphql/claude_integration.query.graphql';
import ClaudeConfiguration from './claude_configuration.vue';

export default {
  name: 'ClaudePage',
  components: {
    ClaudeConfiguration,
    GlAlert,
    GlBadge,
    GlButton,
    GlDisclosureDropdown,
    GlLoadingIcon,
    GlTab,
    GlTabs,
    PageHeading,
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
    // While the state is loading or unknown, either action could be the wrong one to offer.
    canAct() {
      return this.canManage && !this.isLoading && !this.loadError;
    },
    boundary() {
      return this.integration?.boundary ?? null;
    },
    actionItems() {
      return [{ text: s__('AiGovernance|Edit configuration'), href: this.editPath }];
    },
  },
  claudeLogo,
  CLAUDE_TAB_CONFIGURATION,
  CLAUDE_TAB_CONNECTED_USERS,
};
</script>

<template>
  <div class="gl-max-w-4xl">
    <page-heading>
      <template #heading-wrapper>
        <div class="gl-flex gl-min-w-0 gl-items-center gl-gap-4">
          <span
            class="gl-border gl-flex gl-h-9 gl-w-9 gl-shrink-0 gl-items-center gl-justify-center gl-rounded-lg gl-border-default gl-bg-subtle"
          >
            <img :src="$options.claudeLogo" :alt="''" class="gl-h-7 gl-w-7" />
          </span>
          <div class="gl-flex gl-min-w-0 gl-flex-wrap gl-items-center gl-gap-3">
            <h1 class="gl-heading-1 !gl-m-0 gl-wrap-anywhere" data-testid="page-heading">
              {{ s__('AiGovernance|Claude') }}
            </h1>
            <gl-badge
              v-if="integration"
              :variant="isEnabled ? 'success' : 'neutral'"
              :icon="isEnabled ? 'check-circle' : null"
              data-testid="claude-page-state"
            >
              {{ isEnabled ? s__('AiGovernance|Active') : s__('AiGovernance|Inactive') }}
            </gl-badge>
          </div>
        </div>
      </template>
      <template v-if="canAct" #actions>
        <gl-disclosure-dropdown
          v-if="isEnabled"
          icon="ellipsis_v"
          category="tertiary"
          no-caret
          text-sr-only
          placement="bottom-end"
          :toggle-text="s__('AiGovernance|More options for Claude')"
          :items="actionItems"
          data-testid="claude-page-actions"
        />
        <gl-button v-else :href="setupPath" data-testid="claude-page-enable">
          {{ s__('AiGovernance|Enable') }}
        </gl-button>
      </template>
      <template #description>
        {{ s__('AiGovernance|Review how Claude is set up and who is using it.') }}
      </template>
    </page-heading>

    <!-- Above the tabs, so the error shows whichever tab the page opened on. -->
    <gl-alert v-if="loadError" variant="danger" :dismissible="false" class="gl-mb-5">
      {{
        s__('AiGovernance|Could not load the Claude integration. Refresh the page to try again.')
      }}
    </gl-alert>

    <gl-tabs sync-active-tab-with-query-params>
      <gl-tab
        :title="s__('AiGovernance|Configuration')"
        :query-param-value="$options.CLAUDE_TAB_CONFIGURATION"
      >
        <gl-loading-icon v-if="isLoading" size="lg" class="gl-mt-5" />
        <claude-configuration
          v-else-if="!loadError"
          class="gl-mt-5"
          :enabled="isEnabled"
          :boundary="boundary"
        />
      </gl-tab>
      <!-- @todo List the users once the connector has a members API: https://gitlab.com/gitlab-org/gitlab/-/work_items/635722 -->
      <gl-tab
        :title="s__('AiGovernance|Member access')"
        :query-param-value="$options.CLAUDE_TAB_CONNECTED_USERS"
      />
    </gl-tabs>
  </div>
</template>
