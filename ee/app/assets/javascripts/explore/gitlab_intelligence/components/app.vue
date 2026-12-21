<script>
import { GlAlert, GlLoadingIcon } from '@gitlab/ui';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { FEATURE_FLAGS, isFeatureFlagEnabled } from '../feature_flags';
import getGitlabIntelligenceConfigQuery from '../graphql/get_gitlab_intelligence_config.query.graphql';
import GitlabIntelligenceConfigProvider from './config_provider.vue';

export default {
  name: 'GitlabIntelligenceApp',
  components: {
    GitlabIntelligenceConfigProvider,
    GlAlert,
    GlLoadingIcon,
  },
  data() {
    return {
      config: null,
    };
  },
  apollo: {
    config: {
      query: getGitlabIntelligenceConfigQuery,
      update: ({ gitlabIntelligenceConfig }) => gitlabIntelligenceConfig,
      error(error) {
        this.config = null;
        Sentry.captureException(error);
      },
    },
  },
  computed: {
    isLoading() {
      return this.$apollo.queries.config.loading;
    },
    hasModernTheme() {
      return isFeatureFlagEnabled(FEATURE_FLAGS.ANALYTICS_DASHBOARD_THEMES);
    },
  },
};
</script>

<template>
  <!-- The app's styles are scoped to this class, as an MFE's are to its own prefix. -->
  <div class="gitlab-intelligence" :class="{ 'gitlab-intelligence-modern': hasModernTheme }">
    <gl-loading-icon v-if="isLoading" size="lg" class="gl-mt-6" />
    <gitlab-intelligence-config-provider v-else-if="config" :config="config">
      <router-view />
    </gitlab-intelligence-config-provider>
    <gl-alert v-else variant="danger" :dismissible="false" class="gl-mt-5">
      {{ s__('GitLabIntelligence|GitLab Intelligence could not load. Refresh the page.') }}
    </gl-alert>
  </div>
</template>
