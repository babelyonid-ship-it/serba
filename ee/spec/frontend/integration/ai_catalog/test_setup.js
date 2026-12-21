import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createDefaultClient from '~/lib/graphql';
import { assignRouter, fullMount } from 'ee_jest/integration/helpers/test_helpers';
import { createRouter } from 'ee/ai/catalog/router';
import { NAMESPACE_EXPLORE, NAMESPACE_PROJECT } from 'ee/ai/catalog/constants';
import AiCatalogItem from 'ee/ai/catalog/pages/ai_catalog_item.vue';
import AiCatalogBreadcrumbs from 'ee/ai/catalog/router/ai_catalog_breadcrumbs.vue';
import { createRouter as createAutomateRouter } from 'ee/ai/duo_agents_platform/router';
import { AGENT_PLATFORM_PROJECT_PAGE } from 'ee/ai/duo_agents_platform/constants';

Vue.use(VueApollo);

beforeEach(() => {
  window.gon = {
    ...window.gon,
    features: { ...window.gon?.features },
  };
});

afterEach(() => {
  document.getElementById('gl-toaster')?.remove();
});

// Mirrors ee/app/assets/javascripts/ai/catalog/index.js
export const EXPLORE_PROVIDE = {
  namespace: NAMESPACE_EXPLORE,
  isGlobalNamespace: true,
  isProjectNamespace: false,
  isGroupNamespace: false,
  aiImpactDashboardEnabled: false,
  showLegalDisclaimer: false,
};

// Mirrors ee/app/assets/javascripts/ai/duo_agents_platform/index.js
// + namespace/project/index.js
export const PROJECT_PROVIDE = {
  namespace: NAMESPACE_PROJECT,
  isGlobalNamespace: false,
  isProjectNamespace: true,
  isGroupNamespace: false,
  projectId: '1',
  projectPath: 'gitlab-org/gitlab',
  rootGroupId: null,
  aiImpactDashboardEnabled: false,
  aiImpactDashboardPath: null,
};

const createAiCatalogRouter = () => createRouter('/');
const createProjectCatalogRouter = () => createAutomateRouter('/', AGENT_PLATFORM_PROJECT_PAGE);

// Monaco requires browser APIs that jsdom does not provide.
export const SourceEditorStub = {
  props: ['value'],
  emits: ['input'],
  template: `<textarea :value="value" @input="$emit('input', $event.target.value)" />`,
};

export function mountAiCatalogComponent({
  component,
  routePath,
  apolloProvider,
  provide,
  propsData,
  stubs,
  attachTo = document.body,
  projectRouter = false,
}) {
  if (!provide) {
    throw new Error(
      'mountAiCatalogComponent requires a `provide` argument. Use PROJECT_PROVIDE or EXPLORE_PROVIDE.',
    );
  }

  const router = assignRouter(projectRouter ? createProjectCatalogRouter : createAiCatalogRouter, {
    routerPath: routePath,
  });
  const wrapper = fullMount(component, {
    router,
    apolloProvider,
    provide,
    propsData,
    stubs,
    attachTo,
  });

  return { wrapper, router };
}

// Mirrors ee/app/assets/javascripts/ai/duo_agents_platform/index.js: the Automate router,
// with the breadcrumbs mounted beside the page on the same router.
export function mountAutomateItemWithBreadcrumbs({ routePath, apolloProvider, propsData }) {
  const router = assignRouter(createProjectCatalogRouter, {
    routerPath: routePath,
  });
  const provide = { ...PROJECT_PROVIDE, showCatalogRootCrumb: false };

  fullMount(AiCatalogItem, { router, apolloProvider, provide, propsData });

  return fullMount(AiCatalogBreadcrumbs, {
    router,
    provide,
    propsData: { staticBreadcrumbs: [] },
  });
}

export function createApolloProvider() {
  return new VueApollo({ defaultClient: createDefaultClient() });
}
