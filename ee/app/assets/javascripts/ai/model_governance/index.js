import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createDefaultClient from '~/lib/graphql';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import App from './components/app.vue';

Vue.use(VueApollo);

export function initModelGovernance() {
  const el = document.getElementById('js-model-governance');

  if (!el) {
    return null;
  }

  return initVueApp({
    el,
    name: 'ModelGovernanceRoot',
    component: App,
    props: { fullPath: el.dataset.fullPath },
    apolloProvider: new VueApollo({ defaultClient: createDefaultClient() }),
  });
}
