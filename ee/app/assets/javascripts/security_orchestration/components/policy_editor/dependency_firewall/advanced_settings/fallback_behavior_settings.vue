<script>
import { GlAlert, GlCard, GlSegmentedControl } from '@gitlab/ui';
import { isPlainObject, kebabCase } from 'lodash-es';
import HelpPopover from '~/vue_shared/components/help_popover.vue';
import FieldRow from '../components/field_row.vue';
import { ENFORCEMENT_WARN, FALLBACK_ACTION_OPTIONS } from '../constants';
import { getFallbackBehavior, getVisibleFallbackCases } from '../utils';

export default {
  name: 'FallbackBehaviorSettings',
  FALLBACK_ACTION_OPTIONS,
  components: { GlAlert, GlCard, GlSegmentedControl, FieldRow, HelpPopover },
  props: {
    policy: {
      type: Object,
      required: true,
    },
    enforcementType: {
      type: String,
      required: true,
    },
  },
  emits: ['update-property', 'remove-property'],
  computed: {
    fallbackBehavior() {
      return getFallbackBehavior(this.policy);
    },
    cases() {
      return getVisibleFallbackCases(this.policy).map((fallbackCase) => ({
        ...fallbackCase,
        helpOptions: { content: fallbackCase.help },
      }));
    },
    hasInvalidAction() {
      const { fallback_behavior: fallbackBehavior } = this.policy;

      if (fallbackBehavior === undefined) return false;
      if (!isPlainObject(fallbackBehavior)) return true;

      return this.cases.some(
        ({ key }) =>
          key in fallbackBehavior &&
          !FALLBACK_ACTION_OPTIONS.some(({ value }) => value === fallbackBehavior[key]),
      );
    },
    isWarnOnly() {
      return this.enforcementType === ENFORCEMENT_WARN;
    },
  },
  methods: {
    rowId({ key }) {
      return `fallback-behavior-${kebabCase(key)}`;
    },
    selectedAction({ key, defaultAction }) {
      return String(key in this.fallbackBehavior ? this.fallbackBehavior[key] : defaultAction);
    },
    updateAction({ key, defaultAction }, action) {
      if (!this.hasInvalidAction && action === this.selectedAction({ key, defaultAction })) return;

      const { [key]: previousAction, ...otherActions } = this.fallbackBehavior;
      const updated =
        action === defaultAction ? otherActions : { ...this.fallbackBehavior, [key]: action };

      if (Object.keys(updated).length) {
        this.$emit('update-property', 'fallback_behavior', updated);
      } else {
        this.$emit('remove-property', 'fallback_behavior');
      }
    },
  },
};
</script>

<template>
  <gl-card>
    <template #header>
      <h4 class="gl-m-0 gl-text-base">
        {{ s__('SecurityOrchestration|When data is unavailable') }}
      </h4>
    </template>

    <gl-alert
      v-if="hasInvalidAction"
      variant="danger"
      :dismissible="false"
      class="gl-mb-5"
      data-testid="fallback-behavior-error"
    >
      {{
        s__('SecurityOrchestration|Invalid fallback value detected. Please update your selection.')
      }}
    </gl-alert>

    <field-row
      v-for="(fallbackCase, index) in cases"
      :key="fallbackCase.key"
      :label="fallbackCase.label"
      :label-id="`${rowId(fallbackCase)}-label`"
      :last="index === cases.length - 1"
      wide-label
      :data-testid="rowId(fallbackCase)"
    >
      <template #label-suffix>
        <help-popover
          icon="information-o"
          class="gl-ml-2"
          trigger-class="!gl-text-subtle"
          :aria-label="fallbackCase.helpLabel"
          :options="fallbackCase.helpOptions"
          :data-testid="`${rowId(fallbackCase)}-help`"
        />
      </template>
      <gl-segmented-control
        :value="selectedAction(fallbackCase)"
        :options="$options.FALLBACK_ACTION_OPTIONS"
        :aria-labelledby="`${rowId(fallbackCase)}-label`"
        @input="updateAction(fallbackCase, $event)"
      />
    </field-row>

    <p v-if="isWarnOnly" class="gl-mb-0 gl-mt-5 gl-text-subtle" data-testid="warn-only-note">
      {{ s__('SecurityOrchestration|This policy only warns, so Block warns too.') }}
    </p>
  </gl-card>
</template>
