<script>
import { GlBadge, GlButton } from '@gitlab/ui';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { humanize } from '~/lib/utils/text_utility';
import { projectSecurityComplianceViolationPath } from 'ee/lib/utils/path_helpers/project';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import { statusesInfo } from 'ee/compliance_dashboard/components/standards_adherence_report/components/details_drawer/statuses_info';
import {
  COMPLIANCE_STATUS_BADGE_VARIANTS,
  COMPLIANCE_STATUS_OPTIONS,
} from 'ee/vue_shared/compliance/constants';

export default {
  name: 'ViolationsSection',
  components: {
    CrudComponent,
    GlBadge,
    GlButton,
  },
  mixins: [glFeatureFlagsMixin()],
  inject: {
    // Empty unless the user can create policies in the top-level group's policy store.
    policyStorePath: { default: '' },
  },
  props: {
    violations: {
      type: Array,
      required: true,
    },
  },
  computed: {
    items() {
      return this.violations.map((violation) => {
        const status = violation.status?.toLowerCase();
        const controlName = violation.complianceControl?.name;
        const projectFullPath = violation.project?.fullPath;
        const violationId = getIdFromGraphQLId(violation.id);

        return {
          id: violation.id,
          path:
            projectFullPath && violationId
              ? projectSecurityComplianceViolationPath(projectFullPath, violationId)
              : null,
          policyPath: this.glFeatures.aiGovernanceViolations ? this.policyStorePath : '',
          controlTitle: statusesInfo[controlName]?.title || humanize(controlName || ''),
          statusText:
            COMPLIANCE_STATUS_OPTIONS.find((option) => option.value === status)?.text || status,
          statusVariant: COMPLIANCE_STATUS_BADGE_VARIANTS[status] || 'neutral',
        };
      });
    },
  },
};
</script>

<template>
  <crud-component
    :title="s__('AgentArtifacts|Violations')"
    :count="violations.length"
    icon="warning"
    is-collapsible
    data-testid="violations-section"
  >
    <ul class="gl-m-0 gl-list-none gl-p-0">
      <li
        v-for="item in items"
        :key="item.id"
        class="gl-border-b gl-flex gl-flex-wrap gl-items-center gl-justify-between gl-gap-3 gl-py-3 last:gl-border-b-0"
        data-testid="violation-item"
      >
        <div class="gl-flex gl-min-w-0 gl-items-center gl-gap-3">
          <gl-badge :variant="item.statusVariant" data-testid="violation-status">
            {{ item.statusText }}
          </gl-badge>
          <span class="gl-break-words" data-testid="violation-control">{{
            item.controlTitle
          }}</span>
        </div>
        <div class="gl-flex gl-flex-wrap gl-gap-3">
          <gl-button
            v-if="item.path"
            :href="item.path"
            size="small"
            data-testid="view-violation-button"
          >
            {{ s__('AgentArtifacts|View violation') }}
          </gl-button>
          <gl-button
            v-if="item.policyPath"
            :href="item.policyPath"
            size="small"
            data-testid="create-policy-button"
          >
            {{ s__('AgentArtifacts|Create policy') }}
          </gl-button>
        </div>
      </li>
    </ul>
  </crud-component>
</template>
