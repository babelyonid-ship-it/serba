import setWindowLocation from 'helpers/set_window_location_helper';
import { registerBootstrappedApp, screen } from 'ee_jest/integration/helpers/test_helpers';
import { initGitlabIntelligence, unmountGitlabIntelligence } from 'ee/explore/gitlab_intelligence';

const BASE_PATH = '/explore/gitlab-intelligence';
const BREADCRUMBS_TEST_ID = 'page-breadcrumbs';

export const mountGitlabIntelligence = (path = '/') => {
  setWindowLocation(`${BASE_PATH}${path}`);

  // The harness only removes app roots, so this removes the previous test's breadcrumbs.
  screen.queryByTestId(BREADCRUMBS_TEST_ID)?.remove();
  const breadcrumbs = document.createElement('div');
  breadcrumbs.dataset.testid = BREADCRUMBS_TEST_ID;
  breadcrumbs.innerHTML = '<div id="js-injected-page-breadcrumbs"></div>';
  document.body.appendChild(breadcrumbs);

  // The app mounts inside this element, so the harness leaves it, and the previous test's
  // breadcrumbs and router listeners, behind.
  const previousEl = document.getElementById('js-explore-gitlab-intelligence');
  if (previousEl) {
    unmountGitlabIntelligence(previousEl);
    previousEl.remove();
  }
  const el = document.createElement('div');
  el.id = 'js-explore-gitlab-intelligence';
  el.dataset.basePath = BASE_PATH;
  document.body.appendChild(el);

  return registerBootstrappedApp(initGitlabIntelligence());
};

export const findPageHeading = () => screen.queryByTestId('page-heading');

export const findBreadcrumbs = () =>
  Array.from(screen.getByTestId(BREADCRUMBS_TEST_ID).querySelectorAll('li a'), (link) => ({
    text: link.textContent.trim(),
    href: link.getAttribute('href'),
  }));
