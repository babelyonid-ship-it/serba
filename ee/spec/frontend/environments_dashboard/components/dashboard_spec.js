import { GlButton, GlEmptyState, GlModal, GlSprintf, GlLink, GlPagination } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
// eslint-disable-next-line no-restricted-imports
import Vuex from 'vuex';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import component from 'ee/environments_dashboard/components/dashboard/dashboard.vue';
import Environment from 'ee/environments_dashboard/components/dashboard/environment.vue';
import ProjectHeader from 'ee/environments_dashboard/components/dashboard/project_header.vue';
import { getStoreConfig } from 'ee/vue_shared/dashboards/store/index';
import state from 'ee/vue_shared/dashboards/store/state';
import { trimText } from 'helpers/text_helper';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import IndexLayout from '~/vue_shared/components/index_layout.vue';
import BaseLayout from '~/vue_shared/components/base_layout.vue';
import ProjectSelector from '~/vue_shared/components/project_selector/project_selector.vue';

import environment from './mock_environment.json';

Vue.use(Vuex);

describe('dashboard', () => {
  let actionSpies;
  let wrapper;
  let propsData;
  let store;

  beforeEach(() => {
    actionSpies = {
      addProjectsToDashboard: jest.fn(),
      clearSearchResults: jest.fn(),
      setSearchQuery: jest.fn(),
      fetchSearchResults: jest.fn(),
      removeProject: jest.fn(),
      toggleSelectedProject: jest.fn(),
      fetchNextPage: jest.fn(),
      fetchProjects: jest.fn(),
    };

    const { actions, ...storeConfig } = getStoreConfig();
    store = new Vuex.Store({
      ...storeConfig,
      actions: {
        ...actions,
        ...actionSpies,
      },
    });

    propsData = {
      addPath: 'mock-addPath',
      listPath: 'mock-listPath',
      emptyDashboardSvgPath: '/assets/illustrations/empty-state/empty-radar-md.svg',
      emptyDashboardHelpPath: '/help/user/operations_dashboard/index.html',
      environmentsDashboardHelpPath: '/help/user/operations_dashboard/index.html',
    };

    wrapper = shallowMountExtended(component, {
      propsData,
      store,
      stubs: {
        GlSprintf,
        PageHeading,
        IndexLayout,
        BaseLayout,
      },
    });
  });

  afterEach(() => {
    store.replaceState(state());
  });

  const findPagination = () => wrapper.findComponent(GlPagination);
  const findDashboardTitle = () => wrapper.findByTestId('page-heading');
  const findPageLimitsMessage = () => wrapper.findByTestId('page-heading-description');

  describe('empty state', () => {
    it('renders the empty state component', () => {
      expect(wrapper.findComponent(GlEmptyState).exists()).toBe(true);
    });

    it('renders the title for screen readers only', () => {
      expect(wrapper.findComponent(IndexLayout).props('pageHeadingSrOnly')).toBe(true);
    });

    it('does not render the description', () => {
      expect(findPageLimitsMessage().exists()).toBe(false);
    });

    it('does not render pagination', () => {
      expect(findPagination().exists()).toBe(false);
    });
  });

  describe('wrapped components', () => {
    beforeEach(() => {
      store.state.projects = [
        {
          id: 0,
          name: 'test',
          namespace: { name: 'test', id: 0 },
          environments: [{ ...environment, id: 0 }, environment],
        },
        { id: 1, name: 'test', namespace: { name: 'test', id: 0 }, environments: [environment] },
      ];
    });

    it('renders the dashboard title', () => {
      expect(findDashboardTitle().text()).toBe('Environments Dashboard');
    });

    it('shows the heading', () => {
      expect(wrapper.findComponent(IndexLayout).props('pageHeadingSrOnly')).toBe(false);
    });

    describe('page limits information message', () => {
      let message;

      beforeEach(() => {
        message = findPageLimitsMessage();
      });

      it('renders the message', () => {
        expect(trimText(message.text())).toBe(
          'This dashboard displays 3 environments per project, and is linked to the Operations Dashboard. When you add or remove a project from one dashboard, GitLab adds or removes the project from the other. More information',
        );
      });

      it('includes the correct documentation link in the message', () => {
        const helpLink = message.findComponent(GlLink);

        expect(helpLink.text()).toBe('More information');
        expect(helpLink.attributes('href')).toBe(propsData.environmentsDashboardHelpPath);
      });
    });

    describe('add projects button', () => {
      let button;

      beforeEach(() => {
        button = wrapper.findComponent(GlButton);
      });

      it('is labelled correctly', () => {
        expect(button.text()).toBe('Add projects');
      });
    });

    describe('project header', () => {
      it('renders one project header per project', () => {
        const headers = wrapper.findAllComponents(ProjectHeader);
        expect(headers).toHaveLength(2);
      });

      it('removes a project if it emits `remove`', () => {
        const header = wrapper.findComponent(ProjectHeader);
        header.vm.$emit('remove');
        expect(actionSpies.removeProject).toHaveBeenCalled();
      });
    });

    describe('environment component', () => {
      it('renders one environment component per environment', () => {
        const environments = wrapper.findAllComponents(Environment);
        expect(environments).toHaveLength(3);
      });
    });

    describe('project selector modal', () => {
      beforeEach(async () => {
        wrapper.findComponent(GlButton).trigger('click');
        await nextTick();
      });

      it('fires the add projects action on ok', () => {
        wrapper.findComponent(GlModal).vm.$emit('ok');
        expect(actionSpies.addProjectsToDashboard).toHaveBeenCalled();
      });

      describe('when the modal is hidden', () => {
        beforeEach(() => {
          wrapper.findComponent(GlModal).vm.$emit('hidden');
        });

        it('fires the clear search action', () => {
          expect(actionSpies.clearSearchResults).toHaveBeenCalled();
        });
      });

      describe('when searching', () => {
        beforeEach(() => {
          wrapper.findComponent(ProjectSelector).vm.$emit('searched', 'test');
        });

        it('sets the search query', () => {
          expect(actionSpies.setSearchQuery).toHaveBeenCalledWith(expect.any(Object), 'test');
        });

        it('fetches query results', () => {
          expect(actionSpies.fetchSearchResults).toHaveBeenCalled();
        });
      });

      describe('when a project is clicked', () => {
        beforeEach(() => {
          wrapper
            .findComponent(ProjectSelector)
            .vm.$emit('project-clicked', { name: 'test', id: 1 });
        });

        it('toggles the project', () => {
          expect(actionSpies.toggleSelectedProject).toHaveBeenCalledWith(expect.any(Object), {
            name: 'test',
            id: 1,
          });
        });
      });

      describe('when bottom is reached', () => {
        beforeEach(() => {
          wrapper.findComponent(ProjectSelector).vm.$emit('bottom-reached');
        });

        it('fetches the next page', () => {
          expect(actionSpies.fetchNextPage).toHaveBeenCalled();
        });
      });

      it('passes the total results to the project selector', async () => {
        store.state.pageInfo = { totalResults: 100 };

        await nextTick();
        expect(wrapper.findComponent(ProjectSelector).props('totalResults')).toBe(100);
      });
    });

    describe('pagination', () => {
      const testPagination = async ({ totalPages }) => {
        store.state.projectsPage.pageInfo.totalPages = totalPages;
        const shouldRenderPagination = totalPages > 1;

        await nextTick();
        expect(findPagination().exists()).toBe(shouldRenderPagination);
      };

      it('does not render the pagination component if there is only one page', () =>
        testPagination({ totalPages: 1 }));

      it('renders the pagination component if there are multiple pages', () =>
        testPagination({ totalPages: 2 }));
    });
  });
});
