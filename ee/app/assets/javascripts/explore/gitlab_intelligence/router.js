import { s__ } from '~/locale';
import NestedRouteApp from '~/vue_shared/spa/components/router_view.vue';
import { EDIT_DASHBOARD_ROUTE_NAME, HOME_ROUTE_NAME, NEW_DASHBOARD_ROUTE_NAME } from './constants';
import DashboardBuilderPage from './pages/dashboard_builder.vue';
import HomePage from './pages/home.vue';

// Each route's `meta.text` is its breadcrumb, or a function that returns it from reactive state.
// The pages nest under the root so every page's breadcrumb starts with GitLab Intelligence.
export const createRoutes = () => [
  {
    path: '/',
    component: NestedRouteApp,
    meta: { text: s__('GitLabIntelligence|GitLab Intelligence') },
    children: [
      { name: HOME_ROUTE_NAME, path: '', component: HomePage },
      {
        name: NEW_DASHBOARD_ROUTE_NAME,
        path: 'dashboards/new',
        component: DashboardBuilderPage,
        meta: { text: s__('GitLabIntelligence|New dashboard') },
      },
      {
        name: EDIT_DASHBOARD_ROUTE_NAME,
        path: 'dashboards/:id/edit',
        component: DashboardBuilderPage,
        props: true,
        meta: { text: s__('GitLabIntelligence|Edit dashboard') },
      },
    ],
  },
  { path: '*', redirect: '/' },
];
