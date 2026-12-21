<script>
import { GlCard, GlIcon } from '@gitlab/ui';
import { s__ } from '~/locale';
import { SBOM_INGESTED, TRIAGE_CAPABILITY_MARKERS } from 'ee/security_configuration/constants';
import { ATTACH_MODE_REPLACE, ATTACH_MODE_SET } from './constants';

export default {
  name: 'EnableScannersRolloutPlan',
  components: {
    GlCard,
    GlIcon,
  },
  inject: ['wizard'],
  computed: {
    hasAiCapability() {
      return Boolean(
        this.wizard.selectedProfiles[0]?.triggers?.some(
          (triggerType) => TRIAGE_CAPABILITY_MARKERS[triggerType]?.ai,
        ),
      );
    },
    replacesPreviousProfile() {
      // Without a mode step the attach mutation falls back to SET.
      return (
        !this.wizard.hasModeStep ||
        [ATTACH_MODE_SET, ATTACH_MODE_REPLACE].includes(this.wizard.attachMode)
      );
    },
    hasDependencyAutoRemediation() {
      return Boolean(this.wizard.selectedProfiles[0]?.triggers?.includes(SBOM_INGESTED));
    },
    steps() {
      return [
        {
          icon: 'play',
          eyebrow: s__('SecurityConfiguration|After you apply the profile'),
          title: s__('SecurityConfiguration|The profile is assigned'),
          descriptions: [
            this.replacesPreviousProfile
              ? s__(
                  "SecurityConfiguration|Applied to existing projects. Projects created later don't get it. Any profile they had before is removed.",
                )
              : s__(
                  "SecurityConfiguration|Applied to existing projects. Projects created later don't get it.",
                ),
          ],
        },
        {
          icon: 'check',
          eyebrow: s__('SecurityConfiguration|In batches'),
          title: s__('SecurityConfiguration|Rollout completes'),
          descriptions: [
            s__(
              "SecurityConfiguration|Larger groups take longer. We'll notify you if some projects fail.",
            ),
          ],
        },
        {
          icon: 'pipeline',
          eyebrow: s__('SecurityConfiguration|Next pipeline on a tracked branch'),
          title: s__('SecurityConfiguration|Capabilities start'),
          descriptions: [
            s__(
              'SecurityConfiguration|Capabilities set to On demand run only when you start them.',
            ),
            this.hasAiCapability && s__('SecurityConfiguration|Credits start to be spent.'),
          ].filter(Boolean),
        },
        {
          icon: 'history',
          eyebrow: s__('SecurityConfiguration|Ongoing'),
          title: s__('SecurityConfiguration|Everything else stays as it is'),
          descriptions: [
            s__('SecurityConfiguration|Existing vulnerabilities keep their state.'),
            this.hasDependencyAutoRemediation &&
              s__(
                'SecurityConfiguration|Dependency auto-remediation can still open merge requests for existing vulnerable dependencies.',
              ),
          ].filter(Boolean),
        },
      ];
    },
  },
};
</script>
<template>
  <gl-card class="gl-my-5" data-testid="rollout-plan">
    <template #header>
      <span class="gl-flex gl-items-center gl-gap-2">
        <gl-icon name="rocket" />
        <strong>{{ s__('SecurityConfiguration|Rollout plan') }}</strong>
      </span>
    </template>
    <ol class="gl-m-0 gl-list-none gl-p-0">
      <li
        v-for="(step, index) in steps"
        :key="step.title"
        class="gl-flex gl-gap-4"
        :class="{ 'gl-pb-5': index < steps.length - 1 }"
        data-testid="rollout-plan-step"
      >
        <span class="gl-flex gl-flex-col gl-items-center">
          <span
            class="gl-flex gl-h-7 gl-w-7 gl-shrink-0 gl-items-center gl-justify-center gl-rounded-full gl-bg-strong"
          >
            <gl-icon :name="step.icon" />
          </span>
          <span
            v-if="index < steps.length - 1"
            class="gl-border-l gl-mt-2 gl-grow gl-border-default"
          ></span>
        </span>
        <div>
          <div class="gl-text-subtle">{{ step.eyebrow }}</div>
          <strong class="gl-block">{{ step.title }}</strong>
          <p v-for="description in step.descriptions" :key="description" class="gl-m-0">
            {{ description }}
          </p>
        </div>
      </li>
    </ol>
  </gl-card>
</template>
