<script>
import {
  GlAlert,
  GlFormGroup,
  GlFormInput,
  GlFormPasswordInput,
  GlFormRadio,
  GlFormRadioGroup,
  GlFormTextarea,
  GlModal,
} from '@gitlab/ui';
import { __, s__, sprintf } from '~/locale';

const KEY_REGEX = /^[a-zA-Z_][a-zA-Z0-9_]*$/;
// Mirrors Ci::Maskable::MASK_AND_RAW_REGEX. Ruby's \s is ASCII-only, and `u` counts code points like Ruby.
const MASKABLE_REGEX = /^[^ \t\n\r\f\v]{8,}$/u;
const MAX_KEY_LENGTH = 255;
const MAX_VALUE_LENGTH = 10000;
// The backend caps Gitlab::Json.dump(value) at 16 KB and escapes <>&\u2028\u2029 as 6-byte \uXXXX.
const MAX_VALUE_JSON_BYTES = 16 * 1024;
const jsonByteSize = (value) =>
  new TextEncoder().encode(JSON.stringify(value).replace(/[<>&\u2028\u2029]/g, '\\u0000')).length;
const CANNOT_MASK_MESSAGE = s__(
  'AICatalog|Unable to create masked variable because the value must have at least 8 characters and no spaces. To save it, select Visible.',
);

