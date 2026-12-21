import { nextTick } from 'vue';
import { GlCollapse, GlIcon, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import WikiPagesListEntry from '~/wikis/components/wiki_pages_list_entry.vue';
import WikiListItemDropdown from '~/wikis/components/wiki_list_item_dropdown.vue';

describe('WikiPagesListEntry', () => {
  let wrapper;

  const createPage = ({
    slug,
    title = slug,
    hasPage = true,
    children = [],
    lastVersion = null,
    userNotesCount = 0,
  }) => ({
    slug,
    title,
    path: `/group/project/-/wikis/${slug}`,
    hasPage,
    children,
    lastVersion,
    userNotesCount,
  });

  const lastVersion = {
    authorName: 'Commit Author',
    authoredDate: '2026-11-30T10:00:00Z',
    author: { id: 'gid://gitlab/User/1', name: 'Ada Lovelace', webPath: '/ada' },
  };

  const createComponent = ({ page = createPage({ slug: 'setup' }), canCreate = true } = {}) => {
    wrapper = shallowMountExtended(WikiPagesListEntry, {
      propsData: { page },
      provide: { canCreate },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
      stubs: { GlSprintf },
    });
  };

  const findLink = () => wrapper.findByTestId('wiki-page-link');
  const findIcon = () => wrapper.findAllComponents(GlIcon).at(0);
  const findToggle = () => wrapper.findComponentByTestId('wiki-pages-list-entry-toggle');
  const findCollapse = () => wrapper.findComponent(GlCollapse);
  const findChildEntries = () => wrapper.findAllComponents(WikiPagesListEntry);
  const findLastEditedBy = () => wrapper.findByTestId('wiki-page-last-edited-by');
  const findComments = () => wrapper.findByTestId('wiki-page-comments');
  const findUpdated = () => wrapper.findByTestId('wiki-page-updated');
  const findEditButton = () => wrapper.findByTestId('wiki-page-edit-button');
  const findCreateButton = () => wrapper.findByTestId('wiki-page-create-button');
  const findDropdown = () => wrapper.findComponent(WikiListItemDropdown);
  const findRow = () => wrapper.findByTestId('wiki-pages-list-entry-row');
  const findOverlay = () => wrapper.findByTestId('wiki-pages-list-entry-overlay');

  describe('for a page', () => {
    beforeEach(() => {
      createComponent({
        page: createPage({ slug: 'docs/setup', title: 'setup', lastVersion, userNotesCount: 3 }),
      });
    });

    it('renders a link to the page with its title and a document icon', () => {
      expect(findLink().text()).toBe('setup');
      expect(findLink().attributes()).toMatchObject({
        href: '/group/project/-/wikis/docs/setup',
        'data-qa-page-name': 'docs/setup',
      });
      expect(findIcon().props('name')).toBe('document');
    });

    it('does not render a folder toggle', () => {
      expect(findToggle().exists()).toBe(false);
      expect(findCollapse().exists()).toBe(false);
    });

    it('renders who last edited the page, linked to their profile', () => {
      expect(findLastEditedBy().text()).toBe('Last edited by Ada Lovelace');
      expect(findLastEditedBy().find('a, gl-link-stub').attributes('href')).toBe('/ada');
    });

    it('links the number of comments to the comments of the page', () => {
      expect(findComments().text()).toBe('3');
      expect(findComments().attributes()).toMatchObject({
        href: '/group/project/-/wikis/docs/setup#notes-list',
        title: 'Comments',
        'aria-label': '3 comments',
      });
      expect(getBinding(findComments().element, 'gl-tooltip')).toBeDefined();
    });

    it('renders the last updated time', () => {
      expect(findUpdated().text()).toContain('updated');
      expect(findUpdated().findComponent(TimeAgoTooltip).props('time')).toBe(
        '2026-11-30T10:00:00Z',
      );
    });

    it('makes the whole row link to the page, hidden from assistive technology', () => {
      expect(findOverlay().attributes()).toMatchObject({
        href: '/group/project/-/wikis/docs/setup',
        tabindex: '-1',
        'aria-hidden': 'true',
      });
    });

    it('raises the page actions above the following rows while its menu is open', async () => {
      const findActions = () => findEditButton().element.parentElement;

      expect(findActions().classList).toContain('gl-z-2');

      findDropdown().vm.$emit('shown');
      await nextTick();

      expect(findActions().classList).toContain('gl-z-3');

      findDropdown().vm.$emit('hidden');
      await nextTick();

      expect(findActions().classList).toContain('gl-z-2');
    });

    it('renders an edit button for the page', () => {
      expect(findEditButton().text()).toBe('Edit');
      expect(findEditButton().attributes()).toMatchObject({
        href: '/group/project/-/wikis/docs/setup/edit',
        'aria-label': 'Edit setup',
      });
      expect(findEditButton().classes()).toEqual(
        expect.arrayContaining(['gl-hidden', '@sm/panel:gl-inline-flex']),
      );
    });

    it('renders the more actions dropdown for the page', () => {
      expect(findDropdown().props()).toEqual({
        pageHeading: 'setup',
        wikiUrl: '/group/project/-/wikis/docs/setup',
        historyUrl: '/group/project/-/wikis/docs/setup/history',
        canDelete: true,
      });
    });
  });

  describe('when the last edit author is not a GitLab user', () => {
    beforeEach(() => {
      createComponent({
        page: createPage({ slug: 'setup', lastVersion: { ...lastVersion, author: null } }),
      });
    });

    it('renders the commit author name without a link', () => {
      expect(findLastEditedBy().text()).toBe('Last edited by Commit Author');
      expect(findLastEditedBy().find('a, gl-link-stub').exists()).toBe(false);
    });
  });

  describe('without a last version or comments', () => {
    beforeEach(() => {
      createComponent();
    });

    it('does not render the last edit, comments or updated time', () => {
      expect(findLastEditedBy().exists()).toBe(false);
      expect(findComments().exists()).toBe(false);
      expect(findUpdated().exists()).toBe(false);
    });
  });

  describe('for the home page', () => {
    beforeEach(() => {
      createComponent({ page: createPage({ slug: 'home' }) });
    });

    it('renders the translated title and a home icon', () => {
      expect(findLink().text()).toBe('Home');
      expect(findIcon().props('name')).toBe('home');
    });
  });

  describe('for a folder without its own page', () => {
    beforeEach(() => {
      createComponent({
        page: createPage({
          slug: 'docs',
          hasPage: false,
          children: [
            createPage({ slug: 'docs/install', title: 'install' }),
            createPage({ slug: 'docs/upgrade', title: 'upgrade' }),
          ],
        }),
      });
    });

    it('renders the folder title without a link or page actions', () => {
      expect(wrapper.findByTestId('wiki-dir-title').text()).toBe('docs');
      expect(wrapper.findByTestId('wiki-dir-page-link').exists()).toBe(false);
      expect(findEditButton().exists()).toBe(false);
      expect(findDropdown().exists()).toBe(false);
    });

    it('renders a button to create the page of the folder', () => {
      const url = new URL(findCreateButton().attributes('href'), 'http://test.host');

      expect(findCreateButton().text()).toBe('Create page');
      expect(findCreateButton().attributes('aria-label')).toBe('Create page for docs');
      expect(url.pathname).toBe('/group/project/-/wikis/docs');
      expect(url.searchParams.get('view')).toBe('create');
      expect(url.searchParams.get('back_url')).toBe(window.location.href);
    });

    it('renders the nested pages in an open folder', () => {
      expect(findIcon().props('name')).toBe('folder-open');
      expect(findCollapse().props('visible')).toBe(true);
      expect(findChildEntries().wrappers.map((entry) => entry.props('page').slug)).toEqual([
        'docs/install',
        'docs/upgrade',
      ]);
    });

    it('does not make the row a link', () => {
      expect(findOverlay().exists()).toBe(false);
    });

    describe('when the row is clicked', () => {
      beforeEach(async () => {
        await findRow().trigger('click');
      });

      it('collapses the folder', () => {
        expect(findCollapse().props('visible')).toBe(false);
      });
    });

    it('collapses and expands the folder with the toggle', async () => {
      expect(findToggle().attributes()).toMatchObject({
        'aria-label': 'Collapse docs',
        'aria-expanded': 'true',
      });

      findToggle().vm.$emit('click');
      await nextTick();

      expect(findCollapse().props('visible')).toBe(false);
      expect(findIcon().props('name')).toBe('folder');
      expect(findToggle().attributes()).toMatchObject({
        'aria-label': 'Expand docs',
        'aria-expanded': 'false',
      });
    });
  });

  describe('for a folder with its own page', () => {
    beforeEach(() => {
      createComponent({
        page: createPage({
          slug: 'docs',
          children: [createPage({ slug: 'docs/install', title: 'install' })],
        }),
      });
    });

    it('links the folder to its page and renders its page actions', () => {
      expect(wrapper.findByTestId('wiki-dir-page-link').attributes('href')).toBe(
        '/group/project/-/wikis/docs',
      );
      expect(findEditButton().exists()).toBe(true);
    });
  });

  describe('for a folder that may have its page on another page of results', () => {
    beforeEach(() => {
      createComponent({
        page: createPage({
          slug: 'docs',
          hasPage: null,
          children: [createPage({ slug: 'docs/install', title: 'install' })],
        }),
      });
    });

    it('links the folder title and row to the folder path', () => {
      expect(wrapper.findByTestId('wiki-dir-page-link').attributes('href')).toBe(
        '/group/project/-/wikis/docs',
      );
      expect(findOverlay().attributes('href')).toBe('/group/project/-/wikis/docs');
    });

    it('renders no page actions or create page button', () => {
      expect(findCreateButton().exists()).toBe(false);
      expect(findEditButton().exists()).toBe(false);
      expect(findDropdown().exists()).toBe(false);
    });

    it('does not collapse the folder on a row click', async () => {
      await wrapper.findByTestId('wiki-pages-list-entry-row').trigger('click');

      expect(findCollapse().props('visible')).toBe(true);
    });
  });

  describe('for a folder without its own page when the user cannot create wiki pages', () => {
    beforeEach(() => {
      createComponent({
        page: createPage({
          slug: 'docs',
          hasPage: false,
          children: [createPage({ slug: 'docs/install', title: 'install' })],
        }),
        canCreate: false,
      });
    });

    it('does not render the create page button', () => {
      expect(findCreateButton().exists()).toBe(false);
    });
  });

  describe('when the user cannot create wiki pages', () => {
    beforeEach(() => {
      createComponent({ canCreate: false });
    });

    it('does not render the edit button', () => {
      expect(findEditButton().exists()).toBe(false);
    });

    it('renders the more actions dropdown without delete', () => {
      expect(findDropdown().props('canDelete')).toBe(false);
    });
  });

  describe('with a title that has HTML special characters', () => {
    it('does not escape the title in the edit label', () => {
      createComponent({ page: createPage({ slug: 'whats-new', title: 'What\'s <new> & "next"' }) });

      expect(findEditButton().attributes('aria-label')).toBe('Edit What\'s <new> & "next"');
    });

    it('does not escape the title in the create page label', () => {
      createComponent({
        page: createPage({
          slug: 'r-and-d',
          title: 'R&D',
          hasPage: false,
          children: [createPage({ slug: 'r-and-d/notes', title: 'notes' })],
        }),
      });

      expect(findCreateButton().attributes('aria-label')).toBe('Create page for R&D');
    });
  });
});
