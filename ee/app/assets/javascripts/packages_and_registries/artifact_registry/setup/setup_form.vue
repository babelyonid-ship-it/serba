<script>
import {
  GlAlert,
  GlButton,
  GlForm,
  GlFormGroup,
  GlFormInput,
  GlFormInputGroup,
  GlInputGroupText,
  GlLink,
  GlSkeletonLoader,
} from '@gitlab/ui';
import { createAlert } from '~/alert';
import { __, s__, sprintf } from '~/locale';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import {
  REGISTRY_HANDLE_BOUNDARY_PATTERN,
  REGISTRY_HANDLE_CHARSET_PATTERN,
  REGISTRY_HANDLE_MAX_LENGTH,
  REGISTRY_HANDLE_MIN_LENGTH,
  REGISTRY_HANDLE_PLACEHOLDER,
  TRIAL_DOCS_LINK_TEXT,
  TRIAL_DOCS_URL,
} from '../constants';
import activateArtifactRegistryMutation from '../graphql/mutations/activate_artifact_registry.mutation.graphql';
import startTrialMutation from '../graphql/mutations/start_artifact_registry_trial.mutation.graphql';
import getTrialQuery from '../graphql/queries/get_artifact_registry_trial.query.graphql';
import { trialStartOwnerMessage, visibleTrial } from '../utils';
import HandleUsagePanel from './components/handle_usage_panel.vue';
import TrialTermsModal from './components/trial_terms_modal.vue';

const HANDLE_FIELD_ID = 'artifact-registry-handle';

const CREDITS_STATES = ['NOT_ELIGIBLE', 'ENDED'];

