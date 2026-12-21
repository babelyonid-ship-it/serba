import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { parseBoolean } from '@gitlab/frontend-utils';
import createDefaultClient from '~/lib/graphql';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import WikiTemplatesApp from './components/wiki_templates_app.vue';
import projectWikiPagesQuery from './graphql/wiki_pages.query.graphql';

export const mountWikiTemplates = ({ wikiPagesQuery = projectWikiPagesQuery } = {}) => {
  const el = document.querySelector('#js-vue-wiki-templates');

  if (!el) return false;

  const {
    containerFullPath,
    wikiBasePath,
    templatesUrl,
    newTemplateUrl,
    newFromTemplateUrl,
    cloneSshUrl,
    cloneHttpUrl,
    sortDirection,
    canCreate,
  } = el.dataset;

  Vue.use(VueApollo);
  const apolloProvider = new VueApollo({
    defaultClient: createDefaultClient(),
  });

  return initVueApp({
    el,
    name: 'WikiTemplatesRoot',
    apolloProvider,
    provide: {
      wikiPagesQuery,
      containerFullPath,
      wikiBasePath,
      templatesUrl,
      newTemplateUrl,
      newFromTemplateUrl,
      cloneSshUrl,
      cloneHttpUrl,
      sortDirection,
      canCreate: parseBoolean(canCreate),
    },
    component: WikiTemplatesApp,
  });
};
