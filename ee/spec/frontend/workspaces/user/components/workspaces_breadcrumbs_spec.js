import { shallowMount } from '@vue/test-utils';
import VueRouter from 'vue-router';
import Vue from 'vue';
import { GlBreadcrumb } from '@gitlab/ui';
import WorkspacesBreadcrumbs from 'ee/workspaces/user/components/workspaces_breadcrumbs.vue';
import createRouter from 'ee/workspaces/user/router';

describe('workspaces/user/components/workspaces_breadcrumbs', () => {
  const base = '/-/remote_development/workspaces';

  const rootBreadcrumb = {
    text: 'Workspaces',
    to: 'index',
  };

  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;
  let router;

  Vue.use(VueRouter);

  const findBreadcrumbs = () => wrapper.findComponent(GlBreadcrumb);

  const createWrapper = (props = { staticBreadcrumbs: [] }) => {
    // noinspection JSCheckFunctionSignatures - TODO: Address in https://gitlab.com/gitlab-org/gitlab/-/issues/437600
    router = createRouter(base);

    // noinspection JSValidateTypes - TODO: Address in https://gitlab.com/gitlab-org/gitlab/-/issues/437600
    wrapper = shallowMount(WorkspacesBreadcrumbs, { router, propsData: props });
  };

  describe('when mounted', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('should render only the root breadcrumb on the root route', async () => {
      await router.push('/');

      expect(findBreadcrumbs().props('items')).toStrictEqual([rootBreadcrumb]);
    });

    it('should render only the root breadcrumb without sub routes', async () => {
      await router.push('/');

      expect(findBreadcrumbs().props('items')).toStrictEqual([rootBreadcrumb]);
    });

    it('should render the root and dashboard new workspace', async () => {
      await router.push('new');

      expect(findBreadcrumbs().props('items')).toStrictEqual([
        rootBreadcrumb,
        {
          text: 'Create a new workspace',
          to: 'new',
        },
      ]);
    });

    it('should disable auto-resize behavior', () => {
      expect(findBreadcrumbs().props('autoResize')).toEqual(false);
    });

    it('should render static breadcrumbs', () => {
      const staticBreadcrumb = { text: 'Static', href: '/static' };

      createWrapper({
        staticBreadcrumbs: [staticBreadcrumb],
      });

      expect(findBreadcrumbs().props('items')).toStrictEqual([staticBreadcrumb, rootBreadcrumb]);
    });
  });
});
