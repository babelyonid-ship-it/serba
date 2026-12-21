<script>
import { GlAlert, GlLoadingIcon } from '@gitlab/ui';
import claudeLogo from 'ee_images/agent_logos/claude.svg?url';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { visitUrl } from '~/lib/utils/url_utility';
import { s__ } from '~/locale';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import getClaudeIntegrationQuery from '../graphql/claude_integration.query.graphql';
import enableClaudeIntegrationMutation from '../graphql/enable_claude_integration.mutation.graphql';
import ClaudeAboutCard from './claude_about_card.vue';
import ClaudeConfigurationForm from './claude_configuration_form.vue';

export default {
  name: 'ClaudeSetupPage',
  components: {
    ClaudeAboutCard,
    ClaudeConfigurationForm,
    GlAlert,
    GlLoadingIcon,
    PageHeading,
  },
  props: {
    groupFullPath: {
      type: String,
      required: true,
    },
    returnPath: {
      type: String,
      required: true,
    },
    claudePath: {
      type: String,
      required: true,
    },
  },
  data() {
    return {
      integration: null,
      loadError: false,
      hasLoaded: false,
      isRedirecting: false,
      isSubmitting: false,
      errorMessage: '',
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
      result() {
        // Enabling from this page updates the same cached state, so only the first result can redirect.
        if (this.hasLoaded) return;

        this.hasLoaded = true;

        if (this.integration?.enabled) {
          this.isRedirecting = true;
          visitUrl(this.claudePath);
        }
      },
      error(error) {
        // Without the current state, the form could set up an integration that is already on.
        this.loadError = true;
        Sentry.captureException(error);
      },
    },
  },
  computed: {
    isLoading() {
      return this.$apollo.queries.integration.loading;
    },
  },
  methods: {
    async enable({ boundary }) {
      if (this.isSubmitting) return;

      this.isSubmitting = true;
      this.errorMessage = '';

      try {
        const { data } = await this.$apollo.mutate({
          mutation: enableClaudeIntegrationMutation,
          variables: { groupPath: this.groupFullPath, boundary },
        });
        const payload = data?.claudeIntegrationEnable;

        if (!payload || payload.errors?.length) {
          this.failToEnable();
          return;
        }

        visitUrl(this.returnPath);
      } catch (error) {
        Sentry.captureException(error);
        this.failToEnable();
      }
    },
    failToEnable() {
      this.errorMessage = s__('AiGovernance|Could not enable Claude. Try again.');
      this.isSubmitting = false;
    },
  },
  claudeLogo,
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
          <h1 class="gl-heading-1 !gl-m-0 gl-wrap-anywhere" data-testid="page-heading">
            {{ s__('AiGovernance|Set up Claude') }}
          </h1>
        </div>
      </template>
      <template #description>
        {{
          s__(
            'AiGovernance|Choose what Claude can access. Users still approve access themselves on a consent screen.',
          )
        }}
      </template>
    </page-heading>

    <gl-loading-icon v-if="isLoading || isRedirecting" size="lg" />

    <gl-alert v-else-if="loadError" variant="danger" :dismissible="false">
      {{
        s__('AiGovernance|Could not load the Claude integration. Refresh the page to try again.')
      }}
    </gl-alert>

    <div v-else class="gl-flex gl-flex-col gl-gap-5">
      <claude-about-card />
      <claude-configuration-form
        :submit-text="s__('AiGovernance|Enable Claude')"
        :cancel-path="returnPath"
        :is-submitting="isSubmitting"
        :error-message="errorMessage"
        @submit="enable"
      />
    </div>
  </div>
</template>
