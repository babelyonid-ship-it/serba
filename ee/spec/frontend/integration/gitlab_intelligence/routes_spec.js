import { getText, waitForElement } from 'ee_jest/integration/helpers/test_helpers';
import { findBreadcrumbs, findPageHeading, mountGitlabIntelligence } from './test_setup';

describe('GitLab Intelligence routes', () => {
  it.each([
    ['/', 'GitLab Intelligence'],
    ['/dashboards/new', 'New dashboard'],
    ['/dashboards/1/edit', 'Edit dashboard'],
    ['/unknown', 'GitLab Intelligence'],
  ])('renders the %s page', async (path, heading) => {
    mountGitlabIntelligence(path);

    expect(getText(await waitForElement(findPageHeading))).toBe(heading);
  });

  it.each([
    ['/', [{ text: 'GitLab Intelligence', href: '/explore/gitlab-intelligence/' }]],
    [
      '/dashboards/new',
      [
        { text: 'GitLab Intelligence', href: '/explore/gitlab-intelligence/' },
        { text: 'New dashboard', href: '/explore/gitlab-intelligence/dashboards/new' },
      ],
    ],
    [
      '/dashboards/7/edit',
      [
        { text: 'GitLab Intelligence', href: '/explore/gitlab-intelligence/' },
        { text: 'Edit dashboard', href: '/explore/gitlab-intelligence/dashboards/7/edit' },
      ],
    ],
  ])('shows the breadcrumbs of the %s page', async (path, breadcrumbs) => {
    mountGitlabIntelligence(path);
    await waitForElement(findPageHeading);

    expect(findBreadcrumbs()).toEqual(breadcrumbs);
  });
});
