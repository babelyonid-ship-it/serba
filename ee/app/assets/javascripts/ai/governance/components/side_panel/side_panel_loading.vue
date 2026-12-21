<script>
import { GlAlert, GlLoadingIcon } from '@gitlab/ui';
import GovernanceDrawer from './governance_drawer.vue';

// Shown while the side panel loads, so a click opens the drawer at once. As the async
// component's errorComponent it gets `error`, and says the panel could not load.
export default {
  name: 'SidePanelLoading',
  components: {
    GlAlert,
    GlLoadingIcon,
    GovernanceDrawer,
  },
  inject: {
    aiGovernanceGaLayout: { default: false },
  },
  props: {
    error: {
      type: Error,
      required: false,
      default: null,
    },
  },
  emits: ['close'],
  mounted() {
    document.addEventListener('keydown', this.closeOnEscape);
  },
  beforeUnmount() {
    document.removeEventListener('keydown', this.closeOnEscape);
  },
  methods: {
    closeOnEscape({ key }) {
      if (key === 'Escape' && !document.body.classList.contains('modal-open')) {
        this.$emit('close');
      }
    },
  },
};
</script>

<template>
  <governance-drawer
    v-if="aiGovernanceGaLayout"
    :title="error ? __('Error') : __('Loading')"
    @close="$emit('close')"
  >
    <gl-alert v-if="error" variant="danger" :dismissible="false">
      {{ __('An error occurred while loading a section of this page.') }}
    </gl-alert>
    <gl-loading-icon v-else size="lg" class="gl-mt-5" />
  </governance-drawer>
</template>