export default {
  name: 'ArtifactRegistrySetupForm',
  i18n: {
    handleLabel: s__('ArtifactRegistry|Registry handle'),
    handleDescription: s__(
      'ArtifactRegistry|A permanent, unique identifier used across every Artifact Central URL and client config file.',
    ),
    handleHint: s__(
      'ArtifactRegistry|Only lowercase letters, digits and hyphens (-) are allowed. Must start and end with an alphanumeric character.',
    ),
    handleRequired: s__('ArtifactRegistry|Registry handle is required.'),
    handleCharset: s__(
      'ArtifactRegistry|Only lowercase letters, digits and hyphens (-) are allowed. Remove any spaces or special characters.',
    ),
    handleBoundary: s__('ArtifactRegistry|Must start and end with an alphanumeric character.'),
    handleConsecutiveHyphens: s__('ArtifactRegistry|Must not contain consecutive hyphens (--).'),
    handleLength: sprintf(
      s__('ArtifactRegistry|Must be between %{min} and %{max} characters.'),
      { min: REGISTRY_HANDLE_MIN_LENGTH, max: REGISTRY_HANDLE_MAX_LENGTH },
      false,
    ),
    permanenceTitle: s__('ArtifactRegistry|Registry handle is permanent and globally reserved'),
    permanenceBody: s__(
      'ArtifactRegistry|This cannot be changed once claimed, even if Artifact Central is disabled later. Choose something that represents your organization long-term.',
    ),
    submit: s__('ArtifactRegistry|Enable Artifact Central'),
    enableWithCredits: s__('ArtifactRegistry|Enable with GitLab Credits'),
    genericError: __('Something went wrong. Please try again.'),
  },
  components: {
    GlAlert,
    GlButton,
    GlForm,
    GlFormGroup,
    GlFormInput,
    GlFormInputGroup,
    GlInputGroupText,
    GlLink,
    GlSkeletonLoader,
    HandleUsagePanel,
    TrialTermsModal,
  },
  inject: ['clientBaseUrl', 'organizationGid'],
  emits: ['success', 'conflict'],
  data() {
    return {
      handle: '',
      errorMessage: null,
      trialError: null,
      submitting: false,
      submittingWithCredits: false,
      trialStarted: false,
      claimingAfterStart: false,
      trialPending: false,
      showTrialTerms: false,
      trial: null,
      canStartTrial: false,
    };
  },
  apollo: {
    trial: {
      query: getTrialQuery,
      variables() {
        return { organizationId: this.organizationGid };
      },
      update: ({ organization }) => visibleTrial(organization?.artifactCentralTrial),
      result({ data }) {
        this.canStartTrial = Boolean(
          data?.organization?.userPermissions?.startArtifactCentralTrial,
        );
      },
      error(error) {
        Sentry.captureException(error);
      },
    },
  },
  computed: {
    urlPrefix() {
      return this.clientBaseUrl ? `${this.clientBaseUrl}/` : null;
    },
    handleState() {
      return this.errorMessage ? false : null;
    },
    isTrialLoading() {
      return this.$apollo.queries.trial.loading;
    },
    trialOffer() {
      if (!this.canStartTrial || this.trial?.state !== 'ELIGIBLE') return null;

      return !this.trialStarted || this.claimingAfterStart ? this.trial.offer : null;
    },
    trialNeedsOwner() {
      return !this.canStartTrial && this.trial?.state === 'ELIGIBLE' && Boolean(this.trial.offer);
    },
    askToStartMessage() {
      return trialStartOwnerMessage();
    },
    showTrialStarted() {
      return this.trialStarted && !this.claimingAfterStart && !this.trialPending;
    },
    offersCredits() {
      return Boolean(window.gon?.dot_com && this.trialOffer?.initialCredits);
    },
    submitLabel() {
      if (this.trialOffer) {
        return sprintf(s__('ArtifactRegistry|Start %{days}-day trial'), {
          days: this.trialOffer.durationDays,
        });
      }

      return CREDITS_STATES.includes(this.trial?.state)
        ? this.$options.i18n.enableWithCredits
        : this.$options.i18n.submit;
    },
  },
  watch: {
    handle() {
      this.errorMessage = null;
    },
  },
  methods: {
    validateHandle() {
      const { i18n } = this.$options;

      if (!this.handle) return i18n.handleRequired;

      if (!REGISTRY_HANDLE_CHARSET_PATTERN.test(this.handle)) return i18n.handleCharset;
      if (!REGISTRY_HANDLE_BOUNDARY_PATTERN.test(this.handle)) return i18n.handleBoundary;
      if (this.handle.includes('--')) return i18n.handleConsecutiveHyphens;

      if (
        this.handle.length < REGISTRY_HANDLE_MIN_LENGTH ||
        this.handle.length > REGISTRY_HANDLE_MAX_LENGTH
      ) {
        return i18n.handleLength;
      }

      return null;
    },
    async startTrial() {
      try {
        const { data } = await this.$apollo.mutate({ mutation: startTrialMutation });
        const payload = data?.artifactCentralStartTrial;
        if (!payload) throw new Error('artifactCentralStartTrial returned no payload');

        return payload.errors.length
          ? { error: payload.errors.join(' ') }
          : { trial: payload.trial ?? null };
      } catch (error) {
        Sentry.captureException(error);
        return {
          error: s__(
            'ArtifactRegistry|The trial did not start. Try again, or enable Artifact Central with GitLab Credits.',
          ),
        };
      }
    },
    submit() {
      if (this.submitting || this.isTrialLoading) return;

      if (!this.trialOffer) {
        this.enable();
        return;
      }

      this.errorMessage = this.validateHandle();
      this.showTrialTerms = !this.errorMessage;
    },
    onTrialTermsConfirm() {
      this.showTrialTerms = false;
      this.enable({ withTrial: true });
    },
    async enable({ withTrial = false, withCredits = false } = {}) {
      if (this.submitting) return;

      this.errorMessage = this.validateHandle();
      this.trialError = null;

      if (this.errorMessage) return;

      this.submitting = true;
      this.submittingWithCredits = withCredits;

      if (withTrial) {
        const { error, trial } = await this.startTrial();
        this.trialError = error ?? null;

        if (this.trialError) {
          this.submitting = false;
          return;
        }

        this.trialStarted = true;

        if (!trial) {
          this.trialPending = true;
          this.submitting = false;
          return;
        }

        this.claimingAfterStart = true;
      }

      try {
        const { data } = await this.$apollo.mutate({
          mutation: activateArtifactRegistryMutation,
          variables: { input: { slug: this.handle } },
        });

        const { registry, errors } = data.activateRegistry;

        if (errors.length) {
          // A refusal that still carries a registry is the already-activated case: the page takes over.
          if (registry) {
            this.$emit('conflict', registry);
            return;
          }

          this.errorMessage = errors.join(' ');
          this.submitting = false;
          this.claimingAfterStart = false;
          return;
        }

        // Success navigates the page away, so the control stays busy rather than
        // re-enabling behind the redirect and inviting a second claim.
        this.$emit('success', registry, this.trialStarted);
      } catch (error) {
        createAlert({ message: this.$options.i18n.genericError, error, captureError: true });
        this.submitting = false;
        this.claimingAfterStart = false;
      }
    },
  },
  handleFieldId: HANDLE_FIELD_ID,
  handlePlaceholder: REGISTRY_HANDLE_PLACEHOLDER,
  trialDocsUrl: TRIAL_DOCS_URL,
  trialDocsLinkText: TRIAL_DOCS_LINK_TEXT,
};
</script>

