import Vue from 'vue';
import VueRouter from 'vue-router';
import { injectVueAppBreadcrumbs } from '~/lib/utils/breadcrumbs';
import { staticBreadcrumbs } from '~/lib/utils/breadcrumbs_state';
import { unmountVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import GitlabIntelligenceBreadcrumbs from './components/breadcrumbs.vue';
import { createRoutes } from './router';

// The app's integration with the page it runs in: the URL, through a history router, and the
// breadcrumbs. How an MFE host offers these is still open, so nothing else in the app touches them.

Vue.use(VueRouter);

// Vue Router keeps the path of a history entry in the entry's state, and rewrites the entry
// it leaves to that path. GlTabs and other code write an entry with an empty state, so after
// going back or forward onto one, the path is put back before the router needs it.
const restoreHistoryStatePath = (to, _from, failure) => {
  const { state } = window.history;

  if (failure || !state || state.current) return;

  window.history.replaceState({ ...state, current: to.fullPath }, '');
};

export const createRouter = (base) => {
  const router = new VueRouter({ mode: 'history', base, routes: createRoutes() });

  router.afterEach(restoreHistoryStatePath);

  return router;
};

export const initHostIntegration = (basePath) => {
  const router = createRouter(basePath);
  const breadcrumbsApp = injectVueAppBreadcrumbs(router, GitlabIntelligenceBreadcrumbs);

  const destroy = () => {
    // `false` when the page has no place for breadcrumbs.
    if (breadcrumbsApp) {
      unmountVueApp(breadcrumbsApp);
      // Lets the top bar show the page's own breadcrumbs again.
      staticBreadcrumbs.hasInjectedBreadcrumbs = false;
    }
    // Unmounting its apps only stops the router reading the history, which keeps its own
    // `popstate` listener until it is destroyed.
    router.history.destroy();
  };

  return { router, destroy };
};
