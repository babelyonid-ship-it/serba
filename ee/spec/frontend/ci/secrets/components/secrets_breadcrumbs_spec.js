import { shallowMount } from '@vue/test-utils';
import VueRouter from 'vue-router';
import Vue from 'vue';
import { GlBreadcrumb } from '@gitlab/ui';
import SecretsBreadcrumbs from 'ee/ci/secrets/components/secrets_breadcrumbs.vue';
import createRouter from 'ee/ci/secrets/router';
import { INDEX_ROUTE_NAME, DETAILS_ROUTE_NAME } from 'ee/ci/secrets/constants';

describe('SecretsBreadcrumbs', () => {
  const rootBreadcrumb = {
    text: 'Secrets',
    to: { name: INDEX_ROUTE_NAME },
  };
  const secretDetailsBreadcrumb = {
    text: 'project_secret_1',
    to: { name: DETAILS_ROUTE_NAME },
  };

  let wrapper;
  let router;

  Vue.use(VueRouter);

  const defaultRoute = {
    params: { secretName: '' },
    meta: {
      isRoot: true,
      isDetails: true,
      getBreadcrumbText: jest.fn().mockReturnValue(''),
    },
  };

  const findBreadcrumbs = () => wrapper.findComponent(GlBreadcrumb);

  const createWrapper = ({ props = { staticBreadcrumbs: [] }, route = defaultRoute } = {}) => {
    router = createRouter('/-/secrets');

    wrapper = shallowMount(SecretsBreadcrumbs, {
      router,
      propsData: props,
      global: {
        mocks: {
          $route: route,
        },
      },
    });
  };

  describe('when on root route', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('should render only the root breadcrumb', () => {
      expect(findBreadcrumbs().props('items')).toStrictEqual([rootBreadcrumb]);
    });
  });

  describe.each`
    routeName             | route
    ${'New secret'}       | ${'/new'}
    ${'project_secret_1'} | ${'/project_secret_1/details'}
  `('when on $route', ({ routeName, route }) => {
    beforeEach(async () => {
      createWrapper({
        route: {
          name: 'new',
          path: '/new',
          params: { secretName: routeName },
          meta: {
            isRoot: true,
            isDetails: true,
            getBreadcrumbText: jest.fn().mockReturnValue(routeName),
          },
        },
      });
      await router.push(route);
    });

    it('should render the root and the route breadcrumbs', () => {
      expect(findBreadcrumbs().props('items')).toStrictEqual([
        rootBreadcrumb,
        expect.objectContaining({
          text: routeName,
        }),
      ]);
    });
  });

  describe.each`
    routeName | route
    ${'Edit'} | ${'/project_secret_1/edit'}
  `('when on $route', ({ routeName, route }) => {
    beforeEach(async () => {
      createWrapper({
        route: {
          name: 'edit',
          path: route,
          params: { secretName: 'project_secret_1' },
          meta: {
            isRoot: false,
            isDetails: false,
            getBreadcrumbText: jest.fn().mockReturnValue(routeName),
          },
        },
      });

      await router.push(route);
    });

    it('should render the root, secret details, and route breadcrumbs', () => {
      expect(findBreadcrumbs().props('items')).toStrictEqual([
        rootBreadcrumb,
        secretDetailsBreadcrumb,
        {
          text: routeName,
          to: undefined,
        },
      ]);
    });
  });

  it('should disable auto-resize behavior', () => {
    createWrapper();
    expect(findBreadcrumbs().props('autoResize')).toEqual(false);
  });

  it('should include static breadcrumbs before dynamic breadcrumbs', () => {
    const staticBreadcrumbs = [
      { text: 'Static 1', href: '/static1' },
      { text: 'Static 2', href: '/static2' },
    ];

    createWrapper({ props: { staticBreadcrumbs } });

    expect(findBreadcrumbs().props('items')).toStrictEqual([...staticBreadcrumbs, rootBreadcrumb]);
  });
});
