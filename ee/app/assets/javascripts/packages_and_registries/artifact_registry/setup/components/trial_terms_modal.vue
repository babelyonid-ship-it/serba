<script>
import { GlLink, GlModal } from '@gitlab/ui';
import { helpPagePath } from '~/helpers/help_page_helper';
import { __, formatNumber, n__, s__, sprintf } from '~/locale';
import { TRIAL_END_TERMS } from '../../constants';

export default {
  name: 'ArtifactRegistryTrialTermsModal',
  components: { GlLink, GlModal },
  model: {
    prop: 'visible',
    event: 'change',
  },
  props: {
    visible: {
      type: Boolean,
      required: true,
    },
    durationDays: {
      type: Number,
      required: true,
    },
    initialCredits: {
      type: Number,
      required: false,
      default: null,
    },
  },
  emits: ['change', 'confirm'],
  computed: {
    title() {
      return sprintf(s__('ArtifactRegistry|Start a free %{days}-day trial of Artifact Central'), {
        days: this.durationDays,
      });
    },
    primaryAction() {
      return {
        text: sprintf(s__('ArtifactRegistry|Start %{days}-day trial'), {
          days: this.durationDays,
        }),
        attributes: { variant: 'confirm' },
      };
    },
    creditsSentence() {
      if (!this.initialCredits) return null;

      return sprintf(
        n__(
          'ArtifactRegistry|Your organization gets %{credits} free GitLab Credit to use across all its groups and projects.',
          'ArtifactRegistry|Your organization gets %{credits} free GitLab Credits to use across all its groups and projects.',
          this.initialCredits,
        ),
        { credits: formatNumber(this.initialCredits, { maximumFractionDigits: 2 }) },
      );
    },
    durationSentence() {
      return sprintf(
        this.initialCredits
          ? n__(
              "ArtifactRegistry|The trial ends after %{days} day or after you've used all the credits, whichever comes first.",
              "ArtifactRegistry|The trial ends after %{days} days or after you've used all the credits, whichever comes first.",
              this.durationDays,
            )
          : n__(
              'ArtifactRegistry|Your organization can use Artifact Central for free for %{days} day, across all its groups and projects.',
              'ArtifactRegistry|Your organization can use Artifact Central for free for %{days} days, across all its groups and projects.',
              this.durationDays,
            ),
        { days: this.durationDays },
      );
    },
    allowance() {
      return [this.creditsSentence, this.durationSentence].filter(Boolean).join(' ');
    },
  },
  modalId: 'artifact-registry-trial-terms-modal',
  cancelAction: { text: __('Cancel') },
  creditsHelpPath: helpPagePath('subscriptions/gitlab_credits'),
  trialEndTerms: TRIAL_END_TERMS,
};
</script>

<template>
  <gl-modal
    :modal-id="$options.modalId"
    :visible="visible"
    :title="title"
    :action-primary="primaryAction"
    :action-cancel="$options.cancelAction"
    @primary="$emit('confirm')"
    @change="$emit('change', $event)"
  >
    <p data-testid="trial-terms-allowance">{{ allowance }}</p>
    <p data-testid="trial-terms-end">
      {{ $options.trialEndTerms }}
    </p>
    <gl-link
      :href="$options.creditsHelpPath"
      target="_blank"
      data-testid="trial-terms-credits-link"
    >
      {{ s__('ArtifactRegistry|What are GitLab Credits?') }}
    </gl-link>
  </gl-modal>
</template>
