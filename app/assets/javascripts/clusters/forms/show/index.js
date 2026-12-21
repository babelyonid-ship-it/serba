import { parseBoolean } from '@gitlab/frontend-utils';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import IntegrationForm from '../components/integration_form.vue';

export default () => {
  const entryPoint = document.querySelector('#js-cluster-details-form');

  if (!entryPoint) {
    return;
  }

  const {
    enabled,
    editable,
    environmentScope,
    baseDomain,
    autoDevopsHelpPath,
    externalEndpointHelpPath,
  } = entryPoint.dataset;

  initVueApp({
    el: entryPoint,
    name: 'ClustersIntegrationFormRoot',
    provide: {
      enabled: parseBoolean(enabled),
      editable: parseBoolean(editable),
      environmentScope,
      baseDomain,
      autoDevopsHelpPath,
      externalEndpointHelpPath,
    },
    component: IntegrationForm,
  });
};
