import { nextTick } from 'vue';
import { GlCollapse, GlIcon, GlNavItem } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import WikiSidebarEntry from '~/wikis/components/wiki_sidebar_entry.vue';
import { useLocalStorageSpy } from 'helpers/local_storage_helper';
import setWindowLocation from 'helpers/set_window_location_helper';

describe('wikis/components/wiki_sidebar_entry', () => {
  useLocalStorageSpy();

  let wrapper;

  function buildWrapper(props = {}, provide = {}) {
    wrapper = mountExtended(WikiSidebarEntry, {
      propsData: props,
      provide: {
        canCreate: false,
        wikiSidebarTree: {
          tabStopSlug: null,
          setActiveSlug: jest.fn(),
          revealsCurrentPage: () => false,
          stopRevealing: jest.fn(),
        },
        ...provide,
      },
      stubs: {},
    });
  }

  afterEach(() => {
    localStorage.clear();
  });

  describe('when the page has no children', () => {
    beforeEach(() => {
      buildWrapper({ page: { title: 'Foo', path: '/foo', children: [] } });
    });

    it('renders a link to the page', () => {
      const link = wrapper.findComponent(GlNavItem);

      expect(link.text()).toBe('Foo');
      expect(link.props('href')).toBe('/foo');
      expect(link.props('selected')).toBe(false);
    });

    it('renders the + button next to the link, not inside it', () => {
      buildWrapper({ page: { title: 'Foo', path: '/foo', children: [] } }, { canCreate: true });
      const button = wrapper.findByTestId('wiki-list-create-child-button');

      expect(button.exists()).toBe(true);
      expect(wrapper.findComponent(GlNavItem).element.contains(button.element)).toBe(false);
    });

    it('selects the item of the current page', () => {
      setWindowLocation('/foo');
      buildWrapper({ page: { title: 'Foo', path: '/foo', children: [] } });

      expect(wrapper.findComponent(GlNavItem).props('selected')).toBe(true);
    });

    it('does not render a chevron', () => {
      expect(wrapper.findComponentByTestId('wiki-sidebar-entry-collapser').exists()).toBe(false);
    });

    it('renders a document icon', () => {
      expect(wrapper.findComponentByTestId('wiki-sidebar-entry-icon').props('name')).toBe(
        'document',
      );
    });

    it('keeps the chevron space so icons align with folders', () => {
      expect(wrapper.findByTestId('wiki-sidebar-entry-chevron-space').exists()).toBe(true);
    });

    it('renders only the page icon', () => {
      expect(wrapper.findAllComponents(GlIcon).wrappers.map((icon) => icon.props('name'))).toEqual([
        'document',
      ]);
    });

    describe('when the wiki has no folders', () => {
      beforeEach(() => {
        buildWrapper({ page: { title: 'Foo', path: '/foo', children: [] }, hasFolders: false });
      });

      it('does not keep the chevron space', () => {
        expect(wrapper.findByTestId('wiki-sidebar-entry-chevron-space').exists()).toBe(false);
      });
    });

    it('renders the home page as Home with a home icon', () => {
      buildWrapper({ page: { slug: 'home', title: 'home', path: '/home', children: [] } });

      expect(wrapper.findComponent(GlNavItem).text()).toBe('Home');
      expect(wrapper.findComponentByTestId('wiki-sidebar-entry-icon').props('name')).toBe('home');
    });

    it('keeps the front matter title of the home page', () => {
      buildWrapper({ page: { slug: 'home', title: 'Team handbook', path: '/home', children: [] } });

      expect(wrapper.findComponent(GlNavItem).text()).toBe('Team handbook');
      expect(wrapper.findComponentByTestId('wiki-sidebar-entry-icon').props('name')).toBe('home');
    });

    it('does not rename a nested page titled home', () => {
      buildWrapper({ page: { slug: 'foo/home', title: 'home', path: '/foo/home', children: [] } });

      expect(wrapper.findComponent(GlNavItem).text()).toBe('home');
      expect(wrapper.findComponentByTestId('wiki-sidebar-entry-icon').props('name')).toBe(
        'document',
      );
    });

    it('does not show a + button to create a new page if canCreate=false', () => {
      expect(wrapper.findByTestId('wiki-list-create-child-button').exists()).toBe(false);
    });

    it('shows a + button to create a new page if canCreate=true', () => {
      buildWrapper({ page: { title: 'Foo', path: '/foo', children: [] } }, { canCreate: true });

      expect(wrapper.findByTestId('wiki-list-create-child-button').exists()).toBe(true);
    });

    it('passes the current location as back_url to the + button', () => {
      buildWrapper({ page: { title: 'Foo', path: '/foo', children: [] } }, { canCreate: true });

      expect(wrapper.findByTestId('wiki-list-create-child-button').attributes('href')).toBe(
        `/foo/{new_page_title}?view=create&back_url=${encodeURIComponent(window.location.href)}`,
      );
    });

    it('highlights the searchTerm in the page title', () => {
      buildWrapper({ page: { title: 'Foo', path: '/foo', children: [] }, searchTerm: 'Fo' });

      expect(wrapper.html()).toContain('<span class="gl-bg-status-warning">Fo</span>o');
    });
  });

  describe('when the page has children', () => {
    const findChevron = () => wrapper.findComponentByTestId('wiki-sidebar-entry-collapser');
    const findItem = () => wrapper.findComponent(GlNavItem);
    const buildWrapperWithChildren = (props = {}, provide = {}) => {
      buildWrapper(
        {
          page: {
            slug: 'foo',
            title: 'Foo',
            path: '/foo',
            children: [
              { slug: 'foo/bar', title: 'Bar', path: '/foo/bar', children: [] },
              { slug: 'foo/baz', title: 'Baz', path: '/foo/baz', children: [] },
            ],
          },
          ...props,
        },
        provide,
      );
    };

    beforeEach(buildWrapperWithChildren);

    it('renders a link to all the pages', () => {
      const links = wrapper.findAllComponents(GlNavItem);
      const expected = [
        { text: 'Foo', href: '/foo' },
        { text: 'Bar', href: '/foo/bar' },
        { text: 'Baz', href: '/foo/baz' },
      ];

      links.wrappers.forEach((link, i) => {
        expect(link.text()).toBe(expected[i].text);
        expect(link.props('href')).toBe(expected[i].href);
      });
    });

    it('renders a collapsed chevron button', () => {
      expect(findChevron().props('icon')).toBe('chevron-right');
      expect(findChevron().classes()).not.toContain('gl-rotate-90');
      expect(findChevron().attributes('aria-label')).toBe('Expand Foo');
      expect(findItem().attributes('aria-expanded')).toBe('false');
      expect(wrapper.findComponent(GlCollapse).props('visible')).toBe(false);
    });

    it('keeps the chevron and + buttons out of the tree for keyboard and screen reader users', () => {
      buildWrapper(
        {
          page: {
            title: 'Foo',
            path: '/foo',
            children: [{ title: 'Bar', path: '/foo/bar', children: [] }],
          },
        },
        { canCreate: true },
      );

      [
        wrapper.findByTestId('wiki-sidebar-entry-collapser'),
        wrapper.findAllByTestId('wiki-list-create-child-button').at(0),
      ].forEach((button) => {
        expect(button.attributes('aria-hidden')).toBe('true');
        expect(button.attributes('tabindex')).toBe('-1');
      });
    });

    it('renders a closed folder icon', () => {
      expect(wrapper.findComponentByTestId('wiki-sidebar-entry-icon').props('name')).toBe('folder');
    });

    describe('when the chevron is clicked', () => {
      beforeEach(async () => {
        await wrapper.findByTestId('wiki-sidebar-entry-collapser').trigger('click');
      });

      it('expands the children', () => {
        expect(findChevron().classes()).toContain('gl-rotate-90');
        expect(findChevron().attributes('aria-label')).toBe('Collapse Foo');
        expect(findItem().attributes('aria-expanded')).toBe('true');
        expect(wrapper.findComponentByTestId('wiki-sidebar-entry-icon').props('name')).toBe(
          'folder-open',
        );
        expect(wrapper.findComponent(GlCollapse).props('visible')).toBe(true);
      });
    });

    it('does not escape the page title in the chevron label', () => {
      buildWrapper({
        page: {
          title: "Q&A's",
          path: '/qa',
          children: [{ title: 'Bar', path: '/qa/bar', children: [] }],
        },
      });

      expect(
        wrapper.findComponentByTestId('wiki-sidebar-entry-collapser').attributes('aria-label'),
      ).toBe("Expand Q&A's");
    });

    it('renders the chevron next to the link, not inside it', () => {
      const chevron = wrapper.findByTestId('wiki-sidebar-entry-collapser');

      expect(wrapper.findComponent(GlNavItem).element.contains(chevron.element)).toBe(false);
    });

    it('stores the value of the collapsed state in local storage', async () => {
      await wrapper.findByTestId('wiki-sidebar-entry-collapser').trigger('click');

      expect(localStorage.setItem).toHaveBeenCalledWith('wiki:/foo:collapsed', 'false');

      await wrapper.findByTestId('wiki-sidebar-entry-collapser').trigger('click');

      expect(localStorage.setItem).toHaveBeenCalledWith('wiki:/foo:collapsed', 'true');
    });

    describe('when the stored state is expanded', () => {
      beforeEach(async () => {
        localStorage.setItem('wiki:/foo:collapsed', 'false');
        buildWrapperWithChildren();
        await nextTick();
      });

      it('expands the children', () => {
        expect(findItem().attributes('aria-expanded')).toBe('true');
      });
    });

    describe('when the folder reveals the current page', () => {
      const wikiSidebarTree = {
        tabStopSlug: null,
        setActiveSlug: jest.fn(),
        revealsCurrentPage: (slug) => slug === 'foo',
        stopRevealing: jest.fn(),
      };

      beforeEach(async () => {
        localStorage.setItem('wiki:/foo:collapsed', 'true');
        buildWrapperWithChildren({}, { wikiSidebarTree });
        await nextTick();
      });

      it('expands the children, even if the stored state is collapsed', () => {
        expect(findItem().attributes('aria-expanded')).toBe('true');
        expect(wrapper.findComponent(GlCollapse).props('visible')).toBe(true);
      });

      describe('when the chevron is clicked', () => {
        beforeEach(async () => {
          await wrapper.findByTestId('wiki-sidebar-entry-collapser').trigger('click');
        });

        it('collapses the children and stops revealing', () => {
          expect(findItem().attributes('aria-expanded')).toBe('false');
          expect(wikiSidebarTree.stopRevealing).toHaveBeenCalledWith('foo');
        });
      });
    });

    describe('when searching', () => {
      beforeEach(async () => {
        localStorage.setItem('wiki:/foo:collapsed', 'true');
        buildWrapperWithChildren({ searchTerm: 'ba' });
        await nextTick();
      });

      it('expands the children, even if the stored state is collapsed', () => {
        expect(findItem().attributes('aria-expanded')).toBe('true');
      });

      it('collapses the children without storing the state', async () => {
        localStorage.setItem.mockClear();
        await wrapper.findByTestId('wiki-sidebar-entry-collapser').trigger('click');

        expect(findItem().attributes('aria-expanded')).toBe('false');
        expect(localStorage.setItem).not.toHaveBeenCalled();
      });

      describe('after the search term changes', () => {
        beforeEach(async () => {
          await wrapper.findByTestId('wiki-sidebar-entry-collapser').trigger('click');
          await wrapper.setProps({ searchTerm: 'baz' });
        });

        it('expands the children again', () => {
          expect(findItem().attributes('aria-expanded')).toBe('true');
        });
      });

      describe('after the search is cleared', () => {
        beforeEach(async () => {
          await wrapper.setProps({ searchTerm: '' });
        });

        it('restores the stored state', () => {
          expect(findItem().attributes('aria-expanded')).toBe('false');
        });
      });
    });

    describe('when searching in a folder stored as expanded', () => {
      beforeEach(async () => {
        localStorage.setItem('wiki:/foo:collapsed', 'false');
        buildWrapperWithChildren({ searchTerm: 'ba' });
        await nextTick();
        await wrapper.findByTestId('wiki-sidebar-entry-collapser').trigger('click');
        await wrapper.setProps({ searchTerm: '' });
      });

      it('expands the children again after the search is cleared', () => {
        expect(findItem().attributes('aria-expanded')).toBe('true');
      });
    });
  });

  describe('when the folder has no page of its own', () => {
    const findItem = () => wrapper.findComponent(GlNavItem);

    beforeEach(() => {
      buildWrapper({
        page: {
          title: 'Foo',
          path: '/foo',
          hasPage: false,
          children: [{ title: 'Bar', path: '/foo/bar', hasPage: true, children: [] }],
        },
      });
    });

    it('renders the item as a toggle instead of a link', () => {
      expect(findItem().props('href')).toBe(null);
      expect(findItem().element.tagName).toBe('BUTTON');
      expect(findItem().attributes('aria-expanded')).toBe('false');
    });

    it('renders the chevron as an icon, not a nested button', () => {
      const chevron = wrapper.findComponentByTestId('wiki-sidebar-entry-collapser');

      expect(chevron.element.tagName).toBe('svg');
      expect(chevron.props('name')).toBe('chevron-right');
    });

    describe('when the item is clicked', () => {
      beforeEach(async () => {
        await findItem().trigger('click');
      });

      it('expands the children', () => {
        expect(findItem().attributes('aria-expanded')).toBe('true');
        expect(wrapper.findComponent(GlCollapse).props('visible')).toBe(true);
      });
    });

    describe('when the + button of a folder without a page is clicked', () => {
      beforeEach(async () => {
        buildWrapper(
          {
            page: {
              title: 'Foo',
              path: '/foo',
              hasPage: false,
              children: [{ title: 'Bar', path: '/foo/bar', hasPage: true, children: [] }],
            },
          },
          { canCreate: true },
        );
        await wrapper.findByTestId('wiki-list-create-child-button').trigger('click');
      });

      it('keeps the folder closed', () => {
        expect(findItem().attributes('aria-expanded')).toBe('false');
        expect(wrapper.findComponent(GlCollapse).props('visible')).toBe(false);
      });
    });
  });
});
