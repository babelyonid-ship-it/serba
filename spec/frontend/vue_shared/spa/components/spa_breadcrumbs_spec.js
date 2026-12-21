import Vue from 'vue';
import VueRouter from 'vue-router';
import { GlBreadcrumb } from '@gitlab/ui';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SpaBreadcrumbs from '~/vue_shared/spa/components/spa_breadcrumbs.vue';
import SpaRouterView from '~/vue_shared/spa/components/router_view.vue';

Vue.use(VueRouter);

describe('SpaBreadcrumbs', () => {
  let wrapper;

  const defaultStaticBreadcrumbs = [
    { text: 'Home', href: '/' },
    { text: 'Projects', href: '/projects' },
  ];

  const findGlBreadcrumb = () => wrapper.findComponent(GlBreadcrumb);

  const createWrapper = (props = {}, routeData = {}) => {
    const defaultProps = {
      allStaticBreadcrumbs: defaultStaticBreadcrumbs,
    };

    const defaultRoute = {
      params: {},
      matched: [],
    };

    wrapper = shallowMountExtended(SpaBreadcrumbs, {
      propsData: { ...defaultProps, ...props },
      mocks: {
        $route: { ...defaultRoute, ...routeData },
      },
      stubs: {
        GlBreadcrumb: true,
      },
    });
  };

  describe('when only static breadcrumbs are provided', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('renders GlBreadcrumb component', () => {
      expect(findGlBreadcrumb().exists()).toBe(true);
    });

    it('passes static breadcrumbs to GlBreadcrumb', () => {
      expect(findGlBreadcrumb().props('items')).toMatchObject(defaultStaticBreadcrumbs);
    });

    it('sets auto-resize to false', () => {
      expect(findGlBreadcrumb().props('autoResize')).toBe(false);
    });
  });

  describe('when route has matched routes with meta', () => {
    beforeEach(() => {
      createWrapper(
        {},
        {
          matched: [
            {
              name: 'projects',
              path: '/projects',
              meta: { text: 'All Projects' },
            },
            {
              name: 'project-detail',
              path: '/projects/:id',
              meta: { text: 'Project Details' },
            },
          ],
        },
      );
    });

    it('includes route breadcrumbs with meta text', () => {
      const expectedCrumbs = [
        ...defaultStaticBreadcrumbs,
        { text: 'All Projects', to: { name: 'projects' } },
        { text: 'Project Details', to: { name: 'project-detail' } },
      ];

      expect(findGlBreadcrumb().props('items')).toEqual(expectedCrumbs);
    });
  });

  describe('with matched routes without meta text', () => {
    describe('when meta useId is true and the route has an id param', () => {
      beforeEach(() => {
        createWrapper(
          {},
          {
            params: { id: '123' },
            matched: [
              {
                path: '/projects/:id',
                meta: {
                  useId: true,
                  defaultRoute: 'project-detail',
                },
              },
            ],
          },
        );
      });

      it('uses route param id as breadcrumb text', () => {
        const expectedCrumbs = [
          ...defaultStaticBreadcrumbs,
          { text: '123', to: { name: 'project-detail' } },
        ];

        expect(findGlBreadcrumb().props('items')).toEqual(expectedCrumbs);
      });
    });

    describe('when meta useId is true and the route has a reference param', () => {
      beforeEach(() => {
        createWrapper(
          {},
          {
            params: { reference: 'my-reference' },
            matched: [
              {
                path: '/projects/:reference',
                meta: {
                  useId: true,
                  defaultRoute: 'project-detail',
                },
              },
            ],
          },
        );
      });

      it('uses route param reference as breadcrumb text', () => {
        const expectedCrumbs = [
          ...defaultStaticBreadcrumbs,
          {
            text: 'my-reference',
            to: { name: 'project-detail' },
          },
        ];

        expect(findGlBreadcrumb().props('items')).toEqual(expectedCrumbs);
      });
    });
  });

  describe('when route has mixed matched routes', () => {
    beforeEach(() => {
      createWrapper(
        {},
        {
          params: { id: '456' },
          matched: [
            {
              path: '/projects',
              meta: {
                text: 'All Projects',
              },
            },
            {
              path: '/projects/:id',
              meta: {
                useId: true,
                defaultRoute: 'project-detail',
              },
            },
            {
              path: '/projects/:id/project-issues',
              name: 'project-issues',
              meta: { text: 'Issues' },
            },
          ],
        },
      );
    });

    it('combines static, unnamed path, defaultRoute, and named breadcrumbs correctly', () => {
      const expectedCrumbs = [
        ...defaultStaticBreadcrumbs,
        { text: 'All Projects', to: { path: '/projects' } },
        { text: '456', to: { name: 'project-detail' } },
        { text: 'Issues', to: { name: 'project-issues' } },
      ];

      expect(findGlBreadcrumb().props('items')).toEqual(expectedCrumbs);
    });
  });

  describe('when route has empty matched array', () => {
    beforeEach(() => {
      createWrapper({}, { matched: [] });
    });

    it('only shows static breadcrumbs', () => {
      expect(findGlBreadcrumb().props('items')).toEqual(defaultStaticBreadcrumbs);
    });
  });

  describe('when route has matched routes with empty meta', () => {
    beforeEach(() => {
      createWrapper(
        {},
        {
          params: {},
          matched: [
            {
              name: 'projects',
              path: '/projects',
              meta: {},
            },
          ],
        },
      );
    });

    it('filters out routes with empty meta and no id param', () => {
      expect(findGlBreadcrumb().props('items')).toEqual(defaultStaticBreadcrumbs);
    });
  });

  describe('when mounted with a real VueRouter', () => {
    beforeEach(async () => {
      const EmptyComponent = { render: (h) => h('div') };
      const router = new VueRouter({
        mode: 'history',
        routes: [
          {
            path: '/items',
            component: SpaRouterView,
            meta: {
              text: 'Items',
              defaultRoute: 'items-list',
            },
            children: [
              {
                name: 'items-list',
                path: '',
                component: EmptyComponent,
              },
              {
                path: ':id(\\d+)',
                component: SpaRouterView,
                meta: {
                  useId: true,
                  defaultRoute: 'item-detail',
                },
                children: [
                  {
                    name: 'item-detail',
                    path: '',
                    component: EmptyComponent,
                  },
                  {
                    name: 'item-edit',
                    path: 'edit',
                    component: EmptyComponent,
                    meta: {
                      text: 'Edit',
                    },
                  },
                ],
              },
            ],
          },
        ],
      });

      await router.push('/items/42/edit');

      wrapper = mountExtended(SpaBreadcrumbs, {
        router,
        propsData: {
          allStaticBreadcrumbs: defaultStaticBreadcrumbs,
        },
      });
    });

    it('resolves every nested crumb href to a real URL instead of a path pattern', () => {
      const links = wrapper.findAllByRole('link').wrappers;

      expect(links.map((link) => link.text())).toEqual(['Home', 'Projects', 'Items', '42', 'Edit']);
      expect(links.map((link) => link.attributes('href'))).toEqual([
        '/',
        '/projects',
        '/items',
        '/items/42',
        '/items/42/edit',
      ]);
    });
  });
});
