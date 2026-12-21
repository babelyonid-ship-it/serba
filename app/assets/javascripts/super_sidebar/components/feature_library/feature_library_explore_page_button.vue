<script>
import { GlButton, GlIcon, GlSkeletonLoader } from '@gitlab/ui';
import { EXPLORE_TINT_CLASSES } from './constants';

export default {
  name: 'FeatureLibraryExplorePageButton',
  components: { GlButton, GlIcon, GlSkeletonLoader },
  props: {
    plan: {
      type: String,
      required: false,
      default: '',
    },
    title: {
      type: String,
      required: false,
      default: '',
    },
    subtitle: {
      type: String,
      required: false,
      default: '',
    },
    loading: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['select'],
  computed: {
    planClass() {
      return EXPLORE_TINT_CLASSES[this.plan];
    },
  },
};
</script>

<template>
  <div
    v-if="loading"
    class="gl-flex gl-w-full gl-items-center gl-rounded-xl gl-border-1 gl-border-solid gl-border-section gl-bg-subtle gl-p-5"
    data-testid="feature-library-explore-page-button-loading"
  >
    <div class="gl-w-30 gl-max-w-full">
      <gl-skeleton-loader :width="240" :height="38">
        <rect y="2" width="160" height="16" rx="4" />
        <rect y="24" width="200" height="12" rx="4" />
      </gl-skeleton-loader>
    </div>
  </div>

  <gl-button
    v-else
    class="feature-library-explore-page-trigger gl-group gl-mt-0 gl-overflow-hidden !gl-rounded-xl !gl-border-0 !gl-p-0"
    button-text-classes="gl-w-full !gl-my-0 !gl-py-0 !gl-whitespace-normal"
    data-testid="feature-library-explore-page-button"
    @click="$emit('select')"
  >
    <span
      class="feature-library-explore-page-button gl-border gl-flex gl-items-center gl-gap-4 gl-rounded-xl gl-border-section gl-bg-subtle gl-p-5 gl-text-left"
      :class="planClass"
    >
      <span class="gl-flex gl-min-w-0 gl-grow gl-flex-col gl-gap-2">
        <span
          class="gl-font-semibold gl-text-strong"
          data-testid="feature-library-explore-page-button-title"
        >
          {{ title }}
        </span>
        <span
          class="gl-text-sm gl-text-subtle"
          data-testid="feature-library-explore-page-button-subtitle"
        >
          {{ subtitle }}
        </span>
      </span>
      <gl-icon
        name="arrow-right"
        class="gl-shrink-0 gl-text-default gl-transition-transform group-hover:gl-translate-x-2 group-focus-visible:gl-translate-x-2 motion-reduce:gl-transition-none"
      />
    </span>
  </gl-button>
</template>
