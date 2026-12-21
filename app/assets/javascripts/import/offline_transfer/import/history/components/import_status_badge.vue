<script>
import { GlBadge } from '@gitlab/ui';
import { STATUSES, STATUS_ICON_MAP } from '~/import_entities/constants';

export default {
  name: 'OfflineTransferImportStatusBadge',
  components: {
    GlBadge,
  },
  props: {
    status: {
      type: String,
      required: true,
    },
    hasFailures: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  computed: {
    // `partial` is client-side only — the API reports a finished import with
    // failures as `finished` plus `has_failures`.
    badgeStatus() {
      return this.status === STATUSES.FINISHED && this.hasFailures ? STATUSES.PARTIAL : this.status;
    },
    badge() {
      return STATUS_ICON_MAP[this.badgeStatus];
    },
  },
};
</script>

<template>
  <gl-badge v-if="badge" :icon="badge.icon" icon-optically-aligned :variant="badge.variant">
    {{ badge.text }}
  </gl-badge>
</template>
