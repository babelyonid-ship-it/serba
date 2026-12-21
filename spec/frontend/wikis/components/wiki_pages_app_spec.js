import { GlButton } from '@gitlab/ui';
import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective } from 'helpers/vue_mock_directive';
import { stubComponent } from 'helpers/stub_component';
import WikiPagesApp from '~/wikis/components/wiki_pages_app.vue';
import WikiMoreDropdown from '~/wikis/components/wiki_more_dropdown.vue';
import WikiPagesList from '~/wikis/components/wiki_pages_list.vue';
import PanelActionsPortal from '~/vue_shared/components/panel_actions_portal.vue';
import setWindowLocation from 'helpers/set_window_location_helper';
import { updateHistory } from '~/lib/utils/url_utility';

jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  updateHistory: jest.fn(),
}));

describe('WikiPagesApp', () => {
  let wrapper;

  const createComponent = ({ canCreate = true, sortDirection = 'asc' } = {}) => {
    wrapper = shallowMountExtended(WikiPagesApp, {
      provide: {
        canCreate,
        newPageUrl: '/group/project/-/wikis/new-page?view=create',
        sortDirection,
      },
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
      stubs: {
        WikiPagesList: stubComponent(WikiPagesList, {
          template: '<div><slot name="filters"></slot></div>',
        }),
        PanelActionsPortal: { template: '<div><slot></slot></div>' },
      },
    });
  };

  const findSortButton = () => wrapper.findComponentByTestId('wiki-pages-sort-button');
  const findNewPageButton = () => wrapper.findByTestId('wiki-new-page-button');
  const findPanelActions = () => wrapper.findComponent(PanelActionsPortal);
  const findList = () => wrapper.findComponent(WikiPagesList);
  const findSortStatus = () => wrapper.findByTestId('wiki-pages-sort-status');

  describe('default', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the sort button in the list filters', () => {
      expect(findList().findComponent(GlButton).props('icon')).toBe('sort-lowest');
    });

    it('renders the sort button for the ascending order', () => {
      expect(findSortButton().props()).toMatchObject({ icon: 'sort-lowest', category: 'tertiary' });
      expect(findSortButton().attributes()).toMatchObject({
        title: 'Sort direction: Ascending',
        'aria-label': 'Sort direction: Ascending',
      });
      expect(findSortButton().attributes('href')).toBeUndefined();
    });

    describe('when the sort button is clicked', () => {
      beforeEach(async () => {
        findSortButton().vm.$emit('click');
        await nextTick();
      });

      it('sorts the list in descending order without reloading the page', () => {
        expect(findList().props('sortDirection')).toBe('desc');
        expect(findSortButton().props('icon')).toBe('sort-highest');
      });

      it('adds a history entry with the new sort direction', () => {
        expect(updateHistory).toHaveBeenCalledWith({
          url: expect.stringContaining('direction=desc'),
          title: document.title,
        });
      });

      it('announces the new sort order', () => {
        expect(findSortStatus().attributes('role')).toBe('status');
        expect(findSortStatus().text()).toBe('Pages sorted in descending order');
      });
    });

    describe('when the browser goes back to another sort direction', () => {
      beforeEach(async () => {
        setWindowLocation('?direction=desc');
        window.dispatchEvent(new PopStateEvent('popstate'));
        await nextTick();
      });

      it('sorts the list in the direction of the URL', () => {
        expect(findList().props('sortDirection')).toBe('desc');
        expect(findSortButton().props('icon')).toBe('sort-highest');
      });

      it('keeps the New page back URL in the same order', () => {
        const url = new URL(findNewPageButton().attributes('href'), 'http://test.host');

        expect(url.searchParams.get('back_url')).toBe(window.location.href);
      });
    });

    it('renders the New page button in the panel actions', () => {
      const button = findPanelActions().findComponent(GlButton);

      expect(button.text()).toBe('New page');
      expect(button.props()).toMatchObject({ variant: 'confirm', size: 'small' });
      const url = new URL(button.attributes('href'), 'http://test.host');

      expect(url.pathname).toBe('/group/project/-/wikis/new-page');
      expect(url.searchParams.get('view')).toBe('create');
      expect(url.searchParams.get('back_url')).toBe(window.location.href);
    });

    it('renders the more actions dropdown in the panel actions', () => {
      expect(findPanelActions().findComponent(WikiMoreDropdown).exists()).toBe(true);
    });

    it('renders the pages list', () => {
      expect(findList().props()).toEqual({
        heading: 'Wiki pages',
        filter: 'PAGES',
        sortDirection: 'asc',
        cardTitle: '',
        cardIcon: null,
        errorMessage: '',
        listClass: '',
      });
    });
  });

  describe('when sorted in descending order', () => {
    beforeEach(() => {
      createComponent({ sortDirection: 'desc' });
    });

    it('renders the sort button for the descending order', () => {
      expect(findSortButton().props('icon')).toBe('sort-highest');
      expect(findSortButton().attributes('title')).toBe('Sort direction: Descending');
    });

    describe('when the sort button is clicked', () => {
      beforeEach(async () => {
        findSortButton().vm.$emit('click');
        await nextTick();
      });

      it('sorts in ascending order', () => {
        expect(findList().props('sortDirection')).toBe('asc');
        expect(updateHistory).toHaveBeenCalledWith({
          url: expect.stringContaining('direction=asc'),
          title: document.title,
        });
        expect(findSortStatus().text()).toBe('Pages sorted in ascending order');
      });
    });

    it('passes the sort direction to the list', () => {
      expect(findList().props('sortDirection')).toBe('desc');
    });
  });

  describe('when the user cannot create pages', () => {
    beforeEach(() => {
      createComponent({ canCreate: false });
    });

    it('does not render the New page button', () => {
      expect(findNewPageButton().exists()).toBe(false);
    });
  });
});
