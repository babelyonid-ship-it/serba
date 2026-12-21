import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createDefaultClient from '~/lib/graphql';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import PipelineVariablesGroupSettings from './pipeline_variables_group_settings.vue';

Vue.use(VueApollo);

const apolloProvider = new VueApollo({
  defaultClient: createDefaultClient(),
});

export default (containerId = 'js-pipeline-variables-default-role') => {
  const containerEl = document.getElementById(containerId);

  if (!containerEl) {
    return false;
  }

  const { fullPath } = containerEl.dataset;

  return initVueApp({
    el: containerEl,
    name: 'PipelineVariablesRootGroupSettings',
    apolloProvider,
    provide: {
      fullPath,
    },
    component: PipelineVariablesGroupSettings,
  });
};
