import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlKeysetPagination, GlLoadingIcon } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import { scrollUp } from '~/lib/utils/scroll_utils';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import IndexLayout from '~/vue_shared/components/index_layout.vue';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import WikiPagesList from '~/wikis/components/wiki_pages_list.vue';
import WikiPagesListEntry from '~/wikis/components/wiki_pages_list_entry.vue';
import wikiPagesQuery from '~/wikis/graphql/wiki_pages.query.graphql';

jest.mock('~/lib/utils/scroll_utils');

Vue.use(VueApollo);

const lastVersion = {
  __typename: 'WikiPageVersion',
  authorName: 'Ada Lovelace',
  authoredDate: '2026-11-30T10:00:00Z',
  author: {
    __typename: 'UserCore',
    id: 'gid://gitlab/User/1',
    name: 'Ada Lovelace',
    webPath: '/ada',
  },
};

const createPage = (slug, title, { userNotesCount = 0 } = {}) => ({
  __typename: 'WikiPage',
  id: `gid://gitlab/WikiPage::Meta/${slug}`,
  slug,
  title,
  userNotesCount,
  lastVersion,
});

const createResponse = ({
  nodes,
  hasNextPage = false,
  endCursor = null,
  count = nodes.length,
}) => ({
  data: {
    container: {
      __typename: 'Project',
      id: 'gid://gitlab/Project/1',
      wikiPages: {
        __typename: 'WikiPageConnection',
        count,
        nodes,
        pageInfo: { __typename: 'PageInfo', hasNextPage, endCursor },
      },
    },
  },
});

const firstPageResponse = createResponse({
  nodes: [
    createPage('alpha', 'alpha'),
    createPage('docs/setup', 'setup', { userNotesCount: 2 }),
    createPage('docs/usage', 'usage'),
  ],
  hasNextPage: true,
  endCursor: 'MjA=',
  count: 24,
});

const secondPageResponse = createResponse({ nodes: [createPage('zulu', 'zulu')] });

