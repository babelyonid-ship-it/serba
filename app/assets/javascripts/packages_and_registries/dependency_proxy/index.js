import Vue from 'vue';
import { parseBoolean } from '@gitlab/frontend-utils';
import { apolloProvider } from '~/packages_and_registries/dependency_proxy/graphql';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import SpaRouterView from '~/vue_shared/spa/components/router_view.vue';
import Translate from '~/vue_shared/translate';
import createRouter from './router';

Vue.use(Translate);

export const initDependencyProxyApp = () => {
  const el = document.getElementById('js-dependency-proxy');
  if (!el) {
    return null;
  }
  const { endpoint, groupPath, groupId, noManifestsIllustration, canClearCache, settingsPath } =
    el.dataset;
  return initVueApp({
    el,
    name: 'ContainerRegistryRouterViewRoot',
    apolloProvider,
    router: createRouter(endpoint),
    provide: {
      groupPath,
      groupId,
      noManifestsIllustration,
      canClearCache: parseBoolean(canClearCache),
      settingsPath,
    },
    component: SpaRouterView,
  });
};
