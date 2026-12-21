<script>
import { fetchPolicies } from '~/lib/graphql';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import UserCalloutDismisser from '~/vue_shared/components/user_callout_dismisser.vue';
import orbitDiscoveryCardQuery from '../../graphql/queries/orbit_discovery_card.query.graphql';

/**
 * Asks the server whether to show the offer after the page has loaded, so that the answer never
 * holds up the page. The slot gets `dismiss`, which hides the offer on every page, and
 * `experimentContext` for the events of the offer.
 */
export default {
  name: 'OrbitDiscoveryOffer',
  components: { UserCalloutDismisser },
  props: {
    groupPath: {
      type: String,
      required: true,
    },
    page: {
      type: String,
      required: true,
    },
  },
  data() {
    return {
      experimentContext: null,
    };
  },
  async created() {
    try {
      // The server enters the group into the experiment when it answers, so every page load has to reach it.
      const { data } = await this.$apollo.query({
        query: orbitDiscoveryCardQuery,
        variables: { fullPath: this.groupPath, page: this.page.toUpperCase() },
        fetchPolicy: fetchPolicies.NO_CACHE,
      });
      // Null when the server gives no card, for example when the user cannot read the Orbit setting.
      const card = data?.group?.orbit?.discoveryCard;

      if (card?.show && card.experimentContext) {
        const { experiment, key, variant } = card.experimentContext;

        this.experimentContext = { experiment, key, variant };
      }
    } catch (error) {
      Sentry.captureException(error);
    }
  },
};
</script>

<template>
  <user-callout-dismisser v-if="experimentContext" feature-name="orbit_discovery_card" skip-query>
    <template #default="{ dismiss, shouldShowCallout }">
      <slot v-if="shouldShowCallout" :dismiss="dismiss" :experiment-context="experimentContext" />
    </template>
  </user-callout-dismisser>
</template>
