import createRouter from '~/explore/analytics_dashboards/router';
import DashboardView from 'ee_else_ce/explore/analytics_dashboards/pages/details.vue';
import DashboardsList from 'ee_else_ce/explore/analytics_dashboards/pages/list.vue';

describe('analytics dashboards router', () => {
  const basePath = '/explore/analytics_dashboards';
  const breadcrumbState = { name: 'Some dashboard' };

  let router;

  beforeEach(() => {
    router = createRouter(basePath, breadcrumbState);
  });

  it('uses the provided base path', () => {
    expect(router.options.history.base).toBe(basePath);
  });

  it('matches the root list route', () => {
    const route = router.resolve('/');

    expect(route.name).toBe('root');
    expect(route.matched[0].components.default).toBe(DashboardsList);
    expect(route.meta.root).toBe(true);
  });

  describe('dashboard-detail route', () => {
    it.each([
      ['a numeric custom-dashboard ID', '/3', '3'],
      ['a system-dashboard slug', '/merge_requests', 'merge_requests'],
    ])('matches %s', (_, path, slug) => {
      const route = router.resolve(path);

      expect(route.name).toBe('dashboard-detail');
      expect(route.params.slug).toBe(slug);
      expect(route.matched[0].components.default).toBe(DashboardView);
    });

    it('returns the breadcrumb name from breadcrumbState', () => {
      const route = router.resolve('/merge_requests');

      expect(route.meta.getName()).toBe(breadcrumbState.name);
    });
  });

  it('redirects unknown routes to the root list route', async () => {
    await router.push('/3/unknown/path');

    expect(router.currentRoute.name).toBe('root');
  });
});
