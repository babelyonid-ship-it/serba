<script>
import { GlBadge, GlButton, GlSprintf } from '@gitlab/ui';
import { formatNumber, n__, sprintf } from '~/locale';
import MrWidget from '~/vue_merge_request_widget/components/widget/widget.vue';
import SeverityMeter from 'ee/vue_shared/components/severity_meter/severity_meter.vue';
import RiskNextSteps from './components/risk_next_steps.vue';
import RiskAssessmentDetails from './components/risk_assessment_details.vue';
import { getRiskAssessmentSummary } from './utils';

export default {
  name: 'WidgetRiskAssessment',
  components: {
    GlBadge,
    GlButton,
    GlSprintf,
    MrWidget,
    RiskNextSteps,
    RiskAssessmentDetails,
    SeverityMeter,
  },
  props: {
    riskAssessment: {
      type: Object,
      required: false,
      default: null,
    },
    projectPath: {
      type: String,
      required: true,
    },
    isLoading: {
      type: Boolean,
      required: false,
      default: false,
    },
    hasError: {
      type: Boolean,
      required: false,
      default: false,
    },
    canRefresh: {
      type: Boolean,
      required: false,
      default: false,
    },
    isSubmitting: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['refresh'],
  computed: {
    state() {
      return getRiskAssessmentSummary(this.riskAssessment);
    },
    unassessedText() {
      const count = this.state.unassessedFilesCount;
      return sprintf(
        n__(
          'RiskAssessment|%{count} file not assessed',
          'RiskAssessment|%{count} files not assessed',
          count,
        ),
        { count: formatNumber(count) },
      );
    },
    skippedText() {
      const count = this.state.skippedAreasCount;
      return sprintf(
        n__('RiskAssessment|%{count} area skipped', 'RiskAssessment|%{count} areas skipped', count),
        { count: formatNumber(count) },
      );
    },
    showRetry() {
      return this.hasError || (this.state.isFailed && this.canRefresh);
    },
  },
};
</script>

<template>
  <div class="mr-section-container">
    <mr-widget
      :error-text="s__('RiskAssessment|Failed to load the risk assessment')"
      :status-icon-name="state.statusIconName"
      :has-error="hasError"
      :is-collapsible="!hasError && state.isCollapsible"
      :expand-button-label="s__('RiskAssessment|Expand risk assessment details')"
      :collapse-button-label="s__('RiskAssessment|Collapse risk assessment details')"
      widget-name="WidgetRiskAssessment"
      class="mr-widget-section"
    >
      <template v-if="!hasError && !state.isFailed" #status-icon>
        <severity-meter
          :severity="state.meterSeverity"
          :label="state.meterLabel"
          :loading="state.isRunning || isLoading"
          :class="{ 'gl-opacity-5': state.isStale }"
          class="gl-mr-3 gl-mt-1 gl-self-start"
        />
      </template>

      <template #summary>
        <div class="gl-flex gl-flex-wrap gl-items-center gl-gap-3">
          <span data-testid="risk-summary">
            <gl-sprintf :message="state.summaryTitle">
              <template #bold="{ content }">
                <strong>{{ content }}</strong>
              </template>
            </gl-sprintf>
          </span>
          <span v-if="state.coverageText" class="gl-text-subtle">
            {{ state.coverageText }}
          </span>
          <gl-badge v-if="state.isPartial" variant="warning" icon="dotted-circle">
            {{ unassessedText }}
          </gl-badge>
          <gl-badge v-if="state.skippedAreasCount" variant="warning" icon="warning">
            {{ skippedText }}
          </gl-badge>
        </div>
        <p v-if="state.summaryDetail" class="gl-mb-0 gl-mt-1 gl-text-sm gl-text-subtle">
          {{ state.summaryDetail }}
        </p>
        <risk-next-steps v-if="state.nextSteps.length" :steps="state.nextSteps" class="gl-mt-1" />
      </template>

      <template v-if="showRetry" #action-buttons>
        <gl-button
          size="small"
          icon="retry"
          :loading="isSubmitting"
          data-testid="risk-retry"
          @click="$emit('refresh')"
        >
          {{ s__('RiskAssessment|Retry') }}
        </gl-button>
      </template>

      <template #content>
        <risk-assessment-details
          :risk-assessment="riskAssessment"
          :project-path="projectPath"
          class="gl-px-4 gl-py-3"
        />
      </template>
    </mr-widget>
  </div>
</template>
