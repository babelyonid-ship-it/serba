import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import createApolloClient from '~/lib/graphql';
import CreditCapsDashboardApp from './components/app.vue';
import { creditCapsCacheConfig } from './apollo_cache_config';

/**
 * @param {HTMLElement} el
 */
export function initCreditCapsDashboard(el) {
  if (!el) return null;

  const { namespacePath = null, organizationId = null } = el.dataset;

  Vue.use(VueApollo);
  const apolloProvider = new VueApollo({
    defaultClient: createApolloClient(
      {},
      {
        cacheConfig: creditCapsCacheConfig,
      },
    ),
  });

  return initVueApp({
    el,
    apolloProvider,
    name: 'CreditCapsDashboardRoot',
    provide: {
      namespacePath,
      organizationId,
    },
    component: CreditCapsDashboardApp,
  });
}
