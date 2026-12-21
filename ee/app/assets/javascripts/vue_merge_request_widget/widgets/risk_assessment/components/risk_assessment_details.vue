<script>
import { GlAlert, GlBadge, GlSprintf } from '@gitlab/ui';
import { LAYER_LABELS } from '../constants';
import {
  formatFilesCount,
  getAssessedAreas,
  getSkippedAreas,
  getUnassessedFilesCount,
} from '../utils';
import RiskAreaRow from './risk_area_row.vue';
import RiskFooter from './risk_footer.vue';

export default {
  name: 'RiskAssessmentDetails',
  components: {
    GlAlert,
    GlBadge,
    GlSprintf,
    RiskAreaRow,
    RiskFooter,
  },
  props: {
    riskAssessment: {
      type: Object,
      required: true,
    },
    projectPath: {
      type: String,
      required: true,
    },
  },
  computed: {
    assessedAreas() {
      return getAssessedAreas(this.riskAssessment.areaResults);
    },
    skippedAreas() {
      return getSkippedAreas(this.riskAssessment.areaResults);
    },
    unassessedFilesCount() {
      return getUnassessedFilesCount(this.riskAssessment);
    },
    unassessedFilesText() {
      return formatFilesCount(this.unassessedFilesCount);
    },
  },
  LAYER_LABELS,
};
</script>

<template>
  <div class="gl-flex gl-flex-col gl-gap-3">
    <ul v-if="assessedAreas.length" class="gl-m-0 gl-list-none gl-p-0">
      <risk-area-row v-for="(area, index) in assessedAreas" :key="index" :area="area" />
    </ul>

    <div
      v-if="unassessedFilesCount"
      class="gl-flex gl-items-start gl-gap-3 gl-rounded-base gl-border-1 gl-border-dashed gl-border-strong gl-p-3"
      data-testid="risk-unassessed"
    >
      <gl-badge variant="neutral" icon="dotted-circle" class="gl-shrink-0">
        {{ s__('RiskAssessment|Not assessed') }}
      </gl-badge>
      <div class="gl-min-w-0 gl-grow">
        <template v-if="skippedAreas.length">
          <p class="gl-mb-0">
            {{
              s__(
                'RiskAssessment|No valid risk area matches these files, so GitLab Duo did not assess them.',
              )
            }}
          </p>
          <p class="gl-mb-0 gl-mt-1 gl-text-sm gl-text-subtle">
            {{
              s__(
                'RiskAssessment|Files that match a skipped area are not assessed until the area is fixed.',
              )
            }}
          </p>
        </template>
        <p v-else class="gl-mb-0">
          {{
            s__(
              'RiskAssessment|No risk area matches these files, so GitLab Duo did not assess them.',
            )
          }}
        </p>
      </div>
      <span class="gl-shrink-0 gl-text-sm gl-text-subtle">{{ unassessedFilesText }}</span>
    </div>

    <gl-alert
      v-if="skippedAreas.length"
      variant="warning"
      :dismissible="false"
      :title="s__('RiskAssessment|Some areas in your criteria files were skipped')"
      data-testid="risk-skipped-areas"
    >
      <ul class="gl-mb-0 gl-pl-5">
        <li v-for="(area, index) in skippedAreas" :key="index">
          <gl-sprintf :message="s__('RiskAssessment|%{name} (%{layer}): %{reason}')">
            <template #name>
              <strong>{{ area.name }}</strong>
            </template>
            <template #layer>{{ $options.LAYER_LABELS[area.layer] }}</template>
            <template #reason>{{ area.reason }}</template>
          </gl-sprintf>
        </li>
      </ul>
    </gl-alert>

    <risk-footer
      v-if="riskAssessment.headSha"
      :project-path="projectPath"
      :head-sha="riskAssessment.headSha"
      :completed-at="riskAssessment.completedAt"
      :criteria-files="riskAssessment.criteriaFiles"
    />
  </div>
</template>
