<script>
import CiIcon from '~/vue_shared/components/ci_icon/ci_icon.vue';

// Browsers do not reliably break after these, so `gl-wrap-anywhere` would cut names mid-word.
const BREAK_AFTER_CHARACTERS = [':', '/', '_'];

/**
 * Component that renders both the CI icon status and the job name.
 * Used in
 *  - Badge component
 *  - Dropdown badge components
 */
export default {
  name: 'JobNameComponent',
  components: {
    CiIcon,
  },
  props: {
    name: {
      type: String,
      required: true,
    },
    status: {
      type: Object,
      required: true,
    },
    iconSize: {
      type: Number,
      required: false,
      default: 16,
    },
  },
  computed: {
    nameSegments() {
      const segments = [];
      let start = 0;

      for (let i = 0; i < this.name.length - 1; i += 1) {
        const next = this.name[i + 1];
        const canBreak =
          BREAK_AFTER_CHARACTERS.includes(this.name[i]) &&
          !BREAK_AFTER_CHARACTERS.includes(next) &&
          !/[\d\s]/.test(next);

        if (canBreak) {
          segments.push(this.name.slice(start, i + 1));
          start = i + 1;
        }
      }

      segments.push(this.name.slice(start));
      return segments;
    },
  },
};
</script>
<template>
  <span class="gl-flex gl-items-center">
    <ci-icon
      :size="iconSize"
      :status="status"
      :show-tooltip="false"
      :use-link="false"
      class="gl-leading-0"
    />
    <span
      class="gl-line-clamp-2 gl-pl-3 gl-text-left gl-wrap-anywhere"
      :title="name"
      data-testid="job-name-text"
    >
      <template v-for="(segment, index) in nameSegments" :key="index"
        >{{ segment }}<wbr v-if="index < nameSegments.length - 1"
      /></template>
    </span>
  </span>
</template>
