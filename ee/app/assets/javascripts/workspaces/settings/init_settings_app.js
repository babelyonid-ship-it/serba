import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { parseBoolean } from '@gitlab/frontend-utils';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import createDefaultClient from '~/lib/graphql';
import { convertObjectPropsToCamelCase } from '~/lib/utils/common_utils';
import App from './pages/app.vue';

Vue.use(VueApollo);

const createApolloProvider = () => {
  const defaultClient = createDefaultClient();

  return new VueApollo({ defaultClient });
};

const initWorkspacesSettingsApp = () => {
  const el = document.querySelector('#js-workspaces-settings');

  if (!el) {
    return null;
  }

  const { namespace, canCreateClusterAgentMapping, canDeleteClusterAgentMapping } =
    convertObjectPropsToCamelCase(el.dataset);

  return initVueApp({
    el,
    name: 'WorkspacesSettingsRoot',
    apolloProvider: createApolloProvider(),
    provide: {
      namespace,
      canCreateClusterAgentMapping: parseBoolean(canCreateClusterAgentMapping),
      canDeleteClusterAgentMapping: parseBoolean(canDeleteClusterAgentMapping),
    },
    component: App,
  });
};

export { initWorkspacesSettingsApp };
