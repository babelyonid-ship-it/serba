import createRouter from 'ee/analytics/analytics_dashboards/router';
import DashboardsList from 'ee/analytics/analytics_dashboards/components/dashboards_list.vue';
import AnalyticsDashboard from 'ee/analytics/analytics_dashboards/components/analytics_dashboard.vue';

describe('Dashboards list router', () => {
  const base = '/dashboard';
  const breadcrumbState = {
    updateName: jest.fn(),
    name: '',
  };

  let router = null;
  afterEach(() => {
    router = null;
    breadcrumbState.name = '';
  });

  it('returns a router object', () => {
    router = createRouter(base, breadcrumbState);

    expect(router.options.history.base).toBe(base);
  });

  describe('router', () => {
    beforeEach(() => {
      router = createRouter(base, breadcrumbState);
    });

    it.each`
      path                   | component             | name
      ${'/'}                 | ${DashboardsList}     | ${'Analytics dashboards'}
      ${'/test-dashboard-1'} | ${AnalyticsDashboard} | ${'Test dashboard 1'}
      ${'/test-dashboard-2'} | ${AnalyticsDashboard} | ${'Test dashboard 2'}
    `('sets component as $component.name for path "$path"', async ({ path, component, name }) => {
      breadcrumbState.name = name;

      await router.push(path);

      const [root] = router.currentRoute.matched;

      expect(router.currentRoute.meta.getName()).toBe(name);
      expect(root.components.default).toBe(component);
    });

    it('sets the root meta attribute to true for the root route', async () => {
      await router.push('/');

      expect(router.currentRoute.meta.root).toBe(true);
    });

    it('redirects the legacy AI impact dashboard route', async () => {
      await router.push('/ai_impact');
      expect(router.currentRoute.path).toBe('/duo_and_sdlc_trends');
    });
  });
});
