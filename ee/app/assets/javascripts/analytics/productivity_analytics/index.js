import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import DateRange from '~/analytics/shared/components/daterange.vue';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import createDefaultClient from '~/lib/graphql';
import { queryToObject } from '~/lib/utils/url_utility';
import { stripTimezoneFromISODate } from '~/lib/utils/datetime/date_format_utility';
import { buildGroupFromDataset, buildProjectFromDataset } from '../shared/utils';
import ProductivityAnalyticsApp from './components/app.vue';
import FilterDropdowns from './components/filter_dropdowns.vue';
import FilteredSearchProductivityAnalytics from './filtered_search_productivity_analytics';
import store from './store';
import { getLabelsEndpoint, getMilestonesEndpoint } from './utils';

Vue.use(VueApollo);

const apolloProvider = new VueApollo({
  defaultClient: createDefaultClient(),
});

export default () => {
  const container = document.getElementById('js-productivity-analytics');
  const groupProjectSelectContainer = container.querySelector('.js-group-project-select-container');
  const searchBarContainer = container.querySelector('.js-search-bar');

  // we need to store the HTML content so we can reset it later
  const issueFilterHtml = searchBarContainer.querySelector('.issues-filters').innerHTML;
  const timeframeContainer = container.querySelector('.js-timeframe-container');
  const appContainer = container.querySelector('.js-productivity-analytics-app-container');

  const { mergedAfter, mergedBefore } = container.dataset;

  // Since these dates are in UTC and will be used to populate the date range picker and their related URL query parameters, we're ignoring the time zone's offset here to prevent unwanted time zone conversions upon refreshing the page
  const mergedAfterDate = new Date(stripTimezoneFromISODate(mergedAfter));
  const mergedBeforeDate = new Date(stripTimezoneFromISODate(mergedBefore));

  const { endpoint, emptyStateSvgPath, noAccessSvgPath } = appContainer.dataset;
  const minDate = timeframeContainer.dataset.startDate
    ? new Date(timeframeContainer.dataset.startDate)
    : null;

  const group = buildGroupFromDataset(container.dataset);

  let project = null;

  let initialData = {
    mergedAfter: mergedAfterDate,
    mergedBefore: mergedBeforeDate,
    minDate,
  };

  // let's set the initial data (from URL query params) only if we receive a valid group from BE
  if (group) {
    project = buildProjectFromDataset(container.dataset);

    const {
      authorUsername,
      labelName,
      milestoneTitle,
      'not[author_username]': notAuthorUsername,
      'not[milestone_title]': notMilestoneTitle,
      'not[label_name][]': notLabelName,
    } = queryToObject(window.location.search);

    initialData = {
      ...initialData,
      groupNamespace: group.full_path,
      projectPath: project ? project.path_with_namespace : null,
      authorUsername,
      labelName,
      milestoneTitle,
      notAuthorUsername,
      notLabelName,
      notMilestoneTitle,
    };
  }

  let filterManager;

  const initFilteredSearch = ({
    groupNamespace,
    groupId,
    projectNamespace = '',
    projectId = null,
  }) => {
    // let's unbind attached event handlers first and reset the template
    if (filterManager) {
      filterManager.cleanup();

      // eslint-disable-next-line no-unsanitized/property
      searchBarContainer.innerHTML = issueFilterHtml;
    }

    searchBarContainer.classList.remove('hide');

    const filteredSearchInput = searchBarContainer.querySelector('.filtered-search');
    const labelsEndpoint = getLabelsEndpoint(groupNamespace, projectNamespace);
    const milestonesEndpoint = getMilestonesEndpoint(groupNamespace, projectNamespace);

    filteredSearchInput.dataset.groupId = groupId;

    if (projectId) {
      filteredSearchInput.dataset.projectId = projectId;
    }

    filteredSearchInput.dataset.labelsEndpoint = labelsEndpoint;
    filteredSearchInput.dataset.milestonesEndpoint = milestonesEndpoint;
    filterManager = new FilteredSearchProductivityAnalytics({ isGroup: false });
    filterManager.setup();
  };

  // let's not fetch any data by default since we might not have a valid group yet
  let skipFetch = true;

  store.dispatch('setEndpoint', endpoint);

  if (group) {
    initFilteredSearch({
      groupNamespace: group.full_path,
      groupId: group.id,
      projectNamespace: project?.path_with_namespace || null,
      projectId: container.dataset.projectId || null,
    });

    // let's fetch data now since we do have a valid group
    skipFetch = false;
  }

  store.dispatch('filters/setInitialData', { skipFetch, data: initialData });

  initVueApp({
    el: groupProjectSelectContainer,
    name: 'FilterDropdownsRoot',
    apolloProvider,
    store,
    component: FilterDropdowns,
    props: {
      group,
      project,
    },
    events: {
      'project-selected': ({ groupNamespace, groupId, projectNamespace, projectId }) =>
        initFilteredSearch({
          groupNamespace,
          groupId,
          projectNamespace,
          projectId: getIdFromGraphQLId(projectId),
        }),
    },
  });

  initVueApp({
    el: timeframeContainer,
    name: 'DateRangeRoot',
    component: DateRange,
    props: {
      // Only setInitialData, above, writes groupNamespace, so it is final here.
      show: store.state.filters.groupNamespace !== null,
      startDate: mergedAfterDate,
      endDate: mergedBeforeDate,
      minDate,
    },
    events: {
      change: ({ startDate, endDate }) =>
        store.dispatch('filters/setDateRange', { startDate, endDate }),
    },
  });

  initVueApp({
    el: appContainer,
    name: 'ProductivityAnalyticsAppRoot',
    store,
    component: ProductivityAnalyticsApp,
    props: {
      emptyStateSvgPath,
      noAccessSvgPath,
    },
  });
};
