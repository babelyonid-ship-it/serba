<script>
import { GlDashboardPanel, GlSprintf } from '@gitlab/ui';
import { formatNumber } from '~/locale';

// Demo placeholder (https://gitlab.com/gitlab-org/gitlab/-/work_items/640829): replace with real framework
// results or remove before ai_governance_violations is enabled beyond the demo group.
/* eslint-disable @gitlab/require-i18n-strings -- framework names are user data once this reads real frameworks */
const FRAMEWORKS = [
  { id: 'eu-ai-act', name: 'EU AI Act', passing: 8, total: 9 },
  { id: 'nist-ai-rmf', name: 'NIST AI RMF', passing: 6, total: 9 },
];
/* eslint-enable @gitlab/require-i18n-strings */

export default {
  name: 'ProjectComplianceCard',
  components: {
    GlDashboardPanel,
    GlSprintf,
  },
  methods: {
    passingWidth({ passing, total }) {
      return `${(passing / total) * 100}%`;
    },
    formatNumber,
  },
  frameworks: FRAMEWORKS,
};
</script>

<template>
  <gl-dashboard-panel
    :title="s__('AiGovernance|Project compliance')"
    title-tag="h3"
    class="gl-h-full"
    data-testid="project-compliance-panel"
  >
    <template #body>
      <ul class="gl-m-0 gl-flex gl-list-none gl-flex-col gl-gap-6 gl-p-0">
        <li
          v-for="framework in $options.frameworks"
          :key="framework.id"
          data-testid="project-compliance-framework"
        >
          <p class="gl-mb-2 gl-font-bold gl-text-strong">{{ framework.name }}</p>
          <div class="gl-flex gl-h-3 gl-gap-1 gl-overflow-hidden" aria-hidden="true">
            <span
              class="gl-rounded-base gl-bg-green-500"
              :style="{ width: passingWidth(framework) }"
            ></span>
            <span class="gl-grow gl-rounded-base gl-bg-red-500"></span>
          </div>
          <p class="gl-mb-0 gl-mt-2 gl-text-sm gl-text-subtle">
            <gl-sprintf :message="s__('AiGovernance|Projects passing: %{passing} of %{total}')">
              <template #passing>
                <strong class="gl-text-strong">{{ formatNumber(framework.passing) }}</strong>
              </template>
              <template #total>{{ formatNumber(framework.total) }}</template>
            </gl-sprintf>
          </p>
        </li>
      </ul>
    </template>
    <template #footer>
      <p class="gl-border-t gl-mb-0 gl-pt-3 gl-text-sm gl-text-subtle">
        {{ s__('AiGovernance|Set by AI compliance frameworks') }}
      </p>
    </template>
  </gl-dashboard-panel>
</template>
