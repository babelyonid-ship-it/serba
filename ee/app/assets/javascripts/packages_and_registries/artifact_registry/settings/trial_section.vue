<script>
import { GlAlert, GlButton, GlLink, GlSprintf } from '@gitlab/ui';
import { localeDateFormat, newDate } from '~/lib/utils/datetime_utility';
import { __, formatNumber, n__, s__ } from '~/locale';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import SettingsBlock from '~/vue_shared/components/settings/settings_block.vue';
import { TRIAL_DOCS_LINK_TEXT, TRIAL_DOCS_URL, TRIAL_END_TERMS } from '../constants';
import startTrialMutation from '../graphql/mutations/start_artifact_registry_trial.mutation.graphql';
import getTrialQuery from '../graphql/queries/get_artifact_registry_trial.query.graphql';
import { trialStartOwnerMessage, visibleTrial } from '../utils';

export default {
  name: 'ArtifactRegistryTrialSection',
  components: { GlAlert, GlButton, GlLink, GlSprintf, SettingsBlock },
  inject: ['organizationGid'],
  data() {
    return {
      trial: null,
      canStartTrial: false,
      isStarting: false,
      hasStarted: false,
      announcement: null,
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
    isPendingStart() {
      return this.hasStarted && (!this.trial || this.trial.state === 'ELIGIBLE');
    },
    isEligible() {
      return this.trial.state === 'ELIGIBLE';
    },
    isActive() {
      return this.trial.state === 'ACTIVE';
    },
    isEnded() {
      return this.trial.state === 'ENDED';
    },
    isNotEligible() {
      return this.trial.state === 'NOT_ELIGIBLE';
    },
    expiresOn() {
      return this.trial.expiresOn
        ? localeDateFormat.asDate.format(newDate(this.trial.expiresOn))
        : '';
    },
    isShown() {
      if (this.hasStarted) return true;
      if (!this.trial) return false;

      return !(this.isDotCom && this.isEligible && !this.trial.offer);
    },
    isDotCom() {
      return Boolean(window.gon?.dot_com);
    },
    hasCredits() {
      const { remaining, total } = this.trial.credits ?? {};
      return this.isDotCom && typeof remaining === 'number' && typeof total === 'number';
    },
    notEligibleMessage() {
      return this.$options.i18n.notEligible[this.trial.notEligibleReason];
    },
    askToStartMessage() {
      return trialStartOwnerMessage();
    },
  },
  methods: {
    formatCredits(value) {
      return formatNumber(value, { maximumFractionDigits: 2 });
    },
    offerMessage(offer) {
      return this.isDotCom && offer.initialCredits
        ? n__(
            'ArtifactRegistry|Start a %{days}-day trial with %{credits} free GitLab Credit, whichever runs out first.',
            'ArtifactRegistry|Start a %{days}-day trial with %{credits} free GitLab Credits, whichever runs out first.',
            offer.initialCredits,
          )
        : s__('ArtifactRegistry|Start a %{days}-day trial.');
    },
    creditsMessage(credits) {
      return n__(
        'ArtifactRegistry|%{remaining} of %{total} trial credit left.',
        'ArtifactRegistry|%{remaining} of %{total} trial credits left.',
        credits.total,
      );
    },
    async startTrial() {
      this.isStarting = true;
      this.announcement = null;

      try {
        const { data } = await this.$apollo.mutate({ mutation: startTrialMutation });
        const payload = data?.artifactCentralStartTrial;
        if (!payload) throw new Error('artifactCentralStartTrial returned no payload');

        if (payload.errors.length) {
          this.announcement = { variant: 'danger', message: payload.errors.join(' ') };
          return;
        }

        this.hasStarted = true;
        if (payload.trial) this.trial = visibleTrial(payload.trial);
        this.announcement = {
          variant: 'success',
          message: s__('ArtifactRegistry|Your Artifact Central trial has started.'),
        };
      } catch (error) {
        this.announcement = {
          variant: 'danger',
          message: __('Something went wrong. Please try again.'),
        };
        Sentry.captureException(error);
      } finally {
        this.isStarting = false;
      }

      if (this.isPendingStart) {
        await this.$apollo.queries.trial.refetch().catch(() => {});
      }
    },
  },
  trialDocsUrl: TRIAL_DOCS_URL,
  trialDocsLinkText: TRIAL_DOCS_LINK_TEXT,
  trialEndTerms: TRIAL_END_TERMS,
  i18n: {
    activeStarting: s__(
      'ArtifactRegistry|Your trial has started. Refresh the page in a few minutes to see its end date.',
    ),
    notEligible: {
      NO_TOP_LEVEL_GROUP: s__(
        'ArtifactRegistry|Create a top-level group in this organization to start a trial.',
      ),
      MULTIPLE_TOP_LEVEL_GROUPS: s__(
        'ArtifactRegistry|A trial needs an organization with exactly one top-level group.',
      ),
    },
  },
};
</script>

<template>
  <settings-block
    v-if="isShown"
    :title="s__('ArtifactRegistry|Free trial')"
    expanded
    data-testid="trial-settings"
  >
    <template #description>
      {{
        s__(
          'ArtifactRegistry|Try Artifact Central with real workloads before you buy it. Each subscription gets one trial.',
        )
      }}
      <gl-link :href="$options.trialDocsUrl" target="_blank" data-testid="trial-docs-link">{{
        $options.trialDocsLinkText
      }}</gl-link>
    </template>
    <template #default>
      <gl-alert
        v-if="announcement"
        :variant="announcement.variant"
        class="gl-mb-5"
        data-testid="trial-alert"
        @dismiss="announcement = null"
      >
        {{ announcement.message }}
      </gl-alert>

      <p v-if="isPendingStart" class="gl-mb-0" data-testid="trial-pending">
        {{ $options.i18n.activeStarting }}
      </p>

      <template v-else-if="isEligible">
        <template v-if="canStartTrial && trial.offer">
          <p data-testid="trial-offer">
            <gl-sprintf :message="offerMessage(trial.offer)">
              <template #days>{{ trial.offer.durationDays }}</template>
              <template #credits>{{ formatCredits(trial.offer.initialCredits) }}</template>
            </gl-sprintf>
            {{ $options.trialEndTerms }}
          </p>
          <gl-button
            variant="confirm"
            :loading="isStarting"
            data-testid="start-trial"
            @click="startTrial"
          >
            {{ s__('ArtifactRegistry|Start free trial') }}
          </gl-button>
        </template>
        <p v-else-if="canStartTrial" class="gl-mb-0" data-testid="trial-terms-unavailable">
          {{ s__("ArtifactRegistry|The trial terms aren't available yet. Try again later.") }}
        </p>
        <p v-else class="gl-mb-0" data-testid="trial-ask-admin">
          {{ askToStartMessage }}
        </p>
      </template>

      <template v-else-if="isActive">
        <p class="gl-mb-2" data-testid="trial-active">
          <gl-sprintf
            v-if="expiresOn"
            :message="s__('ArtifactRegistry|Your trial is active until %{date}.')"
          >
            <template #date>{{ expiresOn }}</template>
          </gl-sprintf>
          <template v-else>{{ $options.i18n.activeStarting }}</template>
        </p>
        <p v-if="hasCredits" class="gl-mb-0" data-testid="trial-credits">
          <gl-sprintf :message="creditsMessage(trial.credits)">
            <template #remaining>{{ formatCredits(trial.credits.remaining) }}</template>
            <template #total>{{ formatCredits(trial.credits.total) }}</template>
          </gl-sprintf>
        </p>
      </template>

      <p v-else-if="isEnded" class="gl-mb-0" data-testid="trial-ended">
        {{
          s__(
            'ArtifactRegistry|Your trial has ended. If your subscription accepted the usage billing terms, Artifact Central keeps working. If not, pushes stop until your subscription owner accepts them. Pulls continue to work.',
          )
        }}
      </p>

      <p v-else-if="isNotEligible" class="gl-mb-0" data-testid="trial-not-eligible">
        {{ notEligibleMessage }}
      </p>
    </template>
  </settings-block>
</template>
