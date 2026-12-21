import { parseBoolean } from '@gitlab/frontend-utils';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createDefaultClient from '~/lib/graphql';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import GranularScopesPicker from './components/granular_scopes_picker.vue';

export const initOAuthApplicationGranularScopes = () => {
  const el = document.querySelector('#js-oauth-application-granular-scopes');

  if (!el) {
    return null;
  }

  Vue.use(VueApollo);

  const {
    allowedAccessLevels,
    declaredSetUnrepresentable,
    groupFullPath,
    groupName,
    initialScopes,
    instanceWide,
    keepsDeclaredSet,
  } = el.dataset;

  return initVueApp({
    el,
    name: 'OAuthApplicationGranularScopesRoot',
    apolloProvider: new VueApollo({ defaultClient: createDefaultClient() }),
    component: GranularScopesPicker,
    props: {
      allowedAccessLevels: JSON.parse(allowedAccessLevels),
      groupFullPath: groupFullPath || null,
      groupName: groupName || null,
      instanceWide: parseBoolean(instanceWide),
      initialScopes: JSON.parse(initialScopes || '[]'),
      keepsDeclaredSet: parseBoolean(keepsDeclaredSet),
      declaredSetUnrepresentable: parseBoolean(declaredSetUnrepresentable),
    },
  });
};
