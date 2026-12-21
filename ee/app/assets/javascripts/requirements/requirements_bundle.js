import { defaultDataIdFromObject } from '@apollo/client/core';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { parseBoolean } from '@gitlab/frontend-utils';
import createDefaultClient from '~/lib/graphql';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';

import RequirementsRoot from './components/requirements_root.vue';

import { filterState } from './constants';

Vue.use(VueApollo);

export default () => {
  const el = document.getElementById('js-requirements-app');

  if (!el) {
    return false;
  }

  const apolloProvider = new VueApollo({
    defaultClient: createDefaultClient(
      {},
      {
        cacheConfig: {
          dataIdFromObject: (object) =>
            // eslint-disable-next-line no-underscore-dangle
            object.__typename === 'Requirement' ? object.iid : defaultDataIdFromObject(object),
        },
      },
    ),
  });

  const {
    filterBy,
    page,
    next,
    prev,
    textSearch,
    authorUsernames,
    status,
    sortBy,
    projectPath,
    emptyStatePath,
    opened,
    archived,
    all,
    canCreateRequirement,
    requirementsImportCsvPath: importCsvPath,
    currentUserEmail,
    descriptionPreviewPath,
    descriptionHelpPath,
  } = el.dataset;

  return initVueApp({
    el,
    name: 'RequirementsRootRoot',
    apolloProvider,
    provide: {
      descriptionPreviewPath,
      descriptionHelpPath,
    },
    component: RequirementsRoot,
    props: {
      projectPath,
      initialFilterBy: filterBy ? filterState[filterBy] : filterState.opened,
      initialTextSearch: textSearch,
      initialAuthorUsernames: authorUsernames ? JSON.parse(authorUsernames) : [],
      initialStatus: status,
      initialSortBy: sortBy,
      initialRequirementsCount: {
        OPENED: parseInt(opened, 10),
        ARCHIVED: parseInt(archived, 10),
        ALL: parseInt(all, 10),
      },
      page: parseInt(page, 10) || 1,
      prev,
      next,
      emptyStatePath,
      canCreateRequirement: parseBoolean(canCreateRequirement),
      importCsvPath,
      currentUserEmail,
    },
  });
};
