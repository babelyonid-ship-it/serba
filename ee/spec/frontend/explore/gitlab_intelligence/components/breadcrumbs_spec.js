import { GlBreadcrumb } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import Vue, { nextTick } from 'vue';
import VueRouter from 'vue-router';
import GitlabIntelligenceBreadcrumbs from 'ee/explore/gitlab_intelligence/components/breadcrumbs.vue';
import { createRouter } from 'ee/explore/gitlab_intelligence/host';
import { observable } from '~/lib/utils/observable';

Vue.use(VueRouter);

describe('GitlabIntelligenceBreadcrumbs', () => {
  let wrapper;

  const mockStaticBreadcrumb = { text: 'Explore', href: '/explore' };

  const createComponent = async (path, router = createRouter('/explore/gitlab-intelligence')) => {
    await router.push(path).catch(() => {});

    wrapper = shallowMount(GitlabIntelligenceBreadcrumbs, {
      router,
      propsData: { allStaticBreadcrumbs: [mockStaticBreadcrumb] },
    });
  };

  const findItems = () => wrapper.findComponent(GlBreadcrumb).props('items');

  it('starts every page with the static breadcrumbs and GitLab Intelligence', async () => {
    await createComponent('/');

    expect(findItems()).toEqual([
      mockStaticBreadcrumb,
      { text: 'GitLab Intelligence', to: { path: '/' } },
    ]);
  });

  it('links a page by its name and params', async () => {
    await createComponent('/dashboards/7/edit');

    expect(findItems()).toEqual([
      mockStaticBreadcrumb,
      { text: 'GitLab Intelligence', to: { path: '/' } },
      { text: 'Edit dashboard', to: { name: 'edit-dashboard', params: { id: '7' } } },
    ]);
  });

  describe('when a route names its breadcrumb once its page has loaded', () => {
    const PageStub = { render: () => null };
    const page = observable('gitlab-intelligence-breadcrumbs-spec-page', { name: '' });

    const createRouterWithNamedPage = () =>
      new VueRouter({
        mode: 'abstract',
        routes: [
          {
            name: 'item',
            path: '/items/:id',
            component: PageStub,
            meta: { text: () => page.name },
          },
        ],
      });

    beforeEach(async () => {
      page.name = '';
      await createComponent('/items/7', createRouterWithNamedPage());
    });

    it('leaves the breadcrumb out until the name is known', () => {
      expect(findItems()).toEqual([mockStaticBreadcrumb]);
    });

    it('shows the name once the page writes it', async () => {
      page.name = 'Team delivery';
      await nextTick();

      expect(findItems()).toEqual([
        mockStaticBreadcrumb,
        { text: 'Team delivery', to: { name: 'item', params: { id: '7' } } },
      ]);
    });
  });
});
