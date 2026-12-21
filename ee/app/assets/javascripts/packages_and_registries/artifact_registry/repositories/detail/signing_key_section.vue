<script>
import { GlBadge, GlSprintf } from '@gitlab/ui';
import { n__, s__ } from '~/locale';
import ClipboardButton from '~/vue_shared/components/clipboard_button.vue';
import { isRotatingSigningKey } from '../../utils';

export default {
  name: 'ArtifactRegistrySigningKeySection',
  components: {
    ClipboardButton,
    GlBadge,
    GlSprintf,
  },
  props: {
    settings: {
      type: Object,
      required: true,
    },
    keyUrl: {
      type: String,
      required: false,
      default: null,
    },
  },
  computed: {
    rows() {
      const { signingKeyFingerprint, secondarySigningKeyFingerprint } = this.settings;
      const rows = [
        {
          testId: 'current',
          message: s__('ArtifactRegistry|Signing key fingerprint: %{fingerprint}'),
          value: signingKeyFingerprint,
          copyTitle: s__('ArtifactRegistry|Copy signing key fingerprint'),
        },
      ];

      if (this.isRotating) {
        rows.push({
          testId: 'secondary',
          message: s__('ArtifactRegistry|Secondary signing key fingerprint: %{fingerprint}'),
          value: secondarySigningKeyFingerprint,
          copyTitle: s__('ArtifactRegistry|Copy secondary signing key fingerprint'),
        });
      }

      if (this.keyUrl) {
        rows.push({
          testId: 'url',
          message: s__('ArtifactRegistry|Key URL: %{url}'),
          value: this.keyUrl,
          copyTitle: s__('ArtifactRegistry|Copy key URL'),
        });
      }

      return rows.filter(({ value }) => value);
    },
    publicKeyBlocks() {
      const { signingKeyId, signingKey, secondarySigningKeyId, secondarySigningKey } =
        this.settings;
      const keys = [
        [signingKeyId, signingKey],
        [secondarySigningKeyId, secondarySigningKey],
      ].filter(([id]) => id);

      // Copy every key the settings name, as `repomd.xml.key` serves them, or nothing: a failed read,
      // or a key cached from before a rotation, would otherwise copy a partial or stale set.
      if (keys.some(([id, key]) => key?.id !== id)) return [];

      return keys.map(([, { publicKey }]) =>
        publicKey.endsWith('\n') ? publicKey : `${publicKey}\n`,
      );
    },
    publicKeys() {
      return this.publicKeyBlocks.join('');
    },
    publicKeysLabel() {
      return n__(
        'ArtifactRegistry|Public key',
        'ArtifactRegistry|Public keys',
        this.publicKeyBlocks.length,
      );
    },
    copyPublicKeysTitle() {
      return n__(
        'ArtifactRegistry|Copy public key',
        'ArtifactRegistry|Copy public keys',
        this.publicKeyBlocks.length,
      );
    },
    isRotating() {
      return isRotatingSigningKey(this.settings);
    },
    showsRotationNote() {
      return this.isRotating && Boolean(this.keyUrl);
    },
  },
};
</script>

<template>
  <div class="gl-flex gl-flex-col gl-gap-1">
    <span
      v-for="row in rows"
      :key="row.testId"
      class="gl-flex gl-items-center gl-gap-2"
      :data-testid="`repository-signing-key-${row.testId}`"
    >
      <span class="gl-text-sm gl-wrap-anywhere">
        <gl-sprintf :message="row.message">
          <template #fingerprint>
            <span class="gl-font-monospace" data-testid="repository-signing-key-value">{{
              row.value
            }}</span>
          </template>
          <template #url
            ><span data-testid="repository-signing-key-value">{{ row.value }}</span></template
          >
        </gl-sprintf>
      </span>
      <clipboard-button
        :text="row.value"
        :title="row.copyTitle"
        category="tertiary"
        size="small"
        class="gl-shrink-0"
      />
    </span>
    <span
      v-if="publicKeys"
      class="gl-flex gl-items-center gl-gap-2"
      data-testid="repository-signing-key-public-keys"
    >
      <span class="gl-text-sm">{{ publicKeysLabel }}</span>
      <clipboard-button
        :text="publicKeys"
        :title="copyPublicKeysTitle"
        category="tertiary"
        size="small"
        class="gl-shrink-0"
        data-testid="repository-signing-key-copy-public-keys"
      />
    </span>
    <span v-if="isRotating" class="gl-flex gl-flex-wrap gl-items-center gl-gap-2">
      <gl-badge variant="info" data-testid="repository-signing-key-rotation-badge">
        {{ s__('ArtifactRegistry|Rotation in progress') }}
      </gl-badge>
      <span
        v-if="showsRotationNote"
        class="gl-text-sm gl-text-subtle"
        data-testid="repository-signing-key-rotation-note"
        >{{
          s__(
            'ArtifactRegistry|During a rotation, the key URL serves both keys. Import it again to trust both.',
          )
        }}</span
      >
    </span>
  </div>
</template>
