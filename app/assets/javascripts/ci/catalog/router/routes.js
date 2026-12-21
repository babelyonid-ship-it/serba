import CiBundledResourceDetailsPage from '../components/pages/ci_bundled_resource_details_page.vue';
import CiResourceDetailsPage from '../components/pages/ci_resource_details_page.vue';
import {
  CI_RESOURCES_PAGE_NAME,
  CI_BUNDLED_RESOURCE_DETAILS_PAGE_NAME,
  CI_BUNDLED_RESOURCE_DETAILS_PATH_SEGMENT,
  CI_RESOURCE_DETAILS_PAGE_NAME,
} from './constants';

const bundledResourceRoutes = () => {
  if (!window.gon?.features?.ciCatalogBundledComponents) return [];

  return [
    {
      name: CI_BUNDLED_RESOURCE_DETAILS_PAGE_NAME,
      path: `/${CI_BUNDLED_RESOURCE_DETAILS_PATH_SEGMENT}/:id+`,
      component: CiBundledResourceDetailsPage,
    },
  ];
};

export const createRoutes = (listComponent) => {
  return [
    { name: CI_RESOURCES_PAGE_NAME, path: '', component: listComponent },
    // Must come before the project-backed route, which matches any path.
    ...bundledResourceRoutes(),
    { name: CI_RESOURCE_DETAILS_PAGE_NAME, path: '/:id+', component: CiResourceDetailsPage },
  ];
};
