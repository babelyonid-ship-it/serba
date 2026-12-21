import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import createDefaultClient from '~/lib/graphql';
import OrbitDiscoveryInfo from './components/orbit_discovery_info.vue';

Vue.use(VueApollo);

const apolloProvider = new VueApollo({
  defaultClient: createDefaultClient(),
});

export function initOrbitDiscoveryInfo() {
  const el = document.getElementById('js-orbit-discovery-info');

  if (!el) {
    return null;
  }

  const { groupPath, settingsPath } = el.dataset;

  return initVueApp({
    el,
    name: 'OrbitDiscoveryInfoRoot',
    apolloProvider,
    component: OrbitDiscoveryInfo,
    props: { groupPath, settingsPath },
  });
}
