import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { parseBoolean } from '@gitlab/frontend-utils';
import createDefaultClient from '~/lib/graphql';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import App from './components/app.vue';

Vue.use(VueApollo);

// Mounted on a child of `el` rather than on `el`, because the app replaces its mount point and the
// rest of the page reads `el` to tell whether the overview replacement is active.
export default (el) => {
  // Landing on commits or pipelines mounts here, and switching to Overview then runs
  // `pageBundles.show` too, so a second append would duplicate the app.
  if (el.firstElementChild) return null;

  const { projectPath, iid, aiSuggestedReviewersAvailable } = el.dataset;

  const apolloProvider = new VueApollo({
    defaultClient: createDefaultClient(),
  });

  const mountEl = document.createElement('div');
  el.appendChild(mountEl);

  return initVueApp({
    el: mountEl,
    name: 'MergeRequestAiOverviewRoot',
    apolloProvider,
    provide: {
      projectPath,
      iid,
      aiSuggestedReviewersAvailable: parseBoolean(aiSuggestedReviewersAvailable),
    },
    component: App,
  });
};
