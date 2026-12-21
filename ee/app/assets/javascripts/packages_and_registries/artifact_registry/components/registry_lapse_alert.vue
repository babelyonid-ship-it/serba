<script>
import { GlAlert, GlLink, GlSprintf } from '@gitlab/ui';
import { localeDateFormat, newDate } from '~/lib/utils/datetime_utility';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import getArtifactRegistrySuspensionQuery from '../graphql/queries/get_artifact_registry_suspension.query.graphql';
import { isReadOnlyStatus } from '../utils';

export default {
  name: 'ArtifactRegistryLapseAlert',
  components: {
    GlAlert,
    GlLink,
    GlSprintf,
  },
  inject: ['organizationGid'],
  props: {
    canRenewSubscription: {
      type: Boolean,
      required: false,
      default: false,
    },
    renewSubscriptionUrl: {
      type: String,
      required: true,
    },
    docsUrl: {
      type: String,
      required: true,
    },
  },
  data() {
    return {
      registry: null,
    };
  },
  apollo: {
    registry: {
      query: getArtifactRegistrySuspensionQuery,
      variables() {
        return { organizationId: this.organizationGid };
      },
      update: ({ organization }) => organization?.artifactCentral ?? null,
      error(error) {
        Sentry.captureException(error);
      },
    },
  },
  computed: {
    formattedSuspensionDate() {
      const { suspensionDate, status } = this.registry ?? {};
      // The read-only alert already covers a read-only registry.
      if (!suspensionDate || isReadOnlyStatus(status)) return null;

      return localeDateFormat.asDate.format(newDate(suspensionDate));
    },
  },
};
</script>

<template>
  <gl-alert
    v-if="formattedSuspensionDate"
    variant="warning"
    :dismissible="false"
    :title="s__('ArtifactRegistry|Your GitLab subscription no longer includes Artifact Central')"
    :primary-button-text="canRenewSubscription ? s__('ArtifactRegistry|Renew subscription') : ''"
    :primary-button-link="canRenewSubscription ? renewSubscriptionUrl : ''"
    class="gl-my-5"
    data-testid="registry-lapse-alert"
  >
    <gl-sprintf
      :message="
        canRenewSubscription
          ? s__(
              'ArtifactRegistry|Artifact Central becomes read-only on %{date}. Renew your subscription before then to keep full access. %{linkStart}Learn what happens next%{linkEnd}.',
            )
          : s__(
              'ArtifactRegistry|Artifact Central becomes read-only on %{date}. Contact your subscription owner to renew before then to keep full access. %{linkStart}Learn what happens next%{linkEnd}.',
            )
      "
    >
      <template #date>{{ formattedSuspensionDate }}</template>
      <template #link="{ content }">
        <gl-link :href="docsUrl" target="_blank" show-external-icon>{{ content }}</gl-link>
      </template>
    </gl-sprintf>
  </gl-alert>
</template>
