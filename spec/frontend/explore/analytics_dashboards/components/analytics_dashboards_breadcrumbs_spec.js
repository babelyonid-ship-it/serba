import { shallowMount } from '@vue/test-utils';
import VueRouter from 'vue-router';
import Vue, { defineComponent } from 'vue';
import { GlBreadcrumb } from '@gitlab/ui';
import AnalyticsDashboardsBreadcrumbs from '~/explore/analytics_dashboards/components/analytics_dashboards_breadcrumbs.vue';

Vue.use(VueRouter);

describe('AnalyticsDashboardsBreadcrumbs', () => {
  const MockComponent = defineComponent({
    name: 'MockComponent',
    template: '<div>Mock</div>',
  });

  const breadcrumbState = {
    name: '',
    slug: '',
  };

  const rootBreadcrumb = {
    text: 'Analytics dashboards',
    to: '/',
  };

  const mockRouter = {
    mode: 'history',
    base: '/dashboard',
    routes: [
      {
        name: 'root',
        path: rootBreadcrumb.to,
        component: MockComponent,
        meta: {
          getName: () => rootBreadcrumb.text,
          root: true,
        },
      },
      {
        name: 'dashboard-detail',
        path: '/:slug',
        component: MockComponent,
        meta: {
          getName: () => breadcrumbState.name,
        },
      },
      {
        name: 'dashboard-edit',
        path: '/:slug/edit',
        component: MockComponent,
        meta: {
          getName: () => 'Edit',
          getParents: () => [{ text: breadcrumbState.name, to: `/${breadcrumbState.slug}` }],
        },
      },
    ],
  };

  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;
  let router;

  const mockRoute = {
    meta: {
      getName: jest.fn(),
      getParents: jest.fn(() => []),
    },
  };

  const createWrapper = ({ mocks = {} } = {}) => {
    router = new VueRouter(mockRouter);

    wrapper = shallowMount(AnalyticsDashboardsBreadcrumbs, {
      router,
      propsData: { staticBreadcrumbs: [] },
      global: {
        mocks: {
          $route: mockRoute,
          ...mocks,
        },
      },
    });
  };

  const findBreadcrumbs = () => wrapper.findComponent(GlBreadcrumb);

  describe('when mounted', () => {
    afterEach(() => {
      breadcrumbState.name = '';
      breadcrumbState.slug = '';
    });

    beforeEach(() => {
      createWrapper();
    });

    describe('when on the root route', () => {
      beforeEach(async () => {
        await router.push('/');
      });

      it('should render only the root breadcrumb', () => {
        expect(findBreadcrumbs().props('items')).toStrictEqual([rootBreadcrumb]);
      });
    });

    describe('when the dashboard is unknown', () => {
      beforeEach(async () => {
        await router.push('/');
      });

      it('should render only the root breadcrumb', () => {
        expect(findBreadcrumbs().props('items')).toStrictEqual([rootBreadcrumb]);
      });
    });

    describe('when on a dashboard', () => {
      beforeEach(async () => {
        createWrapper({
          mocks: {
            $route: {
              meta: {
                getName: jest.fn().mockReturnValue('Test dashboard 1'),
              },
              name: 'dashboards',
            },
          },
        });
        breadcrumbState.name = 'Test dashboard 1';

        await router.push('/test-dashboard-1');
      });

      it('should render the root and dashboard breadcrumbs', () => {
        expect(findBreadcrumbs().props('items')).toStrictEqual([
          rootBreadcrumb,
          {
            text: 'Test dashboard 1',
            to: undefined,
          },
        ]);
      });
    });

    it('should render the current breadcrumb with any intermediary breadcrumbs', async () => {
      const parents = [{ text: 'Test dashboard', to: '/123' }];

      createWrapper({
        mocks: {
          $route: {
            meta: {
              getName: () => 'Edit',
              getParents: () => parents,
            },
            name: 'dashboard-edit',
          },
        },
      });
      breadcrumbState.name = 'Test dashboard';
      breadcrumbState.slug = '123';

      await router.push('/test-dashboard-1/edit');

      expect(findBreadcrumbs().props('items')).toStrictEqual([
        rootBreadcrumb,
        ...parents,
        {
          text: 'Edit',
          to: undefined,
        },
      ]);
    });

    it('should disable auto-resize behavior', () => {
      expect(findBreadcrumbs().props('autoResize')).toEqual(false);
    });
  });
});
