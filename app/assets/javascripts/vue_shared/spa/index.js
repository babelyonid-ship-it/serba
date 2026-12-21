import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createDefaultClient from '~/lib/graphql';
import { injectVueAppBreadcrumbs } from '~/lib/utils/breadcrumbs';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import { activeNavigationWatcher } from './utils';
import breadcrumbs from './components/spa_breadcrumbs.vue';
import RootComponent from './components/spa_root.vue';

export const initSinglePageApplication = ({
  name = 'SinglePageApplication',
  el,
  router,
  apolloCacheConfig = {},
  apolloProvider: providedApolloProvider,
  breadcrumbComponent = breadcrumbs,
  provide,
}) => {
  if (!el) {
    throw new Error('You must provide a `el` prop to initSinglePageApplication');
  }

  if (!router) {
    throw new Error('You must provide a `router` prop to initSinglePageApplication');
  }

  let apolloProvider = providedApolloProvider;

  // To not have an apollo cache, explicitly pass null
  if (!apolloProvider && apolloCacheConfig) {
    Vue.use(VueApollo);

    apolloProvider = new VueApollo({
      defaultClient: createDefaultClient(apolloCacheConfig),
    });
  }
  router.beforeEach(activeNavigationWatcher);

  injectVueAppBreadcrumbs(router, breadcrumbComponent, apolloProvider);

  return initVueApp({
    el,
    name,
    router,
    apolloProvider,
    provide,
    component: RootComponent,
  });
};