describe('WikiPagesList', () => {
  let wrapper;
  let queryHandler;
  let resolveQuery;
  let rejectQuery;

  const createComponent = ({
    sortDirection = 'asc',
    props = {},
    scopedSlots = {},
    attachTo,
  } = {}) => {
    queryHandler = jest
      .fn()
      .mockImplementation(({ after }) => (after ? secondPageResponse : firstPageResponse));

    const mockApollo = createControlledMockApollo([[wikiPagesQuery, queryHandler]]);
    ({ resolveQuery, rejectQuery } = mockApollo);

    wrapper = shallowMountExtended(WikiPagesList, {
      apolloProvider: mockApollo.apolloProvider,
      propsData: { heading: 'Wiki pages', filter: 'PAGES', sortDirection, ...props },
      provide: {
        wikiPagesQuery,
        containerFullPath: 'group/project',
        wikiBasePath: '/group/project/-/wikis',
      },
      scopedSlots,
      stubs: {
        GlAlert: stubComponent(GlAlert, {
          template: '<div tabindex="-1"><slot></slot></div>',
          methods: {
            focus() {
              this.$el.focus();
            },
          },
        }),
        IndexLayout,
        PageHeading,
        CrudComponent,
      },
      attachTo,
    });
  };

  const findLayout = () => wrapper.findComponent(IndexLayout);
  const findAlert = () => wrapper.findComponent(GlAlert);
  const findPagination = () => wrapper.findComponent(GlKeysetPagination);
  const findList = () => wrapper.findByTestId('wiki-pages-list');
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findStatus = () => wrapper.findByTestId('wiki-pages-list-status');
  const isPointerGuarded = () => findLayout().classes().includes('gl-pointer-events-none');
  const findEntries = () => wrapper.findAllComponents(WikiPagesListEntry);
  const findCard = () => wrapper.findComponent(CrudComponent);
  const entrySlugs = () => findEntries().wrappers.map((entry) => entry.props('page').slug);

  describe('while loading', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the layout in its loading state', () => {
      expect(findLayout().props()).toMatchObject({ heading: 'Wiki pages', loading: true });
      expect(findEntries()).toHaveLength(0);
    });

    it('queries the first page with the filter and ascending path sort', () => {
      expect(queryHandler).toHaveBeenCalledWith({
        fullPath: 'group/project',
        sort: 'PATH_ASC',
        filter: 'PAGES',
        first: 20,
        after: null,
        withPageDetails: true,
      });
    });
  });

  describe('when the query succeeds', () => {
    beforeEach(async () => {
      createComponent();
      await resolveQuery(wikiPagesQuery);
    });

    it('ends the loading state of the layout', () => {
      expect(findLayout().props('loading')).toBe(false);
    });

    it('renders the pages as a tree', () => {
      expect(entrySlugs()).toEqual(['alpha', 'docs']);
      expect(findEntries().at(1).props('page')).toEqual({
        slug: 'docs',
        path: '/group/project/-/wikis/docs',
        title: 'docs',
        hasPage: false,
        lastVersion: null,
        userNotesCount: 0,
        children: [
          {
            slug: 'docs/setup',
            path: '/group/project/-/wikis/docs/setup',
            title: 'setup',
            hasPage: true,
            lastVersion,
            userNotesCount: 2,
            children: [],
          },
          {
            slug: 'docs/usage',
            path: '/group/project/-/wikis/docs/usage',
            title: 'usage',
            hasPage: true,
            lastVersion,
            userNotesCount: 0,
            children: [],
          },
        ],
      });
    });

    it('does not render a card', () => {
      expect(findCard().exists()).toBe(false);
    });

    it('renders enabled pagination without a previous page', () => {
      expect(findPagination().props()).toMatchObject({
        hasPreviousPage: false,
        hasNextPage: true,
        disabled: false,
      });
    });

    it('does not show a loading icon, announce a page or guard the pointer', () => {
      expect(findLoadingIcon().exists()).toBe(false);
      expect(findStatus().attributes('role')).toBe('status');
      expect(findStatus().text()).toBe('');
      expect(isPointerGuarded()).toBe(false);
    });

    describe('while the next page is loading', () => {
      beforeEach(async () => {
        findPagination().vm.$emit('next');
        await nextTick();
      });

      it('keeps the current page, pagination and the scroll position', () => {
        expect(findLayout().props('loading')).toBe(false);
        expect(entrySlugs()).toEqual(['alpha', 'docs']);
        expect(findPagination().exists()).toBe(true);
        expect(scrollUp).not.toHaveBeenCalled();
      });

      it('disables the pagination and shows a loading icon', () => {
        expect(findPagination().props('disabled')).toBe(true);
        expect(findLoadingIcon().props('label')).toBe('Loading pages');
      });

      it('ignores further next clicks', async () => {
        findPagination().vm.$emit('next');
        await nextTick();

        expect(queryHandler).toHaveBeenCalledTimes(2);
        expect(scrollUp).not.toHaveBeenCalled();
      });
    });

    describe('when going to the next page', () => {
      beforeEach(async () => {
        findPagination().vm.$emit('next');
        await nextTick();
        await resolveQuery(wikiPagesQuery);
      });

      it('queries with the end cursor', () => {
        expect(queryHandler).toHaveBeenLastCalledWith(expect.objectContaining({ after: 'MjA=' }));
      });

      it('scrolls to the top of the list once', () => {
        expect(scrollUp).toHaveBeenCalledTimes(1);
        expect(scrollUp).toHaveBeenCalledWith(wrapper.element);
      });

      it('renders the next page with enabled pagination', () => {
        expect(entrySlugs()).toEqual(['zulu']);
        expect(findPagination().props()).toMatchObject({
          hasPreviousPage: true,
          hasNextPage: false,
          disabled: false,
        });
        expect(findLoadingIcon().exists()).toBe(false);
      });

      it('announces the shown page', () => {
        expect(findStatus().text()).toBe('Showing wiki page 21');
      });

      it('ignores pointer clicks for a short time', async () => {
        expect(isPointerGuarded()).toBe(true);

        jest.advanceTimersByTime(300);
        await nextTick();

        expect(isPointerGuarded()).toBe(false);
      });

      it('clears the pointer guard timer on unmount', () => {
        const timerCount = jest.getTimerCount();

        wrapper.destroy();

        expect(jest.getTimerCount()).toBe(timerCount - 1);
      });

      describe('when going back to the cached previous page', () => {
        beforeEach(async () => {
          jest.advanceTimersByTime(300);
          findPagination().vm.$emit('prev');
          await nextTick();
        });

        it('renders the first page again without a request', () => {
          expect(queryHandler).toHaveBeenCalledTimes(2);
          expect(entrySlugs()).toEqual(['alpha', 'docs']);
          expect(findPagination().props('hasPreviousPage')).toBe(false);
        });

        it('scrolls to the top of the list again', () => {
          expect(scrollUp).toHaveBeenCalledTimes(2);
        });

        it('announces the shown pages', () => {
          expect(findStatus().text()).toBe('Showing wiki pages 1 to 3');
        });

        it('ignores pointer clicks for a short time', () => {
          expect(isPointerGuarded()).toBe(true);
        });
      });

      describe('when the sort direction changes', () => {
        beforeEach(async () => {
          await wrapper.setProps({ sortDirection: 'desc' });
          await resolveQuery(wikiPagesQuery);
        });

        it('queries the first page again', () => {
          expect(queryHandler).toHaveBeenLastCalledWith(
            expect.objectContaining({ sort: 'PATH_DESC', after: null }),
          );
          expect(findPagination().props('hasPreviousPage')).toBe(false);
        });
      });
    });
  });

  describe('when the next page loads', () => {
    beforeEach(async () => {
      createComponent({ attachTo: document.body });
      await resolveQuery(wikiPagesQuery);
      findPagination().vm.$emit('next');
      await nextTick();
      await resolveQuery(wikiPagesQuery);
      await nextTick();
    });

    it('moves focus to the list', () => {
      expect(document.activeElement).toBe(findList().element);
    });
  });

  describe('when the next page fails to load', () => {
    beforeEach(async () => {
      createComponent({ attachTo: document.body });
      await resolveQuery(wikiPagesQuery);
      findPagination().vm.$emit('next');
      await nextTick();
      await rejectQuery(wikiPagesQuery, new Error('Network error'));
    });

    it('shows an error alert in the layout alerts and keeps the current page', () => {
      expect(wrapper.findByTestId('base-layout-alerts').findComponent(GlAlert).exists()).toBe(true);
      expect(entrySlugs()).toEqual(['alpha', 'docs']);
    });

    it('keeps the enabled pagination of the current page', () => {
      expect(findPagination().props()).toMatchObject({
        hasPreviousPage: false,
        hasNextPage: true,
        disabled: false,
      });
    });

    it('scrolls to the top once and moves focus to the alert', async () => {
      await nextTick();

      expect(scrollUp).toHaveBeenCalledTimes(1);
      expect(scrollUp).toHaveBeenCalledWith(wrapper.element);
      expect(document.activeElement).toBe(findAlert().element);
    });

    it('ignores pointer clicks for a short time', () => {
      expect(isPointerGuarded()).toBe(true);
    });

    describe.each`
      action          | trigger
      ${'Try again'}  | ${() => findAlert().vm.$emit('primaryAction')}
      ${'Next again'} | ${() => findPagination().vm.$emit('next')}
    `('when selecting $action', ({ trigger }) => {
      beforeEach(async () => {
        trigger();
        await nextTick();
      });

      it('disables the pagination without scrolling again', () => {
        expect(findPagination().props('disabled')).toBe(true);
        expect(scrollUp).toHaveBeenCalledTimes(1);
      });

      describe('when the page loads', () => {
        beforeEach(async () => {
          await resolveQuery(wikiPagesQuery);
          await nextTick();
        });

        it('loads the same page again and hides the alert', () => {
          expect(queryHandler).toHaveBeenLastCalledWith(expect.objectContaining({ after: 'MjA=' }));
          expect(findAlert().exists()).toBe(false);
          expect(entrySlugs()).toEqual(['zulu']);
          expect(findPagination().props('hasPreviousPage')).toBe(true);
        });

        it('scrolls to the top again', () => {
          expect(scrollUp).toHaveBeenCalledTimes(2);
        });

        it('moves focus to the list', () => {
          expect(document.activeElement).toBe(findList().element);
        });
      });
    });

    describe.each`
      prop               | value          | expectedVariables                       | slug
      ${'filter'}        | ${'TEMPLATES'} | ${{ filter: 'TEMPLATES', after: null }} | ${'templates/zulu'}
      ${'sortDirection'} | ${'desc'}      | ${{ sort: 'PATH_DESC', after: null }}   | ${'zulu'}
    `('when $prop changes', ({ prop, value, expectedVariables, slug }) => {
      beforeEach(async () => {
        await wrapper.setProps({ [prop]: value });
        await resolveQuery(wikiPagesQuery, createResponse({ nodes: [createPage(slug, 'zulu')] }));
      });

      it('hides the alert and renders the new results', () => {
        expect(queryHandler).toHaveBeenLastCalledWith(expect.objectContaining(expectedVariables));
        expect(findAlert().exists()).toBe(false);
        expect(entrySlugs()).toEqual([slug]);
      });
    });
  });

  describe('with an actions slot', () => {
    beforeEach(() => {
      createComponent({ scopedSlots: { actions: '<button data-testid="custom-action" />' } });
    });

    it('renders the actions in the layout heading', () => {
      expect(
        wrapper.findByTestId('page-heading-actions').find('[data-testid="custom-action"]').exists(),
      ).toBe(true);
    });
  });

  describe('with a filters slot', () => {
    beforeEach(async () => {
      createComponent({ scopedSlots: { filters: '<button data-testid="custom-filter" />' } });
      await resolveQuery(wikiPagesQuery);
    });

    it('renders the filters in a bar above the list', () => {
      expect(
        wrapper
          .findByTestId('wiki-pages-list-filters')
          .find('[data-testid="custom-filter"]')
          .exists(),
      ).toBe(true);
    });
  });

  describe('without a filters slot', () => {
    beforeEach(async () => {
      createComponent();
      await resolveQuery(wikiPagesQuery);
    });

    it('renders the total number of pages in the bar above the list', () => {
      expect(wrapper.findByTestId('wiki-pages-list-count').text()).toBe('24 pages');
    });
  });

  describe('when the server does not return a count', () => {
    beforeEach(async () => {
      createComponent();
      await resolveQuery(
        wikiPagesQuery,
        createResponse({ nodes: [createPage('alpha', 'alpha')], count: null }),
      );
    });

    it('does not render the count', () => {
      expect(wrapper.findByTestId('wiki-pages-list-count').exists()).toBe(false);
    });
  });

  describe('when there is one page', () => {
    beforeEach(async () => {
      createComponent();
      await resolveQuery(wikiPagesQuery, secondPageResponse);
    });

    it('renders the count in the singular', () => {
      expect(wrapper.findByTestId('wiki-pages-list-count').text()).toBe('1 page');
    });
  });

  describe('with a row slot', () => {
    beforeEach(async () => {
      createComponent({
        scopedSlots: {
          row: '<li data-testid="custom-row">{{ props.entry.slug }}</li>',
        },
      });
      await resolveQuery(wikiPagesQuery);
    });

    it('renders the slot for each top-level entry instead of the default rows', () => {
      expect(findEntries()).toHaveLength(0);
      expect(wrapper.findAllByTestId('custom-row').wrappers.map((row) => row.text())).toEqual([
        'alpha',
        'docs',
      ]);
    });
  });

  describe('when there are no pages', () => {
    beforeEach(async () => {
      createComponent({ scopedSlots: { empty: '<p data-testid="custom-empty">Empty</p>' } });
      await resolveQuery(wikiPagesQuery, createResponse({ nodes: [] }));
    });

    it('renders the empty slot instead of the list', () => {
      expect(wrapper.findByTestId('custom-empty').exists()).toBe(true);
      expect(wrapper.findByTestId('wiki-pages-list').exists()).toBe(false);
    });

    it('does not render the count and filters bar', () => {
      expect(wrapper.findByTestId('wiki-pages-list-filters').exists()).toBe(false);
    });
  });

  describe('when sorted in descending order', () => {
    beforeEach(async () => {
      createComponent({ sortDirection: 'desc' });
      await resolveQuery(
        wikiPagesQuery,
        createResponse({
          nodes: [
            createPage('docs/usage', 'usage'),
            createPage('docs/setup', 'setup'),
            createPage('alpha', 'alpha'),
          ],
        }),
      );
    });

    it('queries with the descending path sort', () => {
      expect(queryHandler).toHaveBeenCalledWith(expect.objectContaining({ sort: 'PATH_DESC' }));
    });

    it('renders the tree in the order the server returns', () => {
      expect(entrySlugs()).toEqual(['docs', 'alpha']);
      expect(
        findEntries()
          .at(0)
          .props('page')
          .children.map(({ slug }) => slug),
      ).toEqual(['docs/usage', 'docs/setup']);
    });
  });

  describe('when a folder page could be on another page of results', () => {
    beforeEach(async () => {
      createComponent({ sortDirection: 'desc' });
      await resolveQuery(
        wikiPagesQuery,
        createResponse({
          nodes: [createPage('docs/usage', 'usage'), createPage('alpha', 'alpha')],
          hasNextPage: true,
          endCursor: 'MjA=',
        }),
      );
    });

    it('does not know whether the folder has a page', () => {
      expect(findEntries().at(0).props('page')).toMatchObject({ slug: 'docs', hasPage: null });
    });
  });

  describe('when a folder page could be on a previous page of results', () => {
    beforeEach(async () => {
      createComponent();
      await resolveQuery(wikiPagesQuery);
      queryHandler.mockReturnValue(
        createResponse({ nodes: [createPage('docs/upgrade', 'upgrade')] }),
      );
      findPagination().vm.$emit('next');
      await nextTick();
      await resolveQuery(wikiPagesQuery);
    });

    it('does not know whether the folder has a page', () => {
      expect(findEntries().at(0).props('page')).toMatchObject({ slug: 'docs', hasPage: null });
    });
  });

  describe('when the server order differs from the natural sort order', () => {
    beforeEach(async () => {
      createComponent();
      await resolveQuery(
        wikiPagesQuery,
        createResponse({
          nodes: [createPage('page-10', 'page 10'), createPage('page-2', 'page 2')],
        }),
      );
    });

    it('keeps the server order', () => {
      expect(entrySlugs()).toEqual(['page-10', 'page-2']);
    });
  });

  describe('when a directory without its own page has a non-ASCII name', () => {
    beforeEach(async () => {
      createComponent();
      await resolveQuery(
        wikiPagesQuery,
        createResponse({ nodes: [createPage('ñandú/setup', 'setup'), createPage('zulu', 'zulu')] }),
      );
    });

    it('builds the directory path from the wiki base path', () => {
      expect(findEntries().at(0).props('page')).toMatchObject({
        slug: 'ñandú',
        path: '/group/project/-/wikis/%C3%B1and%C3%BA',
      });
    });
  });

  describe('when there is only one page of results', () => {
    beforeEach(async () => {
      createComponent();
      await resolveQuery(wikiPagesQuery, secondPageResponse);
    });

    it('does not render pagination', () => {
      expect(findPagination().exists()).toBe(false);
    });
  });

  describe('when the query fails', () => {
    const error = new Error('Network error');

    beforeEach(async () => {
      jest.spyOn(Sentry, 'captureException');
      createComponent({ scopedSlots: { empty: '<p data-testid="custom-empty">Empty</p>' } });
      await rejectQuery(wikiPagesQuery, error);
    });

    it('reports the error to Sentry', () => {
      expect(Sentry.captureException).toHaveBeenCalledWith(
        expect.objectContaining({ message: expect.stringContaining('Network error') }),
      );
    });

    it('shows an error alert with a Try again action', () => {
      expect(findAlert().text()).toBe('Could not load the wiki pages.');
      expect(findAlert().props('primaryButtonText')).toBe('Try again');
      expect(findEntries()).toHaveLength(0);
    });

    it('does not render the empty slot', () => {
      expect(wrapper.findByTestId('custom-empty').exists()).toBe(false);
    });

    it('does not scroll', () => {
      expect(scrollUp).not.toHaveBeenCalled();
    });

    describe('when selecting Try again', () => {
      beforeEach(async () => {
        findAlert().vm.$emit('primaryAction');
        await nextTick();
      });

      it('shows the loading state', () => {
        expect(findAlert().exists()).toBe(false);
        expect(findLayout().props('loading')).toBe(true);
      });

      it('loads the first page', async () => {
        await resolveQuery(
          wikiPagesQuery,
          createResponse({ nodes: [createPage('alpha', 'alpha')] }),
        );

        expect(entrySlugs()).toEqual(['alpha']);
      });
    });

    describe.each`
      prop               | value          | expectedVariables                       | slug
      ${'filter'}        | ${'TEMPLATES'} | ${{ filter: 'TEMPLATES', after: null }} | ${'templates/alpha'}
      ${'sortDirection'} | ${'desc'}      | ${{ sort: 'PATH_DESC', after: null }}   | ${'alpha'}
    `(
      'when $prop changes and the new query succeeds',
      ({ prop, value, expectedVariables, slug }) => {
        beforeEach(async () => {
          await wrapper.setProps({ [prop]: value });
          await resolveQuery(
            wikiPagesQuery,
            createResponse({ nodes: [createPage(slug, 'alpha')] }),
          );
        });

        it('hides the error alert and renders the pages', () => {
          expect(queryHandler).toHaveBeenLastCalledWith(expect.objectContaining(expectedVariables));
          expect(findAlert().exists()).toBe(false);
          expect(entrySlugs()).toEqual([slug]);
        });
      },
    );
  });

  describe('with an error message', () => {
    beforeEach(async () => {
      createComponent({ props: { errorMessage: 'Could not load the wiki templates.' } });
      await rejectQuery(wikiPagesQuery, new Error('Network error'));
    });

    it('shows the error message in the alert', () => {
      expect(findAlert().text()).toBe('Could not load the wiki templates.');
    });
  });

  describe('with the templates filter', () => {
    beforeEach(async () => {
      createComponent({ props: { filter: 'TEMPLATES' } });
      await resolveQuery(
        wikiPagesQuery,
        createResponse({
          nodes: [
            createPage('templates/bug', 'bug'),
            createPage('templates/issues/feature', 'feature'),
          ],
        }),
      );
    });

    it('queries with the templates filter and without the page details', () => {
      expect(queryHandler).toHaveBeenCalledWith(
        expect.objectContaining({ filter: 'TEMPLATES', withPageDetails: false }),
      );
    });

    it('renders the entries of the templates directory', () => {
      expect(entrySlugs()).toEqual(['templates/bug', 'templates/issues']);
    });

    it('uses the list styles of the templates page', () => {
      expect(findList().classes()).toEqual(
        expect.arrayContaining(['wiki-pages-list', 'content-list']),
      );
    });
  });

  describe('with a list class', () => {
    beforeEach(async () => {
      createComponent({ props: { listClass: 'wiki-templates-list' } });
      await resolveQuery(wikiPagesQuery);
    });

    it('adds the class to the list', () => {
      expect(findList().classes()).toContain('wiki-templates-list');
    });
  });

  describe('with a card title', () => {
    beforeEach(async () => {
      createComponent({
        props: { cardTitle: 'Templates', cardIcon: 'template' },
        scopedSlots: {
          'card-actions': '<button data-testid="custom-card-action" />',
          empty: '<p data-testid="custom-empty">Empty</p>',
        },
      });
      await resolveQuery(
        wikiPagesQuery,
        createResponse({
          nodes: [createPage('alpha', 'alpha')],
          hasNextPage: true,
          endCursor: 'MjA=',
          count: 45,
        }),
      );
    });

    it('renders the card with the title, icon and count', () => {
      expect(findCard().props()).toMatchObject({ title: 'Templates', icon: 'template', count: 45 });
    });

    it('does not render the count bar', () => {
      expect(wrapper.findByTestId('wiki-pages-list-filters').exists()).toBe(false);
    });

    it('renders the card actions in the card', () => {
      expect(
        findCard().find('[data-testid="crud-actions"] [data-testid="custom-card-action"]').exists(),
      ).toBe(true);
    });

    it('renders the list in the card and the pagination outside of it', () => {
      expect(findCard().find('[data-testid="wiki-pages-list"]').exists()).toBe(true);
      expect(findCard().findComponent(GlKeysetPagination).exists()).toBe(false);
      expect(findPagination().exists()).toBe(true);
    });

    describe('when there are no pages', () => {
      beforeEach(async () => {
        await wrapper.setProps({ filter: 'TEMPLATES' });
        await resolveQuery(wikiPagesQuery, createResponse({ nodes: [] }));
      });

      it('renders the empty slot in the card with a zero count', () => {
        expect(findCard().find('[data-testid="custom-empty"]').exists()).toBe(true);
        expect(findCard().props('count')).toBe(0);
      });
    });
  });
});
