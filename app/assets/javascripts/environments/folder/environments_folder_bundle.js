import Vue from 'vue';
import VueApollo from 'vue-apollo';
import VueRouter from 'vue-router';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import SpaRouterView from '~/vue_shared/spa/components/router_view.vue';
import Translate from '~/vue_shared/translate';
import { ENVIRONMENTS_SCOPE } from '../constants';
import { apolloProvider as createApolloProvider } from '../graphql/client';
import EnvironmentsFolderApp from './environments_folder_app.vue';

Vue.use(Translate);
Vue.use(VueApollo);

export default () => {
  const el = document.getElementById('environments-folder-list-view');

  if (!el) return null;

  Vue.use(VueRouter);

  const apolloProvider = createApolloProvider();
  const environmentsData = el.dataset;
  const folderPath = environmentsData.endpoint.replace('.json', '');
  const { projectPath, folderName, helpPagePath } = environmentsData;

  const router = new VueRouter({
    mode: 'history',
    base: window.location.pathname,
    routes: [
      {
        path: '/',
        name: 'environments_folder',
        component: EnvironmentsFolderApp,
        props: (route) => ({
          scope: route.query.scope || ENVIRONMENTS_SCOPE.ACTIVE,
          page: Number(route.query.page || '1'),
          folderName,
          folderPath,
        }),
      },
    ],
    scrollBehavior(to, from, savedPosition) {
      if (savedPosition) {
        return savedPosition;
      }
      return { top: 0 };
    },
  });

  return initVueApp({
    el,
    name: 'RouterViewRoot',
    provide: {
      projectPath,
      helpPagePath,
    },
    apolloProvider,
    router,
    component: SpaRouterView,
  });
};
