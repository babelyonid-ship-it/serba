<script>
import { GlFormCheckbox } from '@gitlab/ui';
import { uniqueId } from 'lodash-es';

export default {
  name: 'RuleCheckbox',
  components: {
    GlFormCheckbox,
  },
  props: {
    label: {
      type: String,
      required: true,
    },
    help: {
      type: String,
      required: false,
      default: '',
    },
    checked: {
      type: Boolean,
      required: true,
    },
  },
  emits: ['change'],
  data() {
    return {
      helpId: uniqueId('model-governance-help-'),
    };
  },
  methods: {
    onChange(checked) {
      this.$emit('change', Boolean(checked));
    },
  },
};
</script>

<template>
  <div>
    <!-- The input sits above its label, so a pointer on the box hits the checkbox itself. -->
    <gl-form-checkbox
      :checked="checked"
      :aria-describedby="help ? helpId : null"
      class="gl-mb-0 [&_.custom-control-input]:gl-z-1"
      @change="onChange"
      >{{ label }}</gl-form-checkbox
    >
    <p v-if="help" :id="helpId" class="gl-mb-0 gl-pl-6 gl-text-sm gl-text-subtle">{{ help }}</p>
  </div>
</template>
