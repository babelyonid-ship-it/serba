<script>
import { DISCOVERY_PAGE_PROJECT_OVERVIEW } from 'ee/orbit/components/discovery/constants';
import OrbitDiscoveryCard from 'ee/orbit/components/discovery/orbit_discovery_card.vue';
import OrbitDiscoveryOffer from 'ee/orbit/components/discovery/orbit_discovery_offer.vue';

export default {
  name: 'OrbitDiscoveryInfo',
  components: { OrbitDiscoveryCard, OrbitDiscoveryOffer },
  props: {
    groupPath: {
      type: String,
      required: true,
    },
    settingsPath: {
      type: String,
      required: true,
    },
  },
  DISCOVERY_PAGE_PROJECT_OVERVIEW,
};
</script>

<template>
  <orbit-discovery-offer :group-path="groupPath" :page="$options.DISCOVERY_PAGE_PROJECT_OVERVIEW">
    <template #default="{ dismiss, experimentContext }">
      <div class="project-page-sidebar-block gl-border-b gl-border-b-subtle gl-py-4">
        <orbit-discovery-card
          :text="s__('Orbit|View connections between projects')"
          :set-up-path="settingsPath"
          :page="$options.DISCOVERY_PAGE_PROJECT_OVERVIEW"
          :experiment-context="experimentContext"
          @dismiss="dismiss"
        />
      </div>
    </template>
  </orbit-discovery-offer>
</template>
