<script>
import { GlAlert, GlButton, GlCollapse, GlLink, GlSprintf } from '@gitlab/ui';
import {
  REGISTRY_READ_ONLY_ALERT_ID,
  REGISTRY_STATUS_LIMIT_BLOCKED,
  REGISTRY_STATUS_SUSPENDED,
} from '../constants';

export default {
  name: 'ArtifactRegistryReadOnlyAlert',
  components: {
    GlAlert,
    GlButton,
    GlCollapse,
    GlLink,
    GlSprintf,
  },
  props: {
    registryStatus: {
      type: String,
      required: false,
      default: null,
    },
    gitlabComSubscriptions: {
      type: Boolean,
      required: false,
      default: false,
    },
    subscriptionsUrl: {
      type: String,
      required: true,
    },
    renewSubscriptionUrl: {
      type: String,
      required: true,
    },
    supportUrl: {
      type: String,
      required: true,
    },
    canRenewSubscription: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  data() {
    return {
      isRestoreStepsVisible: false,
    };
  },
  computed: {
    isSuspended() {
      return this.registryStatus === REGISTRY_STATUS_SUSPENDED;
    },
    isLimitBlocked() {
      return this.registryStatus === REGISTRY_STATUS_LIMIT_BLOCKED;
    },
  },
  methods: {
    toggleRestoreSteps() {
      this.isRestoreStepsVisible = !this.isRestoreStepsVisible;
    },
  },
  alertId: REGISTRY_READ_ONLY_ALERT_ID,
  restoreStepsId: `${REGISTRY_READ_ONLY_ALERT_ID}-restore-steps`,
};
</script>

<template>
  <gl-alert
    v-if="isSuspended"
    :id="$options.alertId"
    variant="warning"
    :dismissible="false"
    :title="s__('ArtifactRegistry|Artifact Central is read-only')"
    :primary-button-text="canRenewSubscription ? s__('ArtifactRegistry|Renew subscription') : null"
    :primary-button-link="canRenewSubscription ? renewSubscriptionUrl : null"
    class="gl-my-5"
    data-testid="registry-read-only-alert"
  >
    <template v-if="canRenewSubscription">
      {{
        s__(
          'ArtifactRegistry|Your GitLab subscription no longer includes Artifact Central. You can only pull artifacts until you renew your subscription.',
        )
      }}
    </template>
    <template v-else>
      {{
        s__(
          'ArtifactRegistry|Your GitLab subscription no longer includes Artifact Central. Contact your subscription owner to renew. Until then, you can only pull artifacts.',
        )
      }}
    </template>
  </gl-alert>
  <gl-alert
    v-else-if="isLimitBlocked"
    :id="$options.alertId"
    variant="warning"
    :dismissible="false"
    :title="s__('ArtifactRegistry|Pushes to Artifact Central are blocked')"
    :primary-button-text="
      canRenewSubscription ? s__('ArtifactRegistry|Go to Customers Portal') : null
    "
    :primary-button-link="canRenewSubscription ? subscriptionsUrl : null"
    class="gl-my-5"
    data-testid="registry-read-only-alert"
  >
    <template v-if="gitlabComSubscriptions && canRenewSubscription">
      <p class="gl-mb-2">
        {{
          s__(
            "ArtifactRegistry|You can pull and delete artifacts and repositories, but you can't push or make other changes.",
          )
        }}
      </p>
      <gl-button
        variant="link"
        :icon="isRestoreStepsVisible ? 'chevron-up' : 'chevron-down'"
        :aria-expanded="String(isRestoreStepsVisible)"
        :aria-controls="$options.restoreStepsId"
        data-testid="restore-steps-toggle"
        @click="toggleRestoreSteps"
        >{{ s__('ArtifactRegistry|How to restore pushes') }}</gl-button
      >
      <gl-collapse :id="$options.restoreStepsId" :visible="isRestoreStepsVisible">
        <ul class="gl-mb-0 gl-mt-2">
          <li>
            {{
              s__(
                "ArtifactRegistry|If you haven't, accept the usage billing terms in Customers Portal.",
              )
            }}
          </li>
          <li>
            {{
              s__(
                'ArtifactRegistry|Check if the Artifact Central spend control must be increased in Customers Portal.',
              )
            }}
          </li>
          <li>
            <gl-sprintf
              :message="
                s__(
                  'ArtifactRegistry|If you reached the GitLab Credits usage limit, %{linkStart}contact Support%{linkEnd}.',
                )
              "
            >
              <template #link="{ content }">
                <gl-link :href="supportUrl" target="_blank" show-external-icon>{{
                  content
                }}</gl-link>
              </template>
            </gl-sprintf>
          </li>
        </ul>
      </gl-collapse>
    </template>
    <template v-else-if="gitlabComSubscriptions">
      {{
        s__(
          "ArtifactRegistry|You can pull and delete artifacts and repositories, but you can't push or make other changes. Contact your subscription owner for assistance.",
        )
      }}
    </template>
    <gl-sprintf
      v-else-if="canRenewSubscription"
      :message="
        s__(
          'ArtifactRegistry|You can pull and delete artifacts, but pushes are blocked until someone accepts the usage billing terms for your subscription. Accept the terms in %{boldStart}Customers Portal%{boldEnd}, or contact your subscription owner.',
        )
      "
    >
      <template #bold="{ content }">
        <strong>{{ content }}</strong>
      </template>
    </gl-sprintf>
    <template v-else>
      {{
        s__(
          'ArtifactRegistry|You can pull and delete artifacts, but pushes are blocked until your subscription owner accepts on-demand billing. Contact your administrator for assistance.',
        )
      }}
    </template>
  </gl-alert>
</template>
