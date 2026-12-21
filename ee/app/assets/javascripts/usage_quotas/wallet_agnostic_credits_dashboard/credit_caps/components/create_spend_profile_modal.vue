<script>
import { GlAlert, GlFormGroup, GlFormInput, GlModal } from '@gitlab/ui';
import { s__ } from '~/locale';
import { logError } from '~/lib/logger';
import { captureException } from '~/sentry/sentry_browser_wrapper';
import toast from '~/vue_shared/plugins/global_toast';
import { convertPayloadErrors } from '~/lib/utils/error_message';
import createSpendProfileMutation from '../graphql/create_spend_profile.mutation.graphql';

export default {
  name: 'CreditCapsCreateSpendProfileModal',
  components: {
    GlAlert,
    GlFormGroup,
    GlFormInput,
    GlModal,
  },
  inject: {
    namespacePath: {
      default: null,
    },
    organizationId: {
      default: null,
    },
  },
  props: {
    visible: {
      type: Boolean,
      required: true,
    },
  },
  emits: ['hidden', 'saved'],
  data() {
    return this.defaultData();
  },
  computed: {
    actionPrimary() {
      return {
        text: s__('SpendProfiles|Create spend profile'),
        attributes: {
          type: 'submit',
          form: 'create-spend-profile-form',
          variant: 'confirm',
          loading: this.isSaving,
          disabled: !this.name.trim(),
          'data-testid': 'create-spend-profile-submit-button',
        },
      };
    },
    actionCancel() {
      return {
        text: s__('SpendProfiles|Cancel'),
        attributes: {
          form: 'create-spend-profile-form',
          disabled: this.isSaving,
          'data-testid': 'create-spend-profile-cancel-button',
        },
      };
    },
  },
  methods: {
    defaultData() {
      return {
        name: '',
        isSaving: false,
        errorMessage: null,
      };
    },
    onHidden() {
      if (this.isSaving) {
        toast(s__('SpendProfiles|Saving in the background.'));
      } else {
        this.reset();
      }
      this.$emit('hidden');
    },
    reset() {
      Object.assign(this, this.defaultData());
    },
    async onSubmit() {
      if (this.isSaving) return;
      this.errorMessage = null;
      if (!this.name.trim()) return;

      try {
        this.isSaving = true;

        const { data } = await this.$apollo.mutate({
          mutation: createSpendProfileMutation,
          variables: {
            input: {
              namespacePath: this.namespacePath,
              organizationId: this.organizationId,
              name: this.name.trim(),
              sharedCapEnabled: false,
            },
          },
        });

        if (!data?.spendProfileCreate) {
          throw new Error(s__('SpendProfiles|An error occurred while creating the spend profile.'));
        }

        const { errors } = data.spendProfileCreate;
        if (errors?.length) {
          throw convertPayloadErrors(errors, {
            defaultMessage: s__(
              'SpendProfiles|An error occurred while creating the spend profile.',
            ),
          }).error;
        }

        toast(s__('SpendProfiles|Spend profile created.'));
        this.$emit('saved');
        this.reset();
        this.$emit('hidden');
      } catch (error) {
        this.errorMessage = error.message;
        if (!this.visible) {
          toast(s__('SpendProfiles|An error occurred while creating the spend profile.'));
        }
        logError(error);
        captureException(error);
      } finally {
        this.isSaving = false;
      }
    },
  },
};
</script>

<template>
  <gl-modal
    modal-id="create-spend-profile-modal"
    :visible="visible"
    :title="s__('SpendProfiles|New spend profile')"
    :action-primary="actionPrimary"
    :action-cancel="actionCancel"
    size="md"
    data-testid="create-spend-profile-modal"
    @primary.prevent
    @hidden="onHidden"
  >
    <form id="create-spend-profile-form" @submit.prevent="onSubmit">
      <gl-alert
        v-if="errorMessage"
        variant="danger"
        :dismissible="false"
        class="gl-mb-4"
        data-testid="create-spend-profile-error-alert"
      >
        {{ errorMessage }}
      </gl-alert>

      <gl-form-group
        :label="s__('SpendProfiles|Name')"
        label-for="create-spend-profile-name"
        :description="
          s__(
            'SpendProfiles|Unique on this subscription. Shown in the Credits dashboard and in chargeback reports.',
          )
        "
      >
        <gl-form-input
          id="create-spend-profile-name"
          v-model="name"
          required
          :disabled="isSaving"
          data-testid="create-spend-profile-name-input"
        />
      </gl-form-group>
    </form>
  </gl-modal>
</template>
