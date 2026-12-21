<script>
import { GlFormCheckbox, GlFormGroup, GlTooltipDirective } from '@gitlab/ui';
import { s__ } from '~/locale';

export default {
  name: 'DuoProjectMemoryForm',
  components: {
    GlFormCheckbox,
    GlFormGroup,
  },
  directives: {
    tooltip: GlTooltipDirective,
  },
  props: {
    duoProjectMemoryEnabled: {
      type: Boolean,
      required: true,
    },
    disabledCheckbox: {
      type: Boolean,
      required: false,
      default: false,
    },
    instanceLevel: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['change'],
  computed: {
    helpText() {
      return this.instanceLevel
        ? s__(
            "DuoWorkflowSettings|Let users save what GitLab Duo remembers about each project on this instance. When it's off, GitLab Duo doesn't use or save project memory. Saved project memory is kept.",
          )
        : s__(
            "DuoWorkflowSettings|Let users save what GitLab Duo remembers about each of this group's projects. When it's off, GitLab Duo doesn't use or save project memory. Saved project memory is kept.",
          );
    },
  },
  methods: {
    checkboxChanged(value) {
      this.$emit('change', value);
    },
    disabledTooltip() {
      return this.disabledCheckbox
        ? s__('AiPowered|This setting only applies when GitLab Duo is available.')
        : '';
    },
  },
};
</script>
<template>
  <gl-form-group :label="s__('DuoWorkflowSettings|Memory')">
    <gl-form-checkbox
      :checked="duoProjectMemoryEnabled"
      :disabled="disabledCheckbox"
      data-testid="duo-project-memory-enabled-checkbox"
      @change="checkboxChanged"
    >
      <span v-tooltip="disabledTooltip()">{{
        s__('DuoWorkflowSettings|Allow project memory')
      }}</span>
      <template #help>
        {{ helpText }}
      </template>
    </gl-form-checkbox>
  </gl-form-group>
</template>