<template>
  <gl-form class="@md/panel:gl-w-9/12" @submit.prevent="submit">
    <gl-form-group
      :label="$options.i18n.handleLabel"
      :label-description="$options.i18n.handleDescription"
      :label-for="$options.handleFieldId"
      :state="handleState"
      :invalid-feedback="errorMessage"
      data-testid="registry-handle-group"
    >
      <gl-form-input-group>
        <template v-if="urlPrefix" #prepend>
          <gl-input-group-text data-testid="handle-url-prefix">{{ urlPrefix }}</gl-input-group-text>
        </template>

        <gl-form-input
          :id="$options.handleFieldId"
          v-model="handle"
          :state="handleState"
          :placeholder="$options.handlePlaceholder"
          :readonly="submitting"
          data-testid="registry-handle"
        />

        <template v-if="urlPrefix" #append>
          <gl-input-group-text data-testid="handle-url-suffix">/...</gl-input-group-text>
        </template>
      </gl-form-input-group>

      <template #description>
        <span data-testid="registry-handle-hint">{{ $options.i18n.handleHint }}</span>
      </template>
    </gl-form-group>

    <handle-usage-panel :handle="handle" />

    <gl-alert
      variant="info"
      :title="$options.i18n.permanenceTitle"
      :dismissible="false"
      class="gl-mb-5"
      data-testid="permanence-callout"
    >
      {{ $options.i18n.permanenceBody }}
    </gl-alert>

    <p v-if="trialNeedsOwner" class="gl-mb-5" data-testid="trial-ask-admin">
      {{ askToStartMessage }}
    </p>

    <gl-alert
      v-if="trialError"
      variant="danger"
      class="gl-mb-5"
      data-testid="trial-error"
      @dismiss="trialError = null"
    >
      {{ trialError }}
    </gl-alert>
    <gl-alert
      v-else-if="trialPending"
      variant="info"
      :dismissible="false"
      class="gl-mb-5"
      data-testid="trial-pending"
    >
      {{
        s__(
          'ArtifactRegistry|Your trial has started. Refresh the page in a few minutes, then enable Artifact Central to finish setup.',
        )
      }}
    </gl-alert>
    <gl-alert
      v-else-if="showTrialStarted"
      variant="info"
      :dismissible="false"
      class="gl-mb-5"
      data-testid="trial-started"
    >
      {{
        s__(
          'ArtifactRegistry|Your trial has started. Fix the problem, then enable Artifact Central to finish setup.',
        )
      }}
    </gl-alert>

    <div v-if="isTrialLoading" class="gl-w-20" data-testid="submit-skeleton">
      <gl-skeleton-loader :width="160" :height="32">
        <rect width="160" height="32" rx="4" />
      </gl-skeleton-loader>
    </div>
    <div v-else class="gl-flex gl-flex-wrap gl-items-center gl-gap-3">
      <gl-button
        class="js-no-auto-disable"
        variant="confirm"
        type="submit"
        :loading="submitting && !submittingWithCredits"
        :disabled="submitting"
        data-testid="submit-activation"
      >
        {{ submitLabel }}
      </gl-button>
      <gl-button
        v-if="trialOffer"
        class="js-no-auto-disable"
        :loading="submitting && submittingWithCredits"
        :disabled="submitting"
        data-testid="enable-with-credits"
        @click="enable({ withCredits: true })"
      >
        {{ $options.i18n.enableWithCredits }}
      </gl-button>
      <gl-link
        v-if="trialOffer"
        :href="$options.trialDocsUrl"
        target="_blank"
        data-testid="trial-docs-link"
      >
        {{ $options.trialDocsLinkText }}
      </gl-link>
    </div>

    <trial-terms-modal
      v-if="trialOffer"
      v-model="showTrialTerms"
      :duration-days="trialOffer.durationDays"
      :initial-credits="offersCredits ? trialOffer.initialCredits : null"
      @confirm="onTrialTermsConfirm"
    />
  </gl-form>
</template>
