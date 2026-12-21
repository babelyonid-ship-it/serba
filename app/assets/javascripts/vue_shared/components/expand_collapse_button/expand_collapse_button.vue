<script>
import { GlAnimatedChevronLgDownUpIcon, GlButton, GlTooltipDirective } from '@gitlab/ui';

export default {
  name: 'ExpandCollapseButton',
  components: { GlButton, GlAnimatedChevronLgDownUpIcon },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  props: {
    isCollapsed: {
      type: Boolean,
      required: true,
    },
    anchorId: {
      type: String,
      required: false,
      default: '',
    },
    size: {
      type: String,
      required: false,
      default: 'small',
      validator(value) {
        return ['small', 'medium'].includes(value);
      },
    },
    accessibleLabel: {
      type: String,
      required: true,
    },
    loading: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['click'],
  computed: {
    ariaExpandedAttr() {
      return this.isCollapsed ? 'false' : 'true';
    },
  },
};
</script>

<template>
  <gl-button
    v-gl-tooltip
    :aria-label="accessibleLabel"
    :aria-expanded="ariaExpandedAttr"
    :aria-controls="anchorId"
    :loading="loading"
    category="tertiary"
    :size="size"
    class="-gl-mr-2 !gl-p-0"
    @click="$emit('click')"
  >
    <gl-animated-chevron-lg-down-up-icon v-if="!loading" :is-on="!isCollapsed" variant="default" />
  </gl-button>
</template>
