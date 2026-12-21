<script>
import { s__, sprintf } from '~/locale';

export default {
  name: 'MigrationSteps',
  props: {
    currentStep: {
      type: Number,
      required: true,
    },
  },
  computed: {
    steps() {
      return [
        s__('SecretsManagerMigration|Select variables'),
        s__('SecretsManagerMigration|Review'),
        s__('SecretsManagerMigration|Create secrets'),
      ];
    },
    ariaLabel() {
      return sprintf(s__('SecretsManagerMigration|Step %{current} of %{total}'), {
        current: this.currentStep,
        total: this.steps.length,
      });
    },
  },
  methods: {
    isCurrent(index) {
      return index + 1 === this.currentStep;
    },
  },
};
</script>

<template>
  <ol
    class="gl-m-0 gl-flex gl-list-none gl-items-center gl-justify-center gl-gap-4 gl-p-0"
    :aria-label="ariaLabel"
  >
    <li
      v-for="(step, index) in steps"
      :key="step"
      :aria-current="isCurrent(index) ? 'step' : null"
      class="gl-flex gl-items-center gl-gap-2 gl-rounded-full gl-p-1"
      :class="
        isCurrent(index) ? 'gl-bg-strong gl-pr-4 gl-font-semibold gl-text-strong' : 'gl-text-subtle'
      "
    >
      <span
        class="gl-flex gl-h-6 gl-w-6 gl-items-center gl-justify-center gl-rounded-full"
        :class="isCurrent(index) ? 'gl-bg-neutral-1000 gl-text-neutral-0' : 'gl-bg-strong'"
        >{{ index + 1 }}</span
      >
      <span>{{ step }}</span>
    </li>
  </ol>
</template>
