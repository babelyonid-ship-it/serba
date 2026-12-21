<script>
import { GlAlert, GlBadge, GlButton, GlLoadingIcon } from '@gitlab/ui';
import vulnerabilityDetailsQuery from 'ee/vulnerabilities/components/vulnerability_details/graphql/vulnerability_details.query.graphql';
import {
  SKILLGUARD_ANALYZER_VERDICTS,
  SKILLGUARD_SEVERITY_VERDICTS,
} from 'ee/ai/governance/constants';
import { parseSkillguardDetails } from 'ee/ai/governance/utils';
import RequestSkillRemoval from './request_skill_removal.vue';
import SkillVulnerabilityDetails from './skill_vulnerability_details.vue';

export default {
  name: 'SkillPanelView',
  components: {
    GlAlert,
    GlBadge,
    GlButton,
    GlLoadingIcon,
    RequestSkillRemoval,
    SkillVulnerabilityDetails,
  },
  props: {
    vulnerabilityId: {
      type: String,
      required: true,
    },
  },
  apollo: {
    skill: {
      query: vulnerabilityDetailsQuery,
      variables() {
        return { id: this.vulnerabilityId };
      },
      update(data) {
        return data.vulnerability;
      },
      error() {
        this.hasError = true;
      },
    },
  },
  data() {
    return {
      skill: null,
      hasError: false,
    };
  },
  computed: {
    loading() {
      return this.$apollo.queries.skill.loading;
    },
    analysis() {
      return parseSkillguardDetails(this.skill?.details);
    },
    verdict() {
      const bySeverity = SKILLGUARD_SEVERITY_VERDICTS[this.skill?.severity?.toLowerCase()];

      return (
        SKILLGUARD_ANALYZER_VERDICTS[this.analysis.verdict] ||
        SKILLGUARD_ANALYZER_VERDICTS[bySeverity] ||
        null
      );
    },
  },
};
</script>

<template>
  <div>
    <gl-loading-icon v-if="loading && !skill" size="lg" class="gl-mt-5" />

    <gl-alert v-else-if="hasError" variant="danger" :dismissible="false">
      {{ s__('AiGovernance|Failed to load this skill.') }}
    </gl-alert>

    <gl-alert v-else-if="!skill" variant="info" :dismissible="false" data-testid="skill-not-found">
      {{
        s__('AiGovernance|This skill could not be found, or you do not have permission to view it.')
      }}
    </gl-alert>

    <div v-else class="gl-flex gl-flex-col gl-gap-5" data-testid="skill-panel">
      <div class="gl-flex gl-flex-wrap gl-items-start gl-justify-between gl-gap-3">
        <gl-badge
          v-if="verdict"
          :variant="verdict.variant"
          :icon="verdict.icon"
          data-testid="skill-verdict"
          >{{ verdict.label }}</gl-badge
        >
        <gl-button
          :href="skill.vulnerabilityPath"
          icon="shield"
          class="gl-ml-auto"
          data-testid="skill-vulnerability-link"
          >{{ s__('AiGovernance|View in vulnerability report') }}</gl-button
        >
      </div>

      <request-skill-removal :skill="skill" @requested="$apollo.queries.skill.refetch()" />

      <skill-vulnerability-details :vulnerability="skill" />
    </div>
  </div>
</template>