export default {
  name: 'FlowVariableModal',
  components: {
    GlAlert,
    GlFormGroup,
    GlFormInput,
    GlFormPasswordInput,
    GlFormRadio,
    GlFormRadioGroup,
    GlFormTextarea,
    GlModal,
  },
  props: {
    visible: {
      type: Boolean,
      required: true,
    },
    variable: {
      type: Object,
      required: false,
      default: null,
    },
    existingKeys: {
      type: Array,
      required: false,
      default: () => [],
    },
    serverErrors: {
      type: Array,
      required: false,
      default: () => [],
    },
    keyServerErrors: {
      type: Array,
      required: false,
      default: () => [],
    },
    loading: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  emits: ['submit', 'hidden'],
  data() {
    return {
      key: '',
      value: '',
      masked: true,
      submitted: false,
      editedSinceSubmit: false,
    };
  },
  computed: {
    isEdit() {
      return Boolean(this.variable);
    },
    title() {
      return this.isEdit ? s__('AICatalog|Edit variable') : s__('AICatalog|Add variable');
    },
    keyError() {
      if (this.isEdit || !this.submitted) return null;
      const key = this.key.trim();
      if (!key) return s__('AICatalog|Enter a key.');
      if (key.length > MAX_KEY_LENGTH) return s__('AICatalog|Key must be 255 characters or fewer.');
      if (!KEY_REGEX.test(key)) {
        return s__(
          "AICatalog|A variable key can only contain letters, numbers, and '_', and can't start with a number.",
        );
      }
      if (this.existingKeys.includes(key)) {
        return sprintf(s__('AICatalog|This flow already has a variable named %{key}.'), { key });
      }
      return null;
    },
    visibility: {
      get() {
        return this.masked ? 'masked' : 'visible';
      },
      set(value) {
        this.masked = value === 'masked';
      },
    },
    keepsCurrentValue() {
      return this.isEdit && !this.value;
    },
    valueError() {
      if (!this.submitted) return null;
      if (this.keepsCurrentValue) {
        if (this.maskingUnmaskableValue) return CANNOT_MASK_MESSAGE;
        if (this.unmaskingSavedValue) {
          return s__('AICatalog|Enter the value again to make it visible.');
        }
        return null;
      }
      if (!this.value.trim()) return s__('AICatalog|Enter a value.');
      if ([...this.value].length > MAX_VALUE_LENGTH) {
        return s__('AICatalog|Value must be 10,000 characters or fewer.');
      }
      if (jsonByteSize(this.value) > MAX_VALUE_JSON_BYTES) {
        return s__('AICatalog|Value must be 16 KB or smaller.');
      }
      if (this.masked && !MASKABLE_REGEX.test(this.value)) return CANNOT_MASK_MESSAGE;
      return null;
    },
    maskingUnmaskableValue() {
      return (
        this.isEdit &&
        this.masked &&
        !this.variable.masked &&
        !MASKABLE_REGEX.test(this.variable.value ?? '')
      );
    },
    unmaskingSavedValue() {
      return this.isEdit && !this.masked && this.variable.masked;
    },
    isValid() {
      return !this.keyError && !this.valueError;
    },
    visibleServerErrors() {
      return this.editedSinceSubmit ? [] : this.serverErrors;
    },
    keyFeedback() {
      if (this.keyError) return this.keyError;
      return this.editedSinceSubmit ? null : this.keyServerErrors.join(' ') || null;
    },
    primaryProps() {
      return {
        text: this.isEdit ? s__('AICatalog|Save changes') : s__('AICatalog|Add variable'),
        attributes: { variant: 'confirm', loading: this.loading },
      };
    },
    cancelProps() {
      return { text: __('Cancel'), attributes: { disabled: this.loading } };
    },
  },
  watch: {
    visible(visible) {
      if (visible) this.reset();
    },
    key() {
      this.editedSinceSubmit = true;
    },
    value() {
      this.editedSinceSubmit = true;
    },
    masked() {
      this.editedSinceSubmit = true;
    },
  },
  methods: {
    reset() {
      this.key = this.variable?.key ?? '';
      this.value = '';
      this.masked = this.variable?.masked ?? true;
      this.submitted = false;
      this.$nextTick(() => {
        this.editedSinceSubmit = false;
      });
    },
    onHide(event) {
      if (this.loading) event.preventDefault();
    },
    onPrimary(event) {
      event.preventDefault();
      this.submitted = true;
      if (!this.isValid) return;
      this.editedSinceSubmit = false;

      const input = this.isEdit ? { id: this.variable.id } : { key: this.key.trim() };
      if (!this.keepsCurrentValue) input.value = this.value;
      input.masked = this.masked;

      this.$emit('submit', input);
    },
  },
};
</script>

<template>
  <gl-modal
    modal-id="flow-variable-modal"
    :visible="visible"
    :title="title"
    :action-primary="primaryProps"
    :action-cancel="cancelProps"
    @primary="onPrimary"
    @hide="onHide"
    @hidden="$emit('hidden')"
  >
    <gl-alert
      v-if="visibleServerErrors.length"
      variant="danger"
      :dismissible="false"
      class="gl-mb-5"
      data-testid="server-errors"
    >
      {{ visibleServerErrors.join(' ') }}
    </gl-alert>

    <gl-form-group
      :label="__('Key')"
      label-for="flow-variable-key"
      :description="
        s__(
          'AICatalog|A variable that GitLab sets for the run overrides a variable with the same key.',
        )
      "
      :state="!keyFeedback"
      :invalid-feedback="keyFeedback"
    >
      <gl-form-input
        id="flow-variable-key"
        v-model="key"
        :readonly="isEdit"
        :disabled="loading"
        :state="!keyFeedback"
        class="gl-font-monospace"
        data-testid="variable-key-input"
      />
    </gl-form-group>

    <gl-form-group
      :label="__('Value')"
      label-for="flow-variable-value"
      :description="isEdit ? s__('AICatalog|Leave blank to keep the current value.') : null"
      :state="!valueError"
      :invalid-feedback="valueError"
    >
      <gl-form-password-input
        v-if="masked"
        id="flow-variable-value"
        v-model="value"
        autocomplete="new-password"
        :disabled="loading"
        :state="!valueError"
        :reveal-label="s__('AICatalog|Show value')"
        :hide-label="s__('AICatalog|Hide value')"
        data-testid="variable-value-input"
      />
      <gl-form-textarea
        v-else
        id="flow-variable-value"
        v-model="value"
        :disabled="loading"
        :state="!valueError"
        :spellcheck="false"
        :no-resize="false"
        rows="3"
        class="gl-font-monospace"
        data-testid="variable-value-input"
      />
    </gl-form-group>

    <gl-form-group :label="s__('AICatalog|Visibility')" class="gl-mb-0">
      <gl-form-radio-group
        v-model="visibility"
        :disabled="loading"
        data-testid="variable-visibility"
      >
        <gl-form-radio value="visible" data-testid="variable-visibility-visible">
          {{ s__('AICatalog|Visible') }}
          <template #help>{{ s__('AICatalog|Can be seen in job logs.') }}</template>
        </gl-form-radio>
        <gl-form-radio value="masked" data-testid="variable-visibility-masked">
          {{ s__('AICatalog|Masked') }}
          <template #help>{{
            s__(
              'AICatalog|Masked in job logs. Requires values to meet regular expression requirements.',
            )
          }}</template>
        </gl-form-radio>
      </gl-form-radio-group>
    </gl-form-group>
  </gl-modal>
</template>
