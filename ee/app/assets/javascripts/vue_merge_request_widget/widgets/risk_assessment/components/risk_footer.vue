<script>
import { GlButton, GlLink, GlPopover } from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { projectCommitPath } from '~/lib/utils/path_helpers/repository';
import { truncateSha } from '~/lib/utils/text_utility';
import { sprintf } from '~/locale';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import { LAYER_COMMIT_LABELS } from '../constants';

export default {
  name: 'RiskFooter',
  components: {
    GlButton,
    GlLink,
    GlPopover,
    TimeAgoTooltip,
  },
  props: {
    projectPath: {
      type: String,
      required: true,
    },
    headSha: {
      type: String,
      required: true,
    },
    completedAt: {
      type: String,
      required: false,
      default: null,
    },
    criteriaFiles: {
      type: Array,
      required: false,
      default: () => [],
    },
  },
  data() {
    return {
      aboutId: uniqueId('risk-about-'),
      containerId: uniqueId('risk-about-container-'),
    };
  },
  computed: {
    commitPath() {
      return projectCommitPath(this.projectPath, this.headSha);
    },
    criteria() {
      return this.criteriaFiles.map((source) => {
        const text = sprintf(
          LAYER_COMMIT_LABELS[source.layer],
          { commit: truncateSha(source.commitSha) },
          false,
        );
        return { text, href: source.webPath };
      });
    },
  },
  methods: {
    truncateSha,
  },
};
</script>

<template>
  <div :id="containerId">
    <gl-button :id="aboutId" category="tertiary" size="small" icon="information-o">
      {{ s__('RiskAssessment|About this assessment') }}
    </gl-button>
    <gl-popover :target="aboutId" :container="containerId" placement="top" triggers="hover focus">
      <template #title>{{ s__('RiskAssessment|About this assessment') }}</template>
      <dl class="gl-mb-0" data-testid="risk-about">
        <div class="gl-mb-1 gl-flex gl-gap-3">
          <dt class="gl-w-11 gl-shrink-0 gl-font-normal gl-text-subtle">
            {{ s__('RiskAssessment|Commit') }}
          </dt>
          <dd class="gl-mb-0 gl-font-monospace">
            <gl-link :href="commitPath">{{ truncateSha(headSha) }}</gl-link>
          </dd>
        </div>
        <div v-if="completedAt" class="gl-mb-1 gl-flex gl-gap-3">
          <dt class="gl-w-11 gl-shrink-0 gl-font-normal gl-text-subtle">
            {{ s__('RiskAssessment|Finished') }}
          </dt>
          <dd class="gl-mb-0"><time-ago-tooltip :time="completedAt" /></dd>
        </div>
        <div v-if="criteria.length" class="gl-flex gl-gap-3">
          <dt class="gl-w-11 gl-shrink-0 gl-font-normal gl-text-subtle">
            {{ s__('RiskAssessment|Criteria') }}
          </dt>
          <dd class="gl-mb-0">
            <div v-for="(file, index) in criteria" :key="index">
              <gl-link v-if="file.href" :href="file.href">{{ file.text }}</gl-link>
              <template v-else>{{ file.text }}</template>
            </div>
          </dd>
        </div>
      </dl>
    </gl-popover>
  </div>
</template>
