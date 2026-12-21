<script>
import { GlAlert, GlButton, GlCard, GlForm, GlFormGroup, GlFormSelect } from '@gitlab/ui';
import { uniqueId } from 'lodash-es';
import { CLAUDE_BOUNDARY_ALL, CLAUDE_BOUNDARY_LABELS } from '../constants';

export default {
  name: 'ClaudeConfigurationForm',
  components: {
    GlAlert,
    GlButton,
    GlCard,
    GlForm,
    GlFormGroup,
    GlFormSelect,
  },
  props: {
    submitText: {
      type: String,
      required: true,
    },
    cancelPath: {
      type: String,
      required: true,
    },
    isSubmitting: {
      type: Boolean,
      required: false,
      default: false,
    },
    errorMessage: {
      type: String,
      required: false,
      default: '',
    },
  },
  emits: ['submit'],
  data() {
    return {
      boundary: CLAUDE_BOUNDARY_ALL,
      boundaryId: uniqueId('claude-boundary-'),
    };
  },
  watch: {
    async errorMessage(errorMessage) {
      if (!errorMessage) return;

      await this.$nextTick();
      this.$refs.error.focus();
    },
  },
  methods: {
    onSubmit() {
      this.$emit('submit', { boundary: this.boundary });
    },
  },
  // Selecting groups and projects needs a picker: https://gitlab.com/gitlab-org/gitlab/-/work_items/642711
  boundaryOptions: Object.entries(CLAUDE_BOUNDARY_LABELS).map(([value, text]) => ({
    value,
    text,
    disabled: value !== CLAUDE_BOUNDARY_ALL,
  })),
};
</script>

<template>
  <gl-form data-testid="claude-configuration-form" @submit.prevent="onSubmit">
    <div class="gl-flex gl-flex-col gl-gap-5">
      <section aria-labelledby="claude-users-heading" data-testid="claude-configuration-users">
        <gl-card>
          <template #header>
            <h2 id="claude-users-heading" class="gl-heading-5 gl-mb-0">
              {{ s__('AiGovernance|Who can use Claude') }}
            </h2>
          </template>
          <p class="gl-mb-0">
            {{
              s__(
                "AiGovernance|Every member of this group can use Claude once it's enabled. You can disable access for individual members later on the Claude page, under Member access.",
              )
            }}
          </p>
        </gl-card>
      </section>

      <section aria-labelledby="claude-boundary-heading" data-testid="claude-configuration-access">
        <gl-card>
          <template #header>
            <h2 id="claude-boundary-heading" class="gl-heading-5 gl-mb-0">
              {{ s__('AiGovernance|What can Claude access') }}
            </h2>
          </template>
          <p class="gl-mb-4 gl-text-subtle">
            {{ s__('AiGovernance|Limit where Claude can read and act.') }}
          </p>
          <gl-form-group
            :label="s__('AiGovernance|Boundary')"
            :label-for="boundaryId"
            class="gl-mb-0"
          >
            <gl-form-select
              :id="boundaryId"
              v-model="boundary"
              :options="$options.boundaryOptions"
              :disabled="isSubmitting"
              width="xl"
              data-testid="claude-configuration-boundary"
            />
          </gl-form-group>
        </gl-card>
      </section>
    </div>

    <gl-alert
      v-if="errorMessage"
      ref="error"
      variant="danger"
      :dismissible="false"
      class="gl-mt-5"
      data-testid="claude-configuration-error"
    >
      {{ errorMessage }}
    </gl-alert>

    <div class="gl-mt-5 gl-flex gl-gap-3">
      <gl-button
        type="submit"
        variant="confirm"
        :loading="isSubmitting"
        data-testid="claude-configuration-submit"
      >
        {{ submitText }}
      </gl-button>
      <gl-button
        :href="cancelPath"
        :disabled="isSubmitting"
        data-testid="claude-configuration-cancel"
      >
        {{ __('Cancel') }}
      </gl-button>
    </div>
  </gl-form>
</template>
