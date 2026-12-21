import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createDefaultClient from '~/lib/graphql';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import SpaRouterView from '~/vue_shared/spa/components/router_view.vue';
import createRouter from './router';

Vue.use(VueApollo);

const apolloProvider = new VueApollo({
  defaultClient: createDefaultClient(),
});

export function initInstanceModelSelection() {
  const el = document.getElementById('js-duo-instance-model-selection');

  if (!el) {
    return null;
  }

  const {
    basePath,
    instanceId,
    modelOptions,
    betaModelsEnabled,
    duoConfigurationSettingsPath,
    canReadModelSelection,
    canUpdateModelSelection,
    canReadSelfHostedModels,
    canCreateSelfHostedModels,
    canUpdateSelfHostedModels,
    canDeleteSelfHostedModels,
    canUpdateSelfHostedModelSettings,
    isDedicatedInstance,
    canManageDapSelfHostedModels,
    modelSelectionAllowlistAvailable,
    purchaseCreditsPath,
    autoRoutingEnabled,
  } = JSON.parse(el.dataset.viewModel);

  const router = createRouter(basePath);

  return initVueApp({
    el,
    name: 'InstanceModelSelectionRootApp',
    apolloProvider,
    router,
    provide: {
      basePath,
      instanceId,
      modelOptions,
      betaModelsEnabled,
      duoConfigurationSettingsPath,
      canReadModelSelection,
      canUpdateModelSelection,
      canReadSelfHostedModels,
      canCreateSelfHostedModels,
      canUpdateSelfHostedModels,
      canDeleteSelfHostedModels,
      canUpdateSelfHostedModelSettings,
      isDedicatedInstance,
      canManageDapSelfHostedModels,
      modelSelectionAllowlistAvailable,
      purchaseCreditsPath,
      autoRoutingEnabled,
    },
    component: SpaRouterView,
  });
}
