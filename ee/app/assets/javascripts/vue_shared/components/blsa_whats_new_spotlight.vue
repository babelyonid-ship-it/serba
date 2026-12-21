<script>
import { GlAlert, GlButton, GlLink } from '@gitlab/ui';
import { helpPagePath } from '~/helpers/help_page_helper';
import { InternalEvents } from '~/tracking';
import UserGroupCalloutDismisser from '~/vue_shared/components/user_group_callout_dismisser.vue';

export default {
  name: 'BlsaWhatsNewSpotlight',
  components: {
    GlAlert,
    GlButton,
    GlLink,
    UserGroupCalloutDismisser,
  },
  mixins: [InternalEvents.mixin()],
  inject: ['rootGroupId'],
  props: {
    canAct: {
      type: Boolean,
      required: true,
    },
    modelSelectionPath: {
      type: String,
      required: false,
      default: '',
    },
  },
  learnMoreHelpPath: helpPagePath('user/application_security/business_logic_scanning/_index'),
  mounted() {
    if (this.$refs.dismisser?.shouldShowCallout) {
      this.trackEvent('view_blsa_whats_new_spotlight');
    }
  },
  methods: {
    onSelectModelClick() {
      this.trackEvent('click_select_model_blsa_spotlight');
    },
    onLearnMoreClick() {
      this.trackEvent('click_learn_more_blsa_spotlight');
    },
    onDismiss(dismiss) {
      this.trackEvent('hide_blsa_whats_new_spotlight');
      dismiss();
    },
  },
};
</script>

<template>
  <user-group-callout-dismisser
    ref="dismisser"
    feature-name="blsa_fable_selection_spotlight"
    :group-id="rootGroupId"
    skip-query
  >
    <template #default="{ dismiss, shouldShowCallout }">
      <gl-alert
        v-if="shouldShowCallout"
        variant="info"
        :title="s__('SecurityConfiguration|Business Logic Security Analyzer')"
        data-testid="blsa-whats-new-spotlight"
        @dismiss="onDismiss(dismiss)"
      >
        <p class="gl-mb-0">
          {{
            s__(
              `SecurityConfiguration|Finds authorization and business-logic vulnerabilities that rule-based SAST can't and reports them where you already triage. Open beta for Ultimate groups on GitLab.com: a group Owner turns it on under Experiment and beta features. For a deeper scan on the repositories that matter most, select Claude Fable 5.2 under Model selection; it takes longer and uses more credits than the default model. Scans use GitLab Credits.`,
            )
          }}
          <gl-link :href="$options.learnMoreHelpPath" @click="onLearnMoreClick">{{
            __('Learn more')
          }}</gl-link>
        </p>
        <p
          v-if="!canAct"
          class="gl-mb-0 gl-mt-2 gl-text-subtle"
          data-testid="blsa-spotlight-no-permission"
        >
          {{
            s__(
              'SecurityConfiguration|A group Owner can select Claude Fable 5.2 under Model selection.',
            )
          }}
        </p>
        <template v-if="canAct && modelSelectionPath" #actions>
          <gl-button
            category="primary"
            variant="confirm"
            :href="modelSelectionPath"
            data-testid="blsa-spotlight-select-model"
            @click="onSelectModelClick"
          >
            {{ s__('SecurityConfiguration|Select Claude Fable 5.2') }}
          </gl-button>
        </template>
      </gl-alert>
    </template>
  </user-group-callout-dismisser>
</template>
