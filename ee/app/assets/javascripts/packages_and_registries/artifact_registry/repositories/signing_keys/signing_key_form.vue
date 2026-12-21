<script>
import {
  GlButton,
  GlForm,
  GlFormGroup,
  GlFormInput,
  GlFormRadioGroup,
  GlToastMixin,
} from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { n__, s__, sprintf } from '~/locale';
import ErrorsAlert from '~/vue_shared/components/errors_alert.vue';
import {
  REPOSITORY_FORMAT_DEBIAN,
  REPOSITORY_FORMAT_RPM,
  SIGNING_KEY_ALGORITHM_DEFAULT,
  SIGNING_KEY_ALGORITHM_LABELS,
  SIGNING_KEY_NAME_MAX_LENGTH,
  SIGNING_KEY_NAME_PATTERN,
} from '../../constants';
import createDebianSigningKeyMutation from '../../graphql/mutations/create_debian_signing_key.mutation.graphql';
import createRpmSigningKeyMutation from '../../graphql/mutations/create_rpm_signing_key.mutation.graphql';
import { evictDebianSigningKeys, evictRpmSigningKeys } from '../../graphql/utils/cache_update';
import { reportError, retryErrorMessage } from './utils';

const CREATE_KEY = {
  [REPOSITORY_FORMAT_DEBIAN]: {
    mutation: createDebianSigningKeyMutation,
    update: evictDebianSigningKeys,
    toast: s__('ArtifactRegistry|Debian signing key %{name} added.'),
  },
  [REPOSITORY_FORMAT_RPM]: {
    mutation: createRpmSigningKeyMutation,
    update: evictRpmSigningKeys,
    toast: s__('ArtifactRegistry|RPM signing key %{name} added.'),
  },
};

const GENERIC_ERROR = s__('ArtifactRegistry|The signing key could not be added.');

const createErrorMessage = (error) =>
  retryErrorMessage(error, GENERIC_ERROR, (seconds) =>
    n__(
      'ArtifactRegistry|The signing key could not be added. Try again in %{seconds} second.',
      'ArtifactRegistry|The signing key could not be added. Try again in %{seconds} seconds.',
      seconds,
    ),
  );

export default {
  name: 'ArtifactRegistrySigningKeyForm',
  components: {
    ErrorsAlert,
    GlButton,
    GlForm,
    GlFormGroup,
    GlFormInput,
    GlFormRadioGroup,
  },
  mixins: [GlToastMixin],
  props: {
    format: {
      type: String,
      required: true,
      validator: (format) => Object.keys(CREATE_KEY).includes(format),
    },
  },
  emits: ['cancel', 'created'],
  data() {
    return {
      nameId: uniqueId('signing-key-name-'),
      name: '',
      algorithm: SIGNING_KEY_ALGORITHM_DEFAULT,
      validated: false,
      saving: false,
      errors: [],
    };
  },
  computed: {
    nameError() {
      if (!this.name) return s__('ArtifactRegistry|Name is required.');
      if (this.name.length > SIGNING_KEY_NAME_MAX_LENGTH) {
        return sprintf(
          s__('ArtifactRegistry|Name cannot be longer than %{maxLength} characters.'),
          {
            maxLength: SIGNING_KEY_NAME_MAX_LENGTH,
          },
        );
      }
      if (!SIGNING_KEY_NAME_PATTERN.test(this.name)) {
        return s__(
          'ArtifactRegistry|Use only lowercase letters, numbers, hyphens (-), and underscores (_).',
        );
      }

      return '';
    },
    nameState() {
      return this.validated && this.nameError ? false : null;
    },
  },
  mounted() {
    this.$refs.name.$el.focus();
  },
  methods: {
    async submit() {
      if (this.saving) return;

      this.validated = true;
      this.errors = [];

      if (this.nameError) {
        this.$refs.name.$el.focus();
        return;
      }

      this.saving = true;

      try {
        const { mutation, update, toast } = CREATE_KEY[this.format];
        const { data } = await this.$apollo.mutate({
          mutation,
          update,
          variables: { input: { name: this.name, algorithm: this.algorithm } },
        });
        const { errors = [], signingKey } = data?.createSigningKey ?? {};

        if (errors.length || !signingKey) {
          this.errors = errors.length ? errors : [GENERIC_ERROR];
          return;
        }

        // Toast here, not in the panel: closing the panel mid-save unmounts this form,
        // which drops the emit.
        this.$toast.show(sprintf(toast, { name: signingKey.name }));
        this.$emit('created', signingKey);
      } catch (error) {
        reportError(error);
        this.errors = [createErrorMessage(error)];
      } finally {
        this.saving = false;
      }
    },
    cancel() {
      if (!this.saving) this.$emit('cancel');
    },
    dismissErrors() {
      this.errors = [];
      this.$refs.name.$el.focus();
    },
  },
  algorithmOptions: Object.entries(SIGNING_KEY_ALGORITHM_LABELS).map(([value, text]) => ({
    value,
    text,
  })),
};
</script>

<template>
  <gl-form
    novalidate
    data-testid="signing-key-form"
    @submit.prevent="submit"
    @keydown.esc.stop="cancel"
  >
    <errors-alert :errors="errors" data-testid="signing-key-form-error" @dismiss="dismissErrors" />

    <gl-form-group
      :label="s__('ArtifactRegistry|Name')"
      :label-for="nameId"
      :description="
        s__(
          'ArtifactRegistry|Lowercase letters, numbers, hyphens (-), and underscores (_). The name cannot be changed after creation.',
        )
      "
      :invalid-feedback="nameError"
      :state="nameState"
    >
      <gl-form-input
        :id="nameId"
        ref="name"
        v-model="name"
        :state="nameState"
        aria-required="true"
        autocomplete="off"
        data-testid="signing-key-form-name"
      />
    </gl-form-group>

    <gl-form-group :label="s__('ArtifactRegistry|Algorithm')">
      <gl-form-radio-group v-model="algorithm" :options="$options.algorithmOptions" />
    </gl-form-group>

    <div class="gl-flex gl-gap-3">
      <gl-button
        class="js-no-auto-disable"
        variant="confirm"
        type="submit"
        :loading="saving"
        data-testid="signing-key-form-submit"
      >
        {{ s__('ArtifactRegistry|Add key') }}
      </gl-button>
      <gl-button :disabled="saving" data-testid="signing-key-form-cancel" @click="cancel">
        {{ __('Cancel') }}
      </gl-button>
    </div>
  </gl-form>
</template>
