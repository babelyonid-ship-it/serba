import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { parseBoolean } from '@gitlab/frontend-utils';
import createDefaultClient from '~/lib/graphql';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import { InternalEvents } from '~/tracking';
import RoleTabs from './components/role_tabs.vue';

Vue.use(VueApollo);

const apolloProvider = new VueApollo({
  defaultClient: createDefaultClient(),
});

export const initCustomRolesApp = () => {
  const el = document.querySelector('#js-roles-and-permissions');

  if (!el) {
    return null;
  }

  const {
    groupFullPath,
    groupId,
    newRolePath,
    currentUserEmail,
    ldapUsersPath,
    isSaas,
    ldapServers = null,
    signInRestrictionsSettingsPath,
  } = el.dataset;

  const app = initVueApp({
    el,
    name: 'RolesRoot',
    apolloProvider,
    provide: {
      groupId,
      currentUserEmail,
      groupFullPath,
      newRolePath,
      ldapUsersPath,
      ldapServers: JSON.parse(ldapServers),
    },
    component: RoleTabs,
    props: { signInRestrictionsSettingsPath, isSaas: parseBoolean(isSaas) },
  });

  InternalEvents.trackEvent('view_admin_application_settings_roles_and_permissions_pageload');

  return app;
};
