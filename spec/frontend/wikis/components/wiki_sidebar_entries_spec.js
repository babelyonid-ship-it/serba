import { nextTick } from 'vue';
import { createWrapper } from '@vue/test-utils';
import { GlAnimatedSortIcon, GlButton, GlSkeletonLoader, GlSearchBoxByType } from '@gitlab/ui';
import MockAdapter from 'axios-mock-adapter';
import { HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import axios from '~/lib/utils/axios_utils';
import waitForPromises from 'helpers/wait_for_promises';
import { useLocalStorageSpy } from 'helpers/local_storage_helper';
import setWindowLocation from 'helpers/set_window_location_helper';
import { renderGFM } from '~/behaviors/markdown/render_gfm';
import { destroyImageLightbox } from '~/behaviors/markdown/render_image_lightbox';
import WikiSidebarEntries from '~/wikis/components/wiki_sidebar_entries.vue';
import WikiSidebarEntry from '~/wikis/components/wiki_sidebar_entry.vue';
import LocalStorageSync from '~/vue_shared/components/local_storage_sync.vue';

jest.mock('~/behaviors/markdown/render_gfm');
jest.mock('~/behaviors/markdown/render_image_lightbox');

const MOCK_SIDEBAR_PAGES_API = 'sidebar/pages/api';
const MOCK_VIEW_ALL_PAGES_PATH = 'view/all/pages';

const MOCK_ENTRIES = [
  { title: '_sidebar', slug: '_sidebar', path: 'path/to/_sidebar' },
  { title: 'Page 1', slug: 'page-1', path: 'path/to/page-1' },
  { title: 'Page 2', slug: 'page-2', path: 'path/to/page-2' },
  { title: 'Page 2/3', slug: 'page-2/3', path: 'path/to/page-2/3' },
  { title: 'Page 3', slug: 'page-3', path: 'path/to/page-3' },
  { title: 'Page 4', slug: 'page-4', path: 'path/to/page-4' },
  { title: 'Page 5', slug: 'page-5', path: 'path/to/page-5' },
  { title: 'Page 6', slug: 'page-6', path: 'path/to/page-6' },
  { title: 'Page 7', slug: 'page-7', path: 'path/to/page-7' },
  { title: 'Page 8', slug: 'page-8', path: 'path/to/page-8' },
  { title: 'Page 9', slug: 'page-9', path: 'path/to/page-9' },
  { title: 'Page 10', slug: 'page-10', path: 'path/to/page-10' },
  { title: 'Page 11', slug: 'page-11', path: 'path/to/page-11' },
  { title: 'Page 12', slug: 'page-12', path: 'path/to/page-12' },
  { title: 'Page 13', slug: 'page-13', path: 'path/to/page-13' },
  { title: 'Page 14', slug: 'page-14', path: 'path/to/page-14' },
  { title: 'Page 15', slug: 'page-15', path: 'path/to/page-15' },
  { title: 'Page 16', slug: 'page-16', path: 'path/to/page-16' },
  { title: 'Page 17', slug: 'page-17', path: 'path/to/page-17' },
];

describe('wikis/components/wiki_sidebar_entry', () => {
  let wrapper;
  let mock;

  const findViewAllPagesButton = () => wrapper.findByTestId('view-all-pages-button');
  const findAllEntries = () => wrapper.findAllComponents(WikiSidebarEntry);
  const findAndMapEntriesToPages = () =>
    findAllEntries().wrappers.map((entry) => ({ ...entry.props('page') }));
  const findSearchBox = () => wrapper.findComponent(GlSearchBoxByType);
  const findSortButton = () => wrapper.findComponentByTestId('wiki-sidebar-sort-button');
  const findSortIcon = () => wrapper.findComponent(GlAnimatedSortIcon);
  const findLocalStorageSync = () => wrapper.findComponent(LocalStorageSync);
  const findEntrySlugs = () => findAllEntries().wrappers.map((entry) => entry.props('page').slug);

  function buildWrapper(props = {}, provide = {}) {
    wrapper = shallowMountExtended(WikiSidebarEntries, {
      propsData: {
        pagesListExpanded: false,
        ...props,
      },
      provide: {
        sidebarPagesApi: MOCK_SIDEBAR_PAGES_API,
        viewAllPagesPath: MOCK_VIEW_ALL_PAGES_PATH,
        canCreate: false,
        customSidebarContent: null,
        ...provide,
      },
      stubs: {
        GlAnimatedSortIcon,
        GlButton,
        GlSearchBoxByType,
        PanelSidebarPortal: { template: '<div><slot name="actions"></slot></div>' },
      },
    });
  }

  beforeEach(() => {
    mock = new MockAdapter(axios);
  });

  afterEach(() => {
    mock.restore();
  });

  describe('loading state', () => {
    beforeEach(() => {
      mock.onGet(MOCK_SIDEBAR_PAGES_API).reply(HTTP_STATUS_OK, MOCK_ENTRIES);
      buildWrapper();
    });

    it('shows skeleton loader while loading', () => {
      expect(wrapper.findComponent(GlSkeletonLoader).exists()).toBe(true);
    });

    it('hides the skeleton loader after loading is finished', async () => {
      await waitForPromises();

      expect(wrapper.findComponent(GlSkeletonLoader).exists()).toBe(false);
    });
  });

  describe('loading state with custom sidebar content', () => {
    beforeEach(() => {
      mock.onGet(MOCK_SIDEBAR_PAGES_API).reply(HTTP_STATUS_OK, MOCK_ENTRIES);
      buildWrapper({}, { customSidebarContent: '<p>Custom</p>' });
    });

    it('shows skeleton loader instead of the empty state while loading', async () => {
      await nextTick();

      expect(wrapper.findComponent(GlSkeletonLoader).exists()).toBe(true);
      expect(wrapper.text()).not.toContain('There are no pages in this wiki yet.');
    });
  });

  describe('when the page count is 0', () => {
    beforeEach(() => {
      mock.onGet(MOCK_SIDEBAR_PAGES_API).reply(HTTP_STATUS_OK, []);
      buildWrapper({ pagesListExpanded: true });

      return waitForPromises();
    });

    it('does not list any entries', () => {
      expect(wrapper.findAllComponents(WikiSidebarEntry)).toHaveLength(0);
    });

    it('displays text "There are no pages in this wiki yet"', () => {
      expect(wrapper.text()).toContain('There are no pages in this wiki yet.');
    });

    it('does not display + X more text', () => {
      expect(wrapper.text()).not.toMatch(/\+ \d+ more/);
    });

    it('does not have a "View all pages" button', () => {
      expect(findViewAllPagesButton().exists()).toBe(false);
    });

    it('does not have a sort button', () => {
      expect(findSortButton().exists()).toBe(false);
    });
  });

  describe('displaying a list of all pages', () => {
    beforeEach(() => {
      mock.onGet(MOCK_SIDEBAR_PAGES_API).reply(HTTP_STATUS_OK, MOCK_ENTRIES);
      buildWrapper();

      return waitForPromises();
    });

    it('lists all the root level entries except _sidebar', () => {
      expect(findAndMapEntriesToPages()).toEqual([
        { slug: 'page-1', path: 'path/to/page-1', title: 'Page 1', hasPage: true, children: [] },
        {
          slug: 'page-2',
          path: 'path/to/page-2',
          title: 'Page 2',
          hasPage: true,
          children: [
            {
              slug: 'page-2/3',
              path: 'path/to/page-2/3',
              title: 'Page 2/3',
              hasPage: true,
              children: [],
            },
          ],
        },
        { slug: 'page-3', path: 'path/to/page-3', title: 'Page 3', hasPage: true, children: [] },
        { slug: 'page-4', path: 'path/to/page-4', title: 'Page 4', hasPage: true, children: [] },
        { slug: 'page-5', path: 'path/to/page-5', title: 'Page 5', hasPage: true, children: [] },
        { slug: 'page-6', path: 'path/to/page-6', title: 'Page 6', hasPage: true, children: [] },
        { slug: 'page-7', path: 'path/to/page-7', title: 'Page 7', hasPage: true, children: [] },
        { slug: 'page-8', path: 'path/to/page-8', title: 'Page 8', hasPage: true, children: [] },
        { slug: 'page-9', path: 'path/to/page-9', title: 'Page 9', hasPage: true, children: [] },
        { slug: 'page-10', path: 'path/to/page-10', title: 'Page 10', hasPage: true, children: [] },
        { slug: 'page-11', path: 'path/to/page-11', title: 'Page 11', hasPage: true, children: [] },
        { slug: 'page-12', path: 'path/to/page-12', title: 'Page 12', hasPage: true, children: [] },
        { slug: 'page-13', path: 'path/to/page-13', title: 'Page 13', hasPage: true, children: [] },
        { slug: 'page-14', path: 'path/to/page-14', title: 'Page 14', hasPage: true, children: [] },
        { slug: 'page-15', path: 'path/to/page-15', title: 'Page 15', hasPage: true, children: [] },
        { slug: 'page-16', path: 'path/to/page-16', title: 'Page 16', hasPage: true, children: [] },
        { slug: 'page-17', path: 'path/to/page-17', title: 'Page 17', hasPage: true, children: [] },
      ]);
    });

    it('does not display + X more text', () => {
      expect(wrapper.text()).not.toMatch(/\+ \d+ more/);
    });

    it('tells the entries that the wiki has folders', () => {
      expect(findAllEntries().wrappers.every((entry) => entry.props('hasFolders'))).toBe(true);
    });

    it('has a "View all pages" button', () => {
      expect(findViewAllPagesButton().exists()).toBe(true);
      expect(findViewAllPagesButton().attributes('href')).toBe(MOCK_VIEW_ALL_PAGES_PATH);
    });
  });

  describe('when the wiki has no folders', () => {
    beforeEach(() => {
      mock.onGet(MOCK_SIDEBAR_PAGES_API).reply(HTTP_STATUS_OK, [
        { title: 'Page 1', slug: 'page-1', path: 'path/to/page-1' },
        { title: 'Page 2', slug: 'page-2', path: 'path/to/page-2' },
      ]);
      buildWrapper();

      return waitForPromises();
    });

    it('tells the entries that the wiki has no folders', () => {
      expect(findAllEntries().wrappers.some((entry) => entry.props('hasFolders'))).toBe(false);
    });
  });

  describe('when searching for pages', () => {
    beforeEach(async () => {
      mock.onGet(MOCK_SIDEBAR_PAGES_API).reply(HTTP_STATUS_OK, MOCK_ENTRIES);
      buildWrapper();

      await waitForPromises();

      findSearchBox().vm.$emit('input', 'Page 1');
    });

    it('lists all the filtered search results', () => {
      expect(findAndMapEntriesToPages()).toEqual([
        { slug: 'page-1', path: 'path/to/page-1', title: 'Page 1', hasPage: true, children: [] },
        { slug: 'page-10', path: 'path/to/page-10', title: 'Page 10', hasPage: true, children: [] },
        { slug: 'page-11', path: 'path/to/page-11', title: 'Page 11', hasPage: true, children: [] },
        { slug: 'page-12', path: 'path/to/page-12', title: 'Page 12', hasPage: true, children: [] },
        { slug: 'page-13', path: 'path/to/page-13', title: 'Page 13', hasPage: true, children: [] },
        { slug: 'page-14', path: 'path/to/page-14', title: 'Page 14', hasPage: true, children: [] },
        { slug: 'page-15', path: 'path/to/page-15', title: 'Page 15', hasPage: true, children: [] },
        { slug: 'page-16', path: 'path/to/page-16', title: 'Page 16', hasPage: true, children: [] },
        { slug: 'page-17', path: 'path/to/page-17', title: 'Page 17', hasPage: true, children: [] },
      ]);
    });

    it('keeps the folder space while the results have no folders', () => {
      expect(findAllEntries().wrappers.every((entry) => entry.props('hasFolders'))).toBe(true);
    });

    it('has a "View all pages" button', () => {
      expect(findViewAllPagesButton().exists()).toBe(true);
      expect(findViewAllPagesButton().attributes('href')).toBe(MOCK_VIEW_ALL_PAGES_PATH);
    });
  });

  describe('sorting', () => {
    beforeEach(async () => {
      mock.onGet(MOCK_SIDEBAR_PAGES_API).reply(HTTP_STATUS_OK, [
        { title: 'Page 2', slug: 'page-2', path: 'path/to/page-2' },
        { title: 'Page 10', slug: 'page-10', path: 'path/to/page-10' },
        { title: 'Page 1', slug: 'page-1', path: 'path/to/page-1' },
      ]);
      buildWrapper({ pagesListExpanded: true });

      await waitForPromises();
    });

    it('sorts the pages in ascending order by default', () => {
      expect(findEntrySlugs()).toEqual(['page-1', 'page-2', 'page-10']);
      expect(findSortIcon().props('isOn')).toBe(false);
      expect(findSortButton().attributes('aria-label')).toBe('Sort direction: Ascending');
    });

    describe('when the sort button is clicked', () => {
      beforeEach(async () => {
        findSortButton().vm.$emit('click');
        await nextTick();
      });

      it('sorts the pages in descending order', () => {
        expect(findEntrySlugs()).toEqual(['page-10', 'page-2', 'page-1']);
        expect(findSortIcon().props('isOn')).toBe(true);
        expect(findSortButton().attributes('aria-label')).toBe('Sort direction: Descending');
      });
    });

    describe('when searching', () => {
      beforeEach(async () => {
        findSortButton().vm.$emit('click');
        findSearchBox().vm.$emit('input', 'Page 1');
        await nextTick();
      });

      it('keeps the sort direction', () => {
        expect(findEntrySlugs()).toEqual(['page-10', 'page-1']);
      });
    });

    it('hides the sort button while the pages list is collapsed', async () => {
      await wrapper.setProps({ pagesListExpanded: false });

      expect(findSortButton().exists()).toBe(false);
    });

    it('persists the sort direction in local storage', async () => {
      expect(findLocalStorageSync().props()).toMatchObject({
        storageKey: 'wiki-sidebar-sort-direction',
        value: 'asc',
      });

      findLocalStorageSync().vm.$emit('input', 'desc');
      await nextTick();

      expect(findEntrySlugs()).toEqual(['page-10', 'page-2', 'page-1']);
    });
  });

  describe('when there is a custom sidebar', () => {
    const mockContent = '<a href="example.com">Foo</a>';
    const provide = { customSidebarContent: mockContent };

    beforeEach(() => {
      mock.onGet(MOCK_SIDEBAR_PAGES_API).reply(HTTP_STATUS_OK, MOCK_ENTRIES);
    });

    describe('when the pages list is not expanded', () => {
      beforeEach(() => {
        buildWrapper({}, provide);
      });

      it('hides the wiki pages list', () => {
        expect(wrapper.findComponentByTestId('pages-list-collapse').props('visible')).toBe(false);
      });

      it('displays the custom sidebar as rendered HTML', () => {
        expect(wrapper.html()).toContain(mockContent);
      });

      it('separates the pages list from the custom sidebar', () => {
        expect(wrapper.find('.wiki-sidebar-custom-content').classes()).toContain('gl-border-t');
      });
    });

    describe('rendering the custom sidebar', () => {
      const findCustomSidebar = () => wrapper.find('.wiki-sidebar-custom-content');

      beforeEach(() => {
        buildWrapper({}, provide);
      });

      it('renders the GitLab Flavored Markdown in the custom sidebar', () => {
        expect(renderGFM).toHaveBeenCalledWith(findCustomSidebar().element);
      });

      describe('when unmounted', () => {
        let el;

        beforeEach(() => {
          el = findCustomSidebar().element;
          wrapper.destroy();
        });

        it('destroys the lightbox', () => {
          expect(destroyImageLightbox).toHaveBeenCalledWith(el);
        });
      });
    });

    describe('when the pages list is expanded', () => {
      beforeEach(() => {
        buildWrapper({ pagesListExpanded: true }, provide);
      });

      it('shows the wiki pages list', () => {
        expect(wrapper.findComponentByTestId('pages-list-collapse').props('visible')).toBe(true);
      });
    });
  });

  describe('keyboard navigation', () => {
    useLocalStorageSpy();

    const findLink = (name) => wrapper.findByRole('treeitem', { name }).element;
    const findTabStops = () =>
      wrapper
        .findAllByRole('treeitem')
        .wrappers.filter((item) => item.attributes('tabindex') === '0');
    const pressKey = (element, key, options = {}) =>
      createWrapper(element).trigger('keydown', { key, ...options });

    const mountTree = () => {
      wrapper = mountExtended(WikiSidebarEntries, {
        attachTo: document.body,
        propsData: { pagesListExpanded: true },
        provide: {
          sidebarPagesApi: MOCK_SIDEBAR_PAGES_API,
          viewAllPagesPath: MOCK_VIEW_ALL_PAGES_PATH,
          canCreate: true,
          customSidebarContent: null,
        },
        stubs: { PanelSidebarPortal: true },
      });

      return waitForPromises();
    };

    beforeEach(() => {
      mock.onGet(MOCK_SIDEBAR_PAGES_API).reply(HTTP_STATUS_OK, [
        { title: 'Page 1', slug: 'page-1', path: '/path/to/page-1' },
        { title: 'Page 2', slug: 'page-2', path: '/path/to/page-2' },
        { title: 'Child', slug: 'page-2/child', path: '/path/to/page-2/child' },
        { title: 'Page 3', slug: 'page-3', path: '/path/to/page-3' },
      ]);
      localStorage.setItem('wiki:/path/to/page-2:collapsed', 'false');

      return mountTree();
    });

    afterEach(() => {
      localStorage.clear();
    });

    it('renders the pages as a tree with a single tab stop on the first page', () => {
      expect(wrapper.findByRole('tree', { name: 'Wiki pages' }).exists()).toBe(true);
      expect(findTabStops().map((item) => item.text())).toEqual(['Page 1']);
    });

    it('links each folder to its child group', () => {
      const group = wrapper.findByRole('group').element;

      expect(findLink('Page 2').getAttribute('aria-owns')).toBe(group.id);
      expect(group.id).not.toBe('');
      expect(findLink('Page 1').hasAttribute('aria-owns')).toBe(false);
    });

    it('puts the tab stop on the current page', async () => {
      setWindowLocation('/path/to/page-3');
      wrapper.destroy();
      await mountTree();

      expect(findTabStops().map((item) => item.text())).toEqual(['Page 3']);
    });

    it('moves the tab stop to the focused page', async () => {
      findLink('Child').focus();
      await nextTick();

      expect(findTabStops().map((item) => item.text())).toEqual(['Child']);
    });

    describe('when the folder around the focused page collapses', () => {
      beforeEach(async () => {
        findLink('Child').focus();
        await nextTick();
        await wrapper.findByTestId('wiki-sidebar-entry-collapser').trigger('click');
      });

      it('moves the tab stop to a folder', () => {
        expect(findTabStops().map((item) => item.text())).toEqual(['Page 2']);
      });
    });

    describe('when a search hides the focused page', () => {
      beforeEach(async () => {
        findLink('Page 1').focus();
        await nextTick();
        wrapper.findComponent(GlSearchBoxByType).vm.$emit('input', 'Page 3');
        await nextTick();
      });

      it('moves the tab stop to the first result', () => {
        expect(findTabStops().map((item) => item.text())).toEqual(['Page 3']);
      });
    });

    it('moves focus from the search box to the first page with the down arrow', () => {
      pressKey(wrapper.findByRole('searchbox').element, 'ArrowDown');

      expect(document.activeElement).toBe(findLink('Page 1'));
    });

    it('moves focus to the next and previous visible page with the up and down arrows', () => {
      findLink('Page 2').focus();

      pressKey(document.activeElement, 'ArrowDown');
      expect(document.activeElement).toBe(findLink('Child'));

      pressKey(document.activeElement, 'ArrowDown');
      expect(document.activeElement).toBe(findLink('Page 3'));

      pressKey(document.activeElement, 'ArrowUp');
      expect(document.activeElement).toBe(findLink('Child'));
    });

    it('keeps focus on the last page with the down arrow', () => {
      findLink('Page 3').focus();
      pressKey(document.activeElement, 'ArrowDown');

      expect(document.activeElement).toBe(findLink('Page 3'));
    });

    it('moves focus to the first and last page with Home and End', () => {
      findLink('Child').focus();

      pressKey(document.activeElement, 'End');
      expect(document.activeElement).toBe(findLink('Page 3'));

      pressKey(document.activeElement, 'Home');
      expect(document.activeElement).toBe(findLink('Page 1'));
    });

    it('moves focus from the + button of a page to the next page', () => {
      const createButton = wrapper.findAllByTestId('wiki-list-create-child-button').at(0).element;
      createButton.focus();
      pressKey(createButton, 'ArrowDown');

      expect(document.activeElement).toBe(findLink('Page 2'));
    });

    describe('when a modifier key is pressed', () => {
      beforeEach(() => {
        findLink('Page 1').focus();
        pressKey(document.activeElement, 'ArrowDown', { altKey: true });
      });

      it('ignores the arrows', () => {
        expect(document.activeElement).toBe(findLink('Page 1'));
      });
    });

    it('collapses a folder with the left arrow and skips its hidden pages', async () => {
      findLink('Page 2').focus();
      pressKey(document.activeElement, 'ArrowLeft');
      await nextTick();

      expect(findLink('Page 2').getAttribute('aria-expanded')).toBe('false');

      pressKey(document.activeElement, 'ArrowDown');
      expect(document.activeElement).toBe(findLink('Page 3'));
    });

    it('skips the pages of a folder that is still collapsing', async () => {
      jest.spyOn(Element.prototype, 'getClientRects').mockReturnValue([{}]);

      findLink('Page 2').focus();
      pressKey(document.activeElement, 'ArrowLeft');
      await nextTick();
      pressKey(document.activeElement, 'ArrowDown');

      expect(document.activeElement).toBe(findLink('Page 3'));
    });

    it('expands a folder with the right arrow, then moves focus to its first page', async () => {
      findLink('Page 2').focus();
      pressKey(document.activeElement, 'ArrowLeft');
      await nextTick();

      pressKey(document.activeElement, 'ArrowRight');
      await nextTick();

      expect(findLink('Page 2').getAttribute('aria-expanded')).toBe('true');
      expect(document.activeElement).toBe(findLink('Page 2'));

      pressKey(document.activeElement, 'ArrowRight');
      expect(document.activeElement).toBe(findLink('Child'));
    });

    it('moves focus from a nested page to its parent with the left arrow', () => {
      findLink('Child').focus();
      pressKey(document.activeElement, 'ArrowLeft');

      expect(document.activeElement).toBe(findLink('Page 2'));
    });
  });

  describe('collapsing folders', () => {
    useLocalStorageSpy();

    const findLink = (name) => wrapper.findByRole('treeitem', { name }).element;

    const mountTree = () => {
      wrapper = mountExtended(WikiSidebarEntries, {
        propsData: { pagesListExpanded: true },
        provide: {
          sidebarPagesApi: MOCK_SIDEBAR_PAGES_API,
          viewAllPagesPath: MOCK_VIEW_ALL_PAGES_PATH,
          canCreate: false,
          customSidebarContent: null,
        },
        stubs: { PanelSidebarPortal: true },
      });

      return waitForPromises();
    };

    beforeEach(() => {
      mock.onGet(MOCK_SIDEBAR_PAGES_API).reply(HTTP_STATUS_OK, [
        { title: 'Page 1', slug: 'page-1', path: '/path/to/page-1' },
        { title: 'Folder', slug: 'folder', path: '/path/to/folder' },
        { title: 'Subfolder', slug: 'folder/sub', path: '/path/to/folder/sub' },
        { title: 'Child', slug: 'folder/sub/child', path: '/path/to/folder/sub/child' },
        { title: 'Other', slug: 'other', path: '/path/to/other' },
        { title: 'Other child', slug: 'other/child', path: '/path/to/other/child' },
        { title: 'Folder 2', slug: 'folder-2', path: '/path/to/folder-2' },
        { title: 'Folder 2 page', slug: 'folder-2/page', path: '/path/to/folder-2/page' },
      ]);
    });

    afterEach(() => {
      localStorage.clear();
      setWindowLocation('/');
    });

    it('starts with every folder collapsed', async () => {
      await mountTree();

      expect(findLink('Folder').getAttribute('aria-expanded')).toBe('false');
      expect(findLink('Other').getAttribute('aria-expanded')).toBe('false');
    });

    describe('on a page inside a folder', () => {
      beforeEach(() => {
        setWindowLocation('/path/to/folder/sub/child');
        localStorage.setItem('wiki:/path/to/folder:collapsed', 'true');
      });

      it('expands the folders above the current page, even ones the user collapsed', async () => {
        await mountTree();

        expect(findLink('Folder').getAttribute('aria-expanded')).toBe('true');
        expect(findLink('Subfolder').getAttribute('aria-expanded')).toBe('true');
        expect(findLink('Other').getAttribute('aria-expanded')).toBe('false');
      });

      it('does not expand a folder that only shares a slug prefix with the current page', async () => {
        await mountTree();

        expect(findLink('Folder 2').getAttribute('aria-expanded')).toBe('false');
      });

      it('keeps a folder collapsed by the user after a search hides and shows it', async () => {
        await mountTree();
        await wrapper.findAllByTestId('wiki-sidebar-entry-collapser').at(0).trigger('click');

        wrapper.findComponent(GlSearchBoxByType).vm.$emit('input', 'Other');
        await nextTick();
        wrapper.findComponent(GlSearchBoxByType).vm.$emit('input', '');
        await nextTick();

        expect(findLink('Folder').getAttribute('aria-expanded')).toBe('false');
      });
    });

    describe('on a page that has child pages', () => {
      beforeEach(() => {
        setWindowLocation('/path/to/folder');
      });

      it('expands the folder of the current page, but not the folders inside it', async () => {
        await mountTree();

        expect(findLink('Folder').getAttribute('aria-expanded')).toBe('true');
        expect(findLink('Subfolder').getAttribute('aria-expanded')).toBe('false');
        expect(findLink('Other').getAttribute('aria-expanded')).toBe('false');
      });
    });

    describe('scrolling to the current page', () => {
      let scrolledElements;

      beforeEach(() => {
        scrolledElements = [];
        jest.spyOn(Element.prototype, 'scrollIntoView').mockImplementation(function scroll() {
          scrolledElements.push(this);
        });
      });

      it('scrolls the current page to the middle of the sidebar', async () => {
        setWindowLocation('/path/to/folder/sub/child');
        await mountTree();

        expect(scrolledElements).toEqual([findLink('Child')]);
        expect(Element.prototype.scrollIntoView).toHaveBeenCalledWith({
          behavior: 'instant',
          block: 'center',
        });
      });

      it('does not scroll on a page that is not in the sidebar', async () => {
        await mountTree();

        expect(Element.prototype.scrollIntoView).not.toHaveBeenCalled();
      });
    });

    describe('while searching', () => {
      beforeEach(async () => {
        localStorage.setItem('wiki:/path/to/other:collapsed', 'false');
        await mountTree();

        wrapper.findComponent(GlSearchBoxByType).vm.$emit('input', 'child');
        await nextTick();
      });

      it('expands the folders that contain a match', () => {
        expect(findLink('folder').getAttribute('aria-expanded')).toBe('true');
        expect(findLink('sub').getAttribute('aria-expanded')).toBe('true');
        expect(findLink('other').getAttribute('aria-expanded')).toBe('true');
      });

      it('does not store folders collapsed during the search', async () => {
        localStorage.setItem.mockClear();
        const row = findLink('other').closest('[data-testid="wiki-list"]');
        await createWrapper(
          row.querySelector('[data-testid="wiki-sidebar-entry-collapser"]'),
        ).trigger('click');

        expect(findLink('other').getAttribute('aria-expanded')).toBe('false');
        expect(localStorage.setItem).not.toHaveBeenCalledWith(
          'wiki:/path/to/other:collapsed',
          expect.anything(),
        );
      });

      it('restores the stored folder state after the search is cleared', async () => {
        const row = findLink('other').closest('[data-testid="wiki-list"]');
        await createWrapper(
          row.querySelector('[data-testid="wiki-sidebar-entry-collapser"]'),
        ).trigger('click');

        wrapper.findComponent(GlSearchBoxByType).vm.$emit('input', '');
        await nextTick();

        expect(findLink('Folder').getAttribute('aria-expanded')).toBe('false');
        expect(findLink('Other').getAttribute('aria-expanded')).toBe('true');
      });
    });
  });
});
