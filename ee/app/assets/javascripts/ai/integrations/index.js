import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { parseBoolean } from '@gitlab/frontend-utils';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import createDefaultClient from '~/lib/graphql';
import IntegrationsApp from './components/integrations_app.vue';
import AnthropicComplianceKeyPage from './components/anthropic_compliance_key_page.vue';
import ClaudePage from './components/claude_page.vue';
import ClaudeSetupPage from './components/claude_setup_page.vue';
import { resolvers } from './graphql/resolvers';

Vue.use(VueApollo);

export const initAiIntegrationsApp = () => {
  const el = document.getElementById('js-ai-integrations');

  if (!el) return null;

  const {
    groupFullPath,
    auditEventsPath,
    keyPagePath,
    canManage,
    complianceApiAvailable,
    claudeAvailable,
    claudeCanManage,
    claudeSetupPath,
    claudeEditPath,
    claudeUsersPath,
  } = el.dataset;

  return initVueApp({
    el,
    name: 'AiIntegrationsRoot',
    apolloProvider: new VueApollo({ defaultClient: createDefaultClient(resolvers) }),
    component: IntegrationsApp,
    props: {
      groupFullPath,
      auditEventsPath,
      keyPagePath,
      canManage: parseBoolean(canManage),
      complianceApiAvailable: parseBoolean(complianceApiAvailable),
      claudeAvailable: parseBoolean(claudeAvailable),
      claudeCanManage: parseBoolean(claudeCanManage),
      claudeSetupPath,
      claudeEditPath,
      claudeUsersPath,
    },
  });
};

export const initAnthropicComplianceKeyApp = () => {
  const el = document.getElementById('js-anthropic-compliance-key');

  if (!el) return null;

  const { groupFullPath, integrationsPath } = el.dataset;

  return initVueApp({
    el,
    name: 'AnthropicComplianceKeyRoot',
    apolloProvider: new VueApollo({ defaultClient: createDefaultClient() }),
    component: AnthropicComplianceKeyPage,
    props: { groupFullPath, integrationsPath },
  });
};

export const initClaudeIntegrationApp = () => {
  const el = document.getElementById('js-ai-claude-integration');

  if (!el) return null;

  const { groupFullPath, canManage, setupPath, editPath } = el.dataset;

  return initVueApp({
    el,
    name: 'AiClaudeIntegrationRoot',
    apolloProvider: new VueApollo({ defaultClient: createDefaultClient(resolvers) }),
    component: ClaudePage,
    props: { groupFullPath, canManage: parseBoolean(canManage), setupPath, editPath },
  });
};

export const initClaudeSetupApp = () => {
  const el = document.getElementById('js-ai-claude-setup');

  if (!el) return null;

  const { groupFullPath, returnPath, claudePath } = el.dataset;

  return initVueApp({
    el,
    name: 'AiClaudeSetupRoot',
    apolloProvider: new VueApollo({ defaultClient: createDefaultClient(resolvers) }),
    component: ClaudeSetupPage,
    props: { groupFullPath, returnPath, claudePath },
  });
};
