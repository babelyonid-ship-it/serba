<script>
import { GlBadge } from '@gitlab/ui';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';

export default {
  name: 'EventViolationBadge',
  components: {
    GlBadge,
  },
  mixins: [glFeatureFlagsMixin()],
  props: {
    event: {
      type: Object,
      required: true,
    },
  },
  computed: {
    hasViolation() {
      if (!this.glFeatures.aiGovernanceViolations) return false;

      // Only the call that raised a violation is marked, not the violation event it wrote.
      return this.event.complianceViolations?.length > 0;
    },
  },
};
</script>

<template>
  <gl-badge v-if="hasViolation" variant="danger" icon="warning" data-testid="event-violation-badge">
    {{ s__('AgentArtifacts|Violation') }}
  </gl-badge>
</template>
