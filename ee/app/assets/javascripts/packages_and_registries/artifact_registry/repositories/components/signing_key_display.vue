<script>
import { GlBadge } from '@gitlab/ui';
import { s__, sprintf } from '~/locale';
import ClipboardButton from '~/vue_shared/components/clipboard_button.vue';

export default {
  name: 'ArtifactRegistrySigningKeyDisplay',
  components: {
    ClipboardButton,
    GlBadge,
  },
  props: {
    fingerprint: {
      type: String,
      required: false,
      default: null,
    },
    name: {
      type: String,
      required: false,
      default: null,
    },
    isDefault: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  computed: {
    copyTitle() {
      return this.name
        ? sprintf(s__('ArtifactRegistry|Copy fingerprint of %{name}'), { name: this.name })
        : s__('ArtifactRegistry|Copy fingerprint');
    },
  },
};
</script>

<template>
  <div class="gl-flex gl-flex-col gl-gap-1">
    <span v-if="name">
      <span data-testid="signing-key-name">{{ name }}</span>
      <gl-badge v-if="isDefault" class="gl-ml-2" data-testid="signing-key-default-badge">
        {{ s__('ArtifactRegistry|Default') }}
      </gl-badge>
    </span>
    <div v-if="fingerprint" class="gl-flex gl-items-center gl-gap-2">
      <span class="gl-break-all gl-font-monospace" data-testid="signing-key-fingerprint">{{
        fingerprint
      }}</span>
      <clipboard-button
        :text="fingerprint"
        :title="copyTitle"
        category="tertiary"
        size="small"
        class="gl-shrink-0"
      />
    </div>
  </div>
</template>
