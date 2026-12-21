import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { parseBoolean } from '@gitlab/frontend-utils';
import { provideWebIdeLink } from 'ee_else_ce/pages/projects/shared/web_ide_link/provide_web_ide_link';
import { convertObjectPropsToCamelCase } from '~/lib/utils/common_utils';
import { joinPaths, webIDEUrl } from '~/lib/utils/url_utility';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import WebIdeButton from 'ee_else_ce/vue_shared/components/web_ide_link.vue';
import createDefaultClient from '~/lib/graphql';

Vue.use(VueApollo);

const apolloProvider = new VueApollo({
  defaultClient: createDefaultClient(),
});

export function initWebIdeLink({ el }) {
  if (!el) return null;

  const { projectPath, ref, isBlob, webIdeUrl, showGitpodButton, gitpodEnabled, ...options } =
    convertObjectPropsToCamelCase(JSON.parse(el.dataset.options));
  const { cssClasses, defaultBranch } = el.dataset;

  return initVueApp({
    el,
    name: 'WebIdeButtonRoot',
    apolloProvider,
    provide: {
      projectPath,
      ...provideWebIdeLink(options),
    },
    component: WebIdeButton,
    props: {
      isBlob,
      webIdeUrl: isBlob
        ? webIdeUrl
        : webIDEUrl(joinPaths('/', projectPath, 'edit', ref || defaultBranch, '-', '/')),
      projectPath,
      isGitpodEnabledForInstance: parseBoolean(showGitpodButton),
      isGitpodEnabledForUser: parseBoolean(gitpodEnabled),
      cssClasses,
      ...options,
      gitRef: ref,
    },
  });
}
