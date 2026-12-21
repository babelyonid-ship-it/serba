import createRouter from '~/explore/analytics_dashboards/router';
import DashboardEdit from 'ee/explore/analytics_dashboards/pages/edit.vue';

describe('EE analytics dashboards router', () => {
  const basePath = '/explore/analytics_dashboards';
  const breadcrumbState = { name: 'Some dashboard', slug: '3' };

  let router;

  const getRouteNames = () => router.options.routes.map(({ name }) => name);

  describe('dashboard-edit route', () => {
    describe('when the customDashboardStorage feature flag is enabled', () => {
      beforeEach(() => {
        gon.features = { customDashboardStorage: true };
        router = createRouter(basePath, breadcrumbState);
      });

      describe('when the router is constructed', () => {
        it('is registered', () => {
          expect(getRouteNames()).toContain('dashboard-edit');
        });
      });

      it('matches a custom dashboard ID', () => {
        const route = router.resolve('/3/edit');

        expect(route.name).toBe('dashboard-edit');
        expect(route.params.slug).toBe('3');
        expect(route.matched[0].components.default).toBe(DashboardEdit);
      });

      it('returns the breadcrumb name from breadcrumbState', () => {
        const route = router.resolve('/3/edit');

        expect(route.meta.getName()).toBe('Edit');
      });

      it('returns the parent breadcrumbs from breadcrumbState', () => {
        const route = router.resolve('/3/edit');

        expect(route.meta.getParents()).toEqual([{ text: 'Some dashboard', to: '/3' }]);
      });
    });

    describe('when the customDashboardStorage feature flag is disabled', () => {
      beforeEach(() => {
        gon.features = { customDashboardStorage: false };
        router = createRouter(basePath, breadcrumbState);
      });

      describe('when the router is constructed', () => {
        it('is not registered', () => {
          expect(getRouteNames()).not.toContain('dashboard-edit');
        });
      });

      it('redirects the edit path to the root list route', async () => {
        await router.push('/3/edit');

        expect(router.currentRoute.name).toBe('root');
      });
    });
  });
});
