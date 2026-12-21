<script>
import { GlAlert, GlModal, GlSprintf } from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { __, s__ } from '~/locale';

export default {
  name: 'ArtifactRegistrySigningKeyDeleteModal',
  components: {
    GlAlert,
    GlModal,
    GlSprintf,
  },
  model: {
    prop: 'visible',
    event: 'change',
  },
  props: {
    visible: {
      type: Boolean,
      required: true,
    },
    signingKey: {
      type: Object,
      required: false,
      default: null,
    },
    loading: {
      type: Boolean,
      required: false,
      default: false,
    },
    errors: {
      type: Array,
      required: false,
      default: () => [],
    },
    returnFocus: {
      type: String,
      required: false,
      default: null,
    },
  },
  emits: ['change', 'confirm', 'hidden'],
  data() {
    return {
      modalId: uniqueId('signing-key-delete-modal-'),
    };
  },
  computed: {
    name() {
      return this.signingKey?.name ?? '';
    },
    primaryAction() {
      return {
        text: s__('ArtifactRegistry|Delete signing key'),
        attributes: { variant: 'danger', loading: this.loading },
      };
    },
  },
  methods: {
    onPrimary(event) {
      event.preventDefault();
      this.$emit('confirm');
    },
    onHide(event) {
      if (this.loading) event.preventDefault();
    },
  },
  cancelAction: { text: __('Cancel') },
};
</script>

<template>
  <gl-modal
    :return-focus="returnFocus"
    :modal-id="modalId"
    :visible="visible"
    :title="s__('ArtifactRegistry|Delete signing key?')"
    :action-primary="primaryAction"
    :action-cancel="$options.cancelAction"
    size="md"
    no-close-on-backdrop
    @primary="onPrimary"
    @change="$emit('change', $event)"
    @hide="onHide"
    @hidden="$emit('hidden')"
  >
    <gl-alert v-if="errors.length" variant="danger" :dismissible="false" class="gl-mb-5">
      <ul v-if="errors.length > 1" class="gl-mb-0 gl-pl-5">
        <li v-for="(line, index) in errors" :key="index">{{ line }}</li>
      </ul>
      <template v-else>{{ errors[0] }}</template>
    </gl-alert>

    <p class="gl-mb-0 gl-wrap-anywhere" data-testid="signing-key-delete-question">
      <gl-sprintf
        :message="
          s__(
            'ArtifactRegistry|Are you sure you want to delete the signing key %{name}? This action cannot be undone.',
          )
        "
      >
        <template #name>
          <strong>{{ name }}</strong>
        </template>
      </gl-sprintf>
    </p>
  </gl-modal>
</template>
