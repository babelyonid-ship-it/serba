<script>
import { GlModal, GlSprintf, GlToastMixin } from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { __, s__ } from '~/locale';
import ErrorsAlert from '~/vue_shared/components/errors_alert.vue';
import {
  REPOSITORY_FORMAT_SIGNING_KEYS,
  SIGNING_KEY_ROTATION_REMOVE,
  SIGNING_KEY_ROTATION_SWAP,
} from '../../constants';
import updateRepositoryMutation from '../../graphql/mutations/update_repository.mutation.graphql';
import { rereadRepositoryDetails } from '../../graphql/utils/cache_update';
import { reportError, shortFingerprint } from '../signing_keys/utils';

export default {
  name: 'ArtifactRegistrySigningKeyRotationActionModal',
  components: {
    ErrorsAlert,
    GlModal,
    GlSprintf,
  },
  mixins: [GlToastMixin],
  model: {
    prop: 'action',
    event: 'change',
  },
  props: {
    action: {
      type: String,
      required: false,
      default: null,
      validator: (action) =>
        action === null ||
        [SIGNING_KEY_ROTATION_SWAP, SIGNING_KEY_ROTATION_REMOVE].includes(action),
    },
    repository: {
      type: Object,
      required: true,
    },
    settings: {
      type: Object,
      required: true,
    },
  },
  emits: ['change', 'hidden'],
  data() {
    return {
      modalId: uniqueId('signing-key-rotation-action-modal-'),
      saving: false,
      errors: [],
      // The modal keeps its content through the fade-out after action clears, and a
      // refetch can change the keys meanwhile, so the copy uses what it opened with.
      shownAction: null,
      shownSettings: {},
    };
  },
  computed: {
    config() {
      return REPOSITORY_FORMAT_SIGNING_KEYS[this.repository.format] ?? {};
    },
    isSwap() {
      return this.shownAction === SIGNING_KEY_ROTATION_SWAP;
    },
    current() {
      return shortFingerprint(this.shownSettings.signingKeyFingerprint);
    },
    secondary() {
      return shortFingerprint(this.shownSettings.secondarySigningKeyFingerprint);
    },
    title() {
      return this.isSwap
        ? s__('ArtifactRegistry|Swap signing keys?')
        : s__('ArtifactRegistry|Remove secondary key?');
    },
    bodyMessage() {
      if (!this.isSwap) {
        return s__(
          'ArtifactRegistry|The key URL stops serving the key ending in %{secondary}, and the rotation ends. The registry keeps signing with the key ending in %{current}.',
        );
      }

      return this.config.swapEndsRotation
        ? s__(
            'ArtifactRegistry|The registry signs every suite with the key ending in %{secondary} only, and the rotation ends. The key URL stops serving the key ending in %{current}.',
          )
        : s__(
            'ArtifactRegistry|The registry signs new metadata with the key ending in %{secondary}. The key ending in %{current} becomes the secondary key and stays on the key URL.',
          );
    },
    impactMessage() {
      if (!this.isSwap) {
        return s__(
          'ArtifactRegistry|Hosts that already imported both keys are not affected. Hosts that import the key URL from now on get only the signing key.',
        );
      }

      return this.config.swapEndsRotation
        ? s__(
            'ArtifactRegistry|Hosts that trust only the key ending in %{current} can no longer install or update packages. To undo, start a new rotation back to it.',
          )
        : s__(
            'ArtifactRegistry|Hosts that have not imported the key URL again fail until they do. You can swap back at any time.',
          );
    },
    keySettings() {
      const { signingKeyId, secondarySigningKeyId } = this.shownSettings;

      if (!this.isSwap) return { secondarySigningKeyId: null };

      return {
        signingKeyId: secondarySigningKeyId,
        secondarySigningKeyId: this.config.swapEndsRotation ? null : signingKeyId,
      };
    },
    primaryAction() {
      return {
        text: this.isSwap
          ? s__('ArtifactRegistry|Swap signing keys')
          : s__('ArtifactRegistry|Remove secondary key'),
        attributes: { variant: 'confirm', loading: this.saving },
      };
    },
  },
  watch: {
    action: {
      handler(action) {
        if (!action) return;

        this.shownAction = action;
        this.shownSettings = { ...this.settings };
        this.dismissErrors();
      },
      immediate: true,
    },
  },
  methods: {
    dismissErrors() {
      this.errors = [];
    },
    onHide(event) {
      if (this.saving) event.preventDefault();
    },
    async onPrimary(event) {
      event.preventDefault();
      if (this.saving) return;

      this.dismissErrors();
      this.saving = true;

      try {
        const { data } = await this.$apollo.mutate({
          mutation: updateRepositoryMutation,
          variables: {
            input: { name: this.repository.name, [this.config.settingsField]: this.keySettings },
          },
        });

        const { errors } = data.updateRepository;

        if (errors.length) {
          this.errors = errors;
          return;
        }

        await rereadRepositoryDetails(this.$apollo.getClient());
        this.$toast.show(
          this.isSwap
            ? s__('ArtifactRegistry|Signing keys swapped.')
            : s__('ArtifactRegistry|Secondary key removed.'),
        );
        this.$emit('change', null);
      } catch (error) {
        reportError(error);
        this.errors = [
          s__('ArtifactRegistry|The signing keys could not be changed. Please try again.'),
        ];
      } finally {
        this.saving = false;
      }
    },
  },
  cancelAction: { text: __('Cancel') },
};
</script>

<template>
  <gl-modal
    :modal-id="modalId"
    :visible="Boolean(action)"
    :title="title"
    :action-primary="primaryAction"
    :action-cancel="$options.cancelAction"
    size="md"
    no-close-on-backdrop
    data-testid="signing-key-rotation-action-modal"
    @primary="onPrimary"
    @change="!$event && $emit('change', null)"
    @hide="onHide"
    @hidden="$emit('hidden')"
  >
    <errors-alert
      :errors="errors"
      alert-class="gl-mb-5"
      data-testid="signing-key-rotation-action-errors"
      @dismiss="dismissErrors"
    />

    <p data-testid="signing-key-rotation-action-body">
      <gl-sprintf :message="bodyMessage">
        <template #secondary>
          <span class="gl-font-monospace">{{ secondary }}</span>
        </template>
        <template #current>
          <span class="gl-font-monospace">{{ current }}</span>
        </template>
      </gl-sprintf>
    </p>
    <p class="gl-mb-0 gl-text-subtle" data-testid="signing-key-rotation-action-impact">
      <gl-sprintf :message="impactMessage">
        <template #current>
          <span class="gl-font-monospace">{{ current }}</span>
        </template>
      </gl-sprintf>
    </p>
  </gl-modal>
</template>
