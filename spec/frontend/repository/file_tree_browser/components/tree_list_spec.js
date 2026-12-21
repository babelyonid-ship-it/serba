import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import VueRouter from 'vue-router';
import { cloneDeep } from 'lodash-es';
import { PiniaVuePlugin } from 'pinia';
import { createTestingPinia } from '@pinia/testing';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { useMockIntersectionObserver } from 'helpers/mock_dom_observer';
import TreeList from '~/repository/file_tree_browser/components/tree_list.vue';
import FileTreeSearch from '~/repository/file_tree_browser/components/file_tree_search.vue';
import FileRow from '~/vue_shared/components/file_row.vue';
import createMockApollo from 'helpers/mock_apollo_helper';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import paginatedTreeQuery from 'shared_queries/repository/paginated_tree.query.graphql';
import refQuery from '~/repository/queries/ref.query.graphql';
import blobInfoQuery from 'shared_queries/repository/blob_info.query.graphql';
import FileTreeBrowserToggle from '~/repository/file_tree_browser/components/file_tree_browser_toggle.vue';
import FileTreeBrowserPopover from '~/repository/file_tree_browser/components/file_tree_browser_popover.vue';
import UserCalloutDismisser from '~/vue_shared/components/user_callout_dismisser.vue';
import { makeMockUserCalloutDismisser } from 'helpers/mock_user_callout_dismisser';
import { visitUrl } from '~/lib/utils/url_utility';
import { createAlert } from '~/alert';
import { scrollUp } from '~/lib/utils/scroll_utils';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import { useFileTreeBrowserVisibility } from '~/repository/stores/file_tree_browser_visibility';
import { FTB_FETCH_CONCURRENCY } from '~/repository/constants';
import { useConfigurePathHelpers } from 'helpers/configure_path_helpers';
import { mockResponse } from '../mock_data';

Vue.use(VueApollo);
Vue.use(VueRouter);
Vue.use(PiniaVuePlugin);

jest.mock('~/repository/utils/ref_type', () => ({ getRefType: jest.fn(() => 'MOCK_REF_TYPE') }));
jest.mock('~/lib/utils/url_utility', () => ({
  joinPaths: jest.fn((...args) => args.join('/').replace(/\/+/g, '/')),
  buildURLwithRefType: jest.fn(({ path, refType }) =>
    refType ? `${path}?ref_type=${refType.toLowerCase()}` : path,
  ),
  visitUrl: jest.fn(),
}));
jest.mock('~/alert');
jest.mock('~/lib/utils/dom_utils');
jest.mock('~/lib/utils/scroll_utils');

describe('Tree List', () => {
  let store;
  let wrapper;
  let apolloProvider;
  let pinia;
  let getQueryHandlerSuccess;
  let userCalloutDismissSpy;
  let routerPush;

  const createMockApolloWithRef = (handlers) => {
    const provider = createMockApollo(handlers);
    provider.defaultClient.cache.writeQuery({
      query: refQuery,
      data: { ref: 'main', escapedRef: 'main' },
    });
    return provider;
  };

  const { trigger: triggerIntersection } = useMockIntersectionObserver();
  const triggerIntersectionForAll = () => {
    const listItems = wrapper.element.querySelectorAll('[data-item-id]');
    listItems.forEach((item) => {
      triggerIntersection(item, { entry: { isIntersecting: true } });
    });
  };

  const createComponent = async (apiResponse = mockResponse, options = {}) => {
    getQueryHandlerSuccess = jest.fn().mockResolvedValue(apiResponse);
    userCalloutDismissSpy = jest.fn();
    routerPush = jest.fn();

    apolloProvider = createMockApolloWithRef([
      [paginatedTreeQuery, getQueryHandlerSuccess],
      ...(options.blobQueryHandler ? [[blobInfoQuery, options.blobQueryHandler]] : []),
    ]);
    wrapper = shallowMountExtended(TreeList, {
      apolloProvider,
      global: { plugins: [pinia] },
      propsData: {
        projectPath: 'group/project',
        currentRef: 'main',
        refType: 'heads',
        ...options.propsData,
      },
      directives: options.directives ?? {
        GlHoverLoad: createMockDirective('gl-hover-load'),
      },
      mocks: {
        $router: { push: routerPush },
        $route: { params: {}, $apollo: { query: jest.fn() }, ...options.mocks?.$route },
      },
      stubs: {
        UserCalloutDismisser: makeMockUserCalloutDismisser({
          dismiss: userCalloutDismissSpy,
          shouldShowCallout: options.shouldShowCallout ?? false,
        }),
      },
    });

    await waitForPromises();
    triggerIntersectionForAll();
  };

  beforeEach(() => {
    pinia = createTestingPinia();
    store = useFileTreeBrowserVisibility();
    return createComponent();
  });

  const findFileTreeToggle = () => wrapper.findComponent(FileTreeBrowserToggle);
  const findFileTreeSearch = () => wrapper.findComponent(FileTreeSearch);
  const findTree = () => wrapper.find('[role="tree"]');
  const findHeader = () => wrapper.find('h3');
  const findTreeItems = () => wrapper.findAll('[role="treeitem"]');
  const findFileRows = () => wrapper.findAllComponents(FileRow);
  const findFileRowPlaceholders = () => wrapper.findAll('[data-placeholder-item]');
  const findTreeItemLabels = () =>
    findTreeItems().wrappers.map((item) => item.attributes('aria-label'));
  const findUserCalloutDismisser = () => wrapper.findComponent(UserCalloutDismisser);
  const findFileTreeBrowserPopover = () => wrapper.findComponent(FileTreeBrowserPopover);

  const buildPage = ({ trees = [], blobs = [], hasNextPage = false }) => {
    const response = cloneDeep(mockResponse);
    const { paginatedTree } = response.data.project.repository;
    const [node] = paginatedTree.nodes;
    const [tree] = node.trees.nodes;
    const [blob] = node.blobs.nodes;
    // Apollo caches tree entries by webPath, so each entry needs its own
    const entry = (template, [path, id]) => ({
      ...template,
      id,
      name: path.split('/').at(-1),
      path,
      flatPath: path,
      webPath: path,
    });
    paginatedTree.pageInfo.hasNextPage = hasNextPage;
    node.trees.nodes = trees.map((t) => entry(tree, t));
    node.blobs.nodes = blobs.map((b) => entry(blob, b));
    return response;
  };

  const { bindInternalEventDocument } = useMockInternalEventsTracking();

  it('calls apollo query with correct parameters', () => {
    expect(getQueryHandlerSuccess).toHaveBeenCalledWith({
      projectPath: 'group/project',
      ref: 'main',
      refType: 'MOCK_REF_TYPE',
      path: '/',
      nextPageCursor: '',
      pageSize: 100,
    });
  });

  it('renders the file tree search component', () => {
    expect(findFileTreeSearch().exists()).toBe(true);
  });

  it('renders a title', () => {
    expect(findHeader().text()).toBe('Files');
  });

  it('renders file tree browser toggle', () => {
    expect(findFileTreeToggle().exists()).toBe(true);
  });

  it('passes isAnimating prop to file tree browser toggle', async () => {
    await createComponent(mockResponse, { propsData: { isAnimating: true } });

    expect(findFileTreeToggle().props('isAnimating')).toBe(true);
  });

  it('renders file rows with correct props', () => {
    const fileRows = findFileRows();

    expect(fileRows.at(0).props()).toMatchObject({
      file: {
        id: '/dir_1/dir_2-gid://123-0',
        level: 0,
        name: 'dir_2',
        path: '/dir_1/dir_2',
        routerPath: '/-/tree/main/dir_1/dir_2?ref_type=heads',
        href: 'http://test.host/group/project/-/tree/main/dir_1/dir_2?ref_type=heads',
        type: 'tree',
      },
      level: 0,
    });

    // File row
    expect(fileRows.at(1).props()).toMatchObject({
      file: {
        fileHash: 'abc123',
        id: '/dir_1/file.txt-gid://456-0',
        level: 0,
        mode: '100644',
        name: 'file.txt',
        path: '/dir_1/file.txt',
        routerPath: '/-/blob/main/dir_1/file.txt?ref_type=heads',
        href: 'http://test.host/group/project/-/blob/main/dir_1/file.txt?ref_type=heads',
      },
      level: 0,
    });
  });

  describe('with a relative URL root', () => {
    useConfigurePathHelpers('/gitlab');

    beforeEach(() => createComponent());

    it('includes the relative URL root in file row hrefs', () => {
      const fileRows = findFileRows();

      expect(fileRows.at(0).props('file').href).toBe(
        'http://test.host/gitlab/group/project/-/tree/main/dir_1/dir_2?ref_type=heads',
      );
      expect(fileRows.at(1).props('file').href).toBe(
        'http://test.host/gitlab/group/project/-/blob/main/dir_1/file.txt?ref_type=heads',
      );
    });
  });

  describe('under an organization-scoped URL', () => {
    beforeEach(() => {
      window.gon.organization_path = 'my-org';
      return createComponent();
    });

    afterEach(() => {
      delete window.gon.organization_path;
    });

    // Project paths are not organization scoped. A project in a non-default
    // organization carries the prefix in its own path instead, so it reaches
    // the helper as part of projectPath.
    it('does not nest file row hrefs under the organization', () => {
      expect(findFileRows().at(1).props('file').href).toBe(
        'http://test.host/group/project/-/blob/main/dir_1/file.txt?ref_type=heads',
      );
    });
  });

  describe('when a tree row is clicked', () => {
    beforeEach(async () => {
      const subdirResponse = cloneDeep(mockResponse);
      subdirResponse.data.project.repository.paginatedTree.nodes[0].trees.nodes = [];
      subdirResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
      getQueryHandlerSuccess.mockResolvedValueOnce(subdirResponse);

      findFileRows().at(0).vm.$emit('click-tree');
      await waitForPromises();
    });

    it('fetches directory contents', () => {
      expect(getQueryHandlerSuccess).toHaveBeenLastCalledWith(
        expect.objectContaining({ path: 'dir_1/dir_2' }),
      );
    });

    it.each`
      toggleClose | expectedOpened | description
      ${true}     | ${false}       | ${'collapses'}
      ${false}    | ${true}        | ${'stays expanded'}
    `(
      '$description on a second click with toggleClose: $toggleClose',
      async ({ toggleClose, expectedOpened }) => {
        expect(findFileRows().at(0).props('file').opened).toBe(true);

        if (toggleClose) {
          findFileRows().at(0).vm.$emit('toggle-tree', { stopPropagation: jest.fn() });
        } else {
          findFileRows().at(0).vm.$emit('click-tree');
        }
        await nextTick();

        expect(findFileRows().at(0).props('file').opened).toBe(expectedOpened);
      },
    );
  });

  it('sets aria-setsize and aria-posinset relative to siblings at same level', async () => {
    await createComponent();
    const treeItems = findTreeItems();

    expect(treeItems.at(0).attributes('aria-setsize')).toBe('2');
    expect(treeItems.at(0).attributes('aria-posinset')).toBe('1');

    expect(treeItems.at(1).attributes('aria-setsize')).toBe('2');
    expect(treeItems.at(1).attributes('aria-posinset')).toBe('2');
  });

  describe('when two folders end in the same entry', () => {
    beforeEach(async () => {
      await createComponent(
        buildPage({
          trees: [
            ['a', 'gid://a'],
            ['b', 'gid://b'],
          ],
        }),
      );
      getQueryHandlerSuccess
        .mockResolvedValueOnce(
          buildPage({
            blobs: [
              ['a/one.txt', 'gid://one'],
              ['a/.gitkeep', 'gid://empty'],
            ],
            hasNextPage: true,
          }),
        )
        .mockResolvedValueOnce(
          buildPage({ blobs: [['b/.gitkeep', 'gid://empty']], hasNextPage: true }),
        );

      findFileRows().at(0).vm.$emit('click-tree');
      await waitForPromises();
      findFileRows()
        .wrappers.find((row) => row.props('file').path === '/b')
        .vm.$emit('click-tree');
      await waitForPromises();
    });

    it('counts each show more button within its own folder', () => {
      const showMoreItems = findTreeItems().wrappers.filter((item) =>
        item.attributes('data-item-id').endsWith('gid://empty-show-more'),
      );
      expect(showMoreItems.map((item) => item.attributes('data-item-id'))).toEqual([
        '/a-gid://empty-show-more',
        '/b-gid://empty-show-more',
      ]);
      expect(
        showMoreItems.map((item) => [
          item.attributes('aria-setsize'),
          item.attributes('aria-posinset'),
        ]),
      ).toEqual([
        ['3', '3'],
        ['2', '2'],
      ]);
    });

    it('loads more into the folder of the show more button selected with the keyboard', async () => {
      getQueryHandlerSuccess.mockResolvedValueOnce(
        buildPage({ blobs: [['b/two.txt', 'gid://two']] }),
      );
      findTree().trigger('keydown', { key: 'End' });
      findTree().trigger('keydown', { key: 'Enter' });
      await waitForPromises();

      expect(getQueryHandlerSuccess).toHaveBeenLastCalledWith(
        expect.objectContaining({ path: 'b', nextPageCursor: 'cursor123' }),
      );
    });
  });

  it('renders a gl-hover-load directive on file rows', () => {
    const fileRow = findFileRows().at(0); // tree item (type: 'tree')
    const hoverLoadDirective = getBinding(fileRow.element, 'gl-hover-load');

    expect(hoverLoadDirective).not.toBeUndefined();
    expect(hoverLoadDirective.value).toBeInstanceOf(Function);
  });

  it('renders a gl-hover-load directive on blob rows', () => {
    const fileRow = findFileRows().at(1); // blob item (type: 'blob')
    const hoverLoadDirective = getBinding(fileRow.element, 'gl-hover-load');

    expect(hoverLoadDirective).not.toBeUndefined();
    expect(hoverLoadDirective.value).toBeInstanceOf(Function);
  });

  describe('pagination', () => {
    beforeEach(() => {
      const paginatedResponse = cloneDeep(mockResponse);
      paginatedResponse.data.project.repository.paginatedTree.pageInfo.hasNextPage = true;
      return createComponent(paginatedResponse);
    });

    it('renders a show more button', () => {
      expect(findFileRows().at(2).props('file')).toMatchObject({ isShowMore: true });
    });

    it('counts the show more button as the last sibling', () => {
      expect(findTreeItems().at(2).attributes('aria-setsize')).toBe('3');
      expect(findTreeItems().at(2).attributes('aria-posinset')).toBe('3');
    });

    it('fetches the next page', async () => {
      const secondPageResponse = cloneDeep(mockResponse);
      secondPageResponse.data.project.repository.paginatedTree.nodes[0].trees.nodes = [];
      secondPageResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
      getQueryHandlerSuccess.mockResolvedValueOnce(secondPageResponse);

      const mockFocus = jest.fn();
      const mockEvent = {
        target: {
          closest: jest.fn(() => ({
            previousElementSibling: {
              nextElementSibling: {
                focus: mockFocus,
              },
            },
          })),
        },
      };

      findFileRows().at(2).vm.$emit('show-more', mockEvent);

      await waitForPromises();

      expect(getQueryHandlerSuccess).toHaveBeenCalledWith({
        projectPath: 'group/project',
        ref: 'main',
        refType: 'MOCK_REF_TYPE',
        path: '/',
        nextPageCursor: 'cursor123',
        pageSize: 100,
      });

      expect(mockFocus).toHaveBeenCalled();
    });
  });

  describe('skeleton loader', () => {
    const mockEvent = {
      target: {
        closest: jest.fn(() => ({
          previousElementSibling: {
            nextElementSibling: { focus: jest.fn() },
          },
        })),
      },
    };

    describe('when last item is a file', () => {
      beforeEach(() => {
        const paginatedResponse = cloneDeep(mockResponse);
        paginatedResponse.data.project.repository.paginatedTree.pageInfo.hasNextPage = true;
        return createComponent(paginatedResponse);
      });

      describe('when show more is clicked', () => {
        beforeEach(() => {
          const secondPageResponse = cloneDeep(mockResponse);
          secondPageResponse.data.project.repository.paginatedTree.nodes[0].trees.nodes = [];
          secondPageResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
          getQueryHandlerSuccess.mockResolvedValueOnce(secondPageResponse);

          findFileRows().at(2).vm.$emit('show-more', mockEvent);
        });

        it('shows skeleton item and hides show more button', async () => {
          await nextTick();
          await nextTick();
          triggerIntersectionForAll();
          await nextTick();

          const files = findFileRows().wrappers.map((w) => w.props('file'));
          expect(files.some((f) => f.isSkeleton)).toBe(true);
          expect(files.some((f) => f.isShowMore)).toBe(false);
        });

        it('removes skeleton item after data loads', async () => {
          await waitForPromises();
          triggerIntersectionForAll();
          await nextTick();

          const files = findFileRows().wrappers.map((w) => w.props('file'));
          expect(files.some((f) => f.isSkeleton)).toBe(false);
        });
      });
    });

    describe('when last item is a directory', () => {
      beforeEach(() => {
        const dirResponse = cloneDeep(mockResponse);
        dirResponse.data.project.repository.paginatedTree.pageInfo.hasNextPage = true;
        dirResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
        return createComponent(dirResponse);
      });

      describe('when show more is clicked', () => {
        beforeEach(() => {
          const secondPageResponse = cloneDeep(mockResponse);
          secondPageResponse.data.project.repository.paginatedTree.nodes[0].trees.nodes = [];
          secondPageResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
          getQueryHandlerSuccess.mockResolvedValueOnce(secondPageResponse);

          findFileRows().at(1).vm.$emit('show-more', mockEvent);
        });

        it('shows skeleton item and hides show more button', async () => {
          await nextTick();
          await nextTick();
          triggerIntersectionForAll();
          await nextTick();

          const files = findFileRows().wrappers.map((w) => w.props('file'));
          expect(files.some((f) => f.isSkeleton)).toBe(true);
          expect(files.some((f) => f.isShowMore)).toBe(false);
        });

        it('removes skeleton item after data loads', async () => {
          await waitForPromises();
          triggerIntersectionForAll();
          await nextTick();

          const files = findFileRows().wrappers.map((w) => w.props('file'));
          expect(files.some((f) => f.isSkeleton)).toBe(false);
        });
      });

      it('renders the show more button after the expanded directory contents', async () => {
        const subdirResponse = cloneDeep(mockResponse);
        const [node] = subdirResponse.data.project.repository.paginatedTree.nodes;
        const [blob] = node.blobs.nodes;
        const path = 'dir_1/dir_2/child.txt';
        node.trees.nodes = [];
        node.blobs.nodes = [{ ...blob, path, flatPath: path, webPath: `/${path}` }];
        getQueryHandlerSuccess.mockResolvedValueOnce(subdirResponse);

        findFileRows().at(0).vm.$emit('click-tree');
        await waitForPromises();
        triggerIntersectionForAll();
        await nextTick();

        const files = findFileRows().wrappers.map((w) => w.props('file'));
        expect(files.map((f) => (f.isShowMore ? 'show more' : f.path))).toEqual([
          '/dir_1/dir_2',
          '/dir_1/dir_2/child.txt',
          'show more',
        ]);
      });
    });

    describe('when last item is a submodule', () => {
      beforeEach(() => {
        const subResponse = cloneDeep(mockResponse);
        subResponse.data.project.repository.paginatedTree.pageInfo.hasNextPage = true;
        subResponse.data.project.repository.paginatedTree.nodes[0].trees.nodes = [];
        subResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
        subResponse.data.project.repository.paginatedTree.nodes[0].submodules.nodes = [
          {
            __typename: 'Submodule',
            id: 'gid://Submodule123',
            sha: '1234567890abcdef',
            name: 'submodule-project',
            flatPath: 'submodule-project',
            type: 'commit',
            path: 'submodule-project',
            treeUrl: 'https://example.com/submodule-project',
            webUrl: 'https://example.com/submodule-project',
          },
        ];
        return createComponent(subResponse);
      });

      describe('when show more is clicked', () => {
        beforeEach(() => {
          const secondPageResponse = cloneDeep(mockResponse);
          secondPageResponse.data.project.repository.paginatedTree.nodes[0].trees.nodes = [];
          secondPageResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
          getQueryHandlerSuccess.mockResolvedValueOnce(secondPageResponse);

          findFileRows().at(1).vm.$emit('show-more', mockEvent);
        });

        it('shows skeleton item and hides show more button', async () => {
          await nextTick();
          await nextTick();
          triggerIntersectionForAll();
          await nextTick();

          const files = findFileRows().wrappers.map((w) => w.props('file'));
          expect(files.some((f) => f.isSkeleton)).toBe(true);
          expect(files.some((f) => f.isShowMore)).toBe(false);
        });

        it('removes skeleton item after data loads', async () => {
          await waitForPromises();
          triggerIntersectionForAll();
          await nextTick();

          const files = findFileRows().wrappers.map((w) => w.props('file'));
          expect(files.some((f) => f.isSkeleton)).toBe(false);
        });
      });
    });
  });

  describe('deep path navigation with pagination', () => {
    it('paginates to find directories not on first page', async () => {
      const page1 = cloneDeep(mockResponse);
      page1.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
      page1.data.project.repository.paginatedTree.pageInfo = {
        __typename: 'PageInfo',
        hasNextPage: true,
        startCursor: null,
        endCursor: 'page1_cursor',
      };

      const [treeNode] = mockResponse.data.project.repository.paginatedTree.nodes[0].trees.nodes;
      const page2 = cloneDeep(mockResponse);
      page2.data.project.repository.paginatedTree.nodes[0].trees.nodes = [
        {
          ...treeNode,
          id: 'gid://dir_100',
          name: 'dir_100',
          path: 'dir_100',
          flatPath: 'dir_100',
          webPath: '/dir_100',
        },
      ];

      const [blobNode] = mockResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes;
      const dir100Contents = cloneDeep(mockResponse);
      dir100Contents.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [
        {
          ...blobNode,
          id: 'gid://file',
          name: 'file.txt',
          path: 'dir_100/file.txt',
          flatPath: 'dir_100/file.txt',
          webPath: '/dir_100/file.txt',
        },
      ];

      getQueryHandlerSuccess = jest
        .fn()
        .mockResolvedValueOnce(page1)
        .mockResolvedValueOnce(page2)
        .mockResolvedValueOnce(dir100Contents);

      wrapper = shallowMountExtended(TreeList, {
        apolloProvider: createMockApolloWithRef([[paginatedTreeQuery, getQueryHandlerSuccess]]),
        propsData: { projectPath: 'group/project', currentRef: 'main' },
        mocks: { $route: { params: { path: 'dir_100/file.txt' } } },
        stubs: {
          UserCalloutDismisser: makeMockUserCalloutDismisser({
            shouldShowCallout: true,
          }),
        },
      });

      await waitForPromises();
      expect(getQueryHandlerSuccess.mock.calls.map(([variables]) => variables.path)).toEqual([
        '/',
        '/',
        'dir_100',
      ]);
    });

    it('respects default maxPages limit (5)', async () => {
      getQueryHandlerSuccess.mockReset();

      for (let i = 0; i < 10; i += 1) {
        const page = cloneDeep(mockResponse);
        page.data.project.repository.paginatedTree.pageInfo = {
          __typename: 'PageInfo',
          hasNextPage: i < 9,
          startCursor: null,
          endCursor: `cursor_${i}`,
        };

        page.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
        page.data.project.repository.paginatedTree.nodes[0].trees.nodes = [];
        getQueryHandlerSuccess.mockResolvedValueOnce(page);
      }

      wrapper = shallowMountExtended(TreeList, {
        apolloProvider: createMockApolloWithRef([[paginatedTreeQuery, getQueryHandlerSuccess]]),
        propsData: { projectPath: 'group/project', currentRef: 'main' },
        mocks: { $route: { params: { path: 'dir_99/file.txt' } } },
        stubs: {
          UserCalloutDismisser: makeMockUserCalloutDismisser({
            shouldShowCallout: true,
          }),
        },
      });

      await waitForPromises();
      expect(getQueryHandlerSuccess).toHaveBeenCalledTimes(6); // 1 + 5 pages
    });

    describe('when route changes', () => {
      beforeEach(async () => {
        const treeNode = mockResponse.data.project.repository.paginatedTree.nodes[0];
        const response = cloneDeep(mockResponse);
        response.data.project.repository.paginatedTree.nodes[0].trees.nodes = [
          { ...treeNode.trees.nodes[0], name: 'test_dir', path: 'test_dir', flatPath: 'test_dir' },
        ];

        getQueryHandlerSuccess = jest.fn().mockResolvedValueOnce(response);

        // eslint-disable-next-line no-restricted-properties
        const route = Vue.observable({ params: {} });
        wrapper = shallowMountExtended(TreeList, {
          apolloProvider: createMockApolloWithRef([[paginatedTreeQuery, getQueryHandlerSuccess]]),
          global: { plugins: [pinia] },
          propsData: { projectPath: 'group/project', currentRef: 'main' },
          mocks: { $router: { push: jest.fn() }, $route: route },
          stubs: {
            UserCalloutDismisser: makeMockUserCalloutDismisser({
              shouldShowCallout: true,
            }),
          },
        });
        await waitForPromises();

        route.params = { path: 'test_dir/file.txt' };
        await nextTick();
        await waitForPromises();
      });

      it('expands path ancestors', () => {
        expect(getQueryHandlerSuccess).toHaveBeenCalledWith(
          expect.objectContaining({ path: 'test_dir' }),
        );
      });
    });

    describe('walking the URL path', () => {
      const entry = (path) => ({
        id: `gid://${path}`,
        name: path.split('/').pop(),
        path,
        flatPath: path,
        webPath: `/${path}`,
      });

      const treePage = ({ trees = [], submodules = [], blobs = [] }, pageInfo) => {
        const response = cloneDeep(mockResponse);
        const { paginatedTree } = response.data.project.repository;
        const [node] = paginatedTree.nodes;
        const [treeTemplate] = node.trees.nodes;
        const [blobTemplate] = node.blobs.nodes;
        paginatedTree.pageInfo = { ...paginatedTree.pageInfo, ...pageInfo };
        node.trees.nodes = trees.map((path) => ({ ...treeTemplate, ...entry(path) }));
        node.blobs.nodes = blobs.map((path) => ({ ...blobTemplate, ...entry(path), type: 'blob' }));
        node.submodules.nodes = submodules.map((path) => ({
          __typename: 'Submodule',
          sha: '1234567890abcdef',
          type: 'commit',
          ...entry(path),
          webUrl: `https://example.com/${path}`,
          treeUrl: `https://example.com/${path}`,
        }));
        return response;
      };

      const pages = (count, contentsByPageNumber = {}) =>
        Array.from({ length: count }, (_, index) => contentsByPageNumber[index + 1] || {});

      const serveFolders = (folders) =>
        jest.fn(({ path, nextPageCursor }) => {
          const folderPages = folders[path];
          const pageIndex = Number(nextPageCursor);
          const hasNextPage = pageIndex < folderPages.length - 1;
          return Promise.resolve(
            treePage(folderPages[pageIndex], {
              hasNextPage,
              endCursor: hasNextPage ? String(pageIndex + 1) : '',
            }),
          );
        });

      const requestedPaths = () =>
        getQueryHandlerSuccess.mock.calls.map(([variables]) => variables.path);
      const findSelectedItem = () => wrapper.find('li[aria-selected="true"]');
      const findSelectedPath = () => findSelectedItem().findComponent(FileRow).props('file').path;

      let router;

      const renderWalkResult = async () => {
        await waitForPromises();
        triggerIntersectionForAll();
        await nextTick();
      };

      const mountWithHandler = async (routePath, handler) => {
        getQueryHandlerSuccess = handler;
        router = new VueRouter({
          mode: 'abstract',
          routes: [{ path: '/' }, { path: '/:path(.*)' }],
        });
        await router.push(`/${routePath}`);
        wrapper = shallowMountExtended(TreeList, {
          apolloProvider: createMockApolloWithRef([[paginatedTreeQuery, handler]]),
          global: { plugins: [pinia] },
          router,
          propsData: { projectPath: 'group/project', currentRef: 'main' },
          stubs: {
            UserCalloutDismisser: makeMockUserCalloutDismisser({ shouldShowCallout: false }),
          },
        });
        await waitForPromises();
      };

      const mountAtPath = async (routePath, folders) => {
        await mountWithHandler(routePath, serveFolders(folders));
        await renderWalkResult();
      };

      const navigateTo = async (routePath) => {
        getQueryHandlerSuccess.mockClear();
        await router.push(`/${routePath}`);
        await renderWalkResult();
      };

      describe('when the file is on page 2 of a folder with 4 pages', () => {
        beforeEach(() =>
          mountAtPath('dir/file.txt', {
            '/': pages(1, { 1: { trees: ['dir'] } }),
            dir: pages(4, { 2: { blobs: ['dir/file.txt'] } }),
          }),
        );

        it('stops paging after page 2', () => {
          expect(getQueryHandlerSuccess).toHaveBeenCalledTimes(3);
        });

        it('selects the file row', () => {
          expect(findSelectedItem().findComponent(FileRow).props('file').path).toBe(
            '/dir/file.txt',
          );
        });
      });

      describe('when the file is on page 1', () => {
        beforeEach(() =>
          mountAtPath('dir/file.txt', {
            '/': pages(1, { 1: { trees: ['dir'] } }),
            dir: pages(4, { 1: { blobs: ['dir/file.txt'] } }),
          }),
        );

        it('requests no page after the first and nothing for the file path', () => {
          expect(requestedPaths()).toEqual(['/', 'dir']);
        });
      });

      describe('when the path is a submodule', () => {
        beforeEach(() =>
          mountAtPath('vendor', {
            '/': pages(4, { 2: { submodules: ['vendor'] } }),
          }),
        );

        it('stops paging once the submodule is found', () => {
          expect(requestedPaths()).toEqual(['/', '/']);
        });
      });

      describe.each([
        {
          entryType: 'file',
          routePath: 'dir/file.txt/more',
          folders: {
            '/': pages(1, { 1: { trees: ['dir'] } }),
            dir: pages(2, { 1: { blobs: ['dir/file.txt'] } }),
          },
          expectedPaths: ['/', 'dir'],
        },
        {
          entryType: 'submodule',
          routePath: 'vendor/more',
          folders: { '/': pages(2, { 1: { submodules: ['vendor'] } }) },
          expectedPaths: ['/'],
        },
      ])(
        'when a $entryType is in the middle of the path',
        ({ routePath, folders, expectedPaths }) => {
          beforeEach(() => mountAtPath(routePath, folders));

          it('requests nothing for the segments after it', () => {
            expect(requestedPaths()).toEqual(expectedPaths);
          });
        },
      );

      describe('when the path is missing from a root that has no next page but a cursor', () => {
        beforeEach(() =>
          mountWithHandler(
            'missing.txt',
            jest.fn(() =>
              Promise.resolve(
                treePage({ blobs: ['file.txt'] }, { hasNextPage: false, endCursor: 'last' }),
              ),
            ),
          ),
        );

        it('requests no more root pages', () => {
          expect(requestedPaths()).toEqual(['/']);
        });
      });

      describe('when the path is 21 folders deep', () => {
        const folderPaths = Array.from({ length: 21 }, (_, depth) =>
          Array.from({ length: depth + 1 }, (__, index) => `dir_${index}`).join('/'),
        );

        beforeEach(() => {
          const folders = { '/': pages(1, { 1: { trees: [folderPaths[0]] } }) };
          folderPaths.forEach((folderPath, depth) => {
            folders[folderPath] = pages(1, {
              1: { trees: folderPaths.slice(depth + 1, depth + 2) },
            });
          });
          return mountAtPath(folderPaths.at(-1), folders);
        });

        it('requests only the root', () => {
          expect(requestedPaths()).toEqual(['/']);
        });
      });

      const mountAtDeepPath = ({ rootPageCount }) => {
        const folderPaths = Array.from({ length: 10 }, (_, depth) =>
          Array.from({ length: depth + 1 }, (__, index) => `dir_${index}`).join('/'),
        );
        const folders = { [folderPaths.at(-1)]: pages(1) };
        ['/', ...folderPaths.slice(0, -1)].forEach((parent, depth) => {
          const pageCount = parent === '/' ? rootPageCount : 6;
          folders[parent] = pages(pageCount, { [pageCount]: { trees: [folderPaths[depth]] } });
        });

        return mountAtPath(folderPaths.at(-1), folders);
      };

      describe('when the request limit is reached partway through the pages of a folder', () => {
        beforeEach(() => mountAtDeepPath({ rootPageCount: 1 }));

        it('stops after 30 requests, while paging the fifth folder', () => {
          expect(getQueryHandlerSuccess).toHaveBeenCalledTimes(30);
          expect(requestedPaths().at(-1)).toBe('dir_0/dir_1/dir_2/dir_3/dir_4');
        });
      });

      describe('overlapping and failing walks', () => {
        let heldResponses;

        const changeRoute = async (routePath) => {
          await router.push(`/${routePath}`);
          await waitForPromises();
        };

        const showRows = async () => {
          triggerIntersectionForAll();
          await nextTick();
        };

        const findFileRowByPath = (path) =>
          findFileRows().wrappers.find((fileRow) => fileRow.props('file').path === path);

        const holdResponses = (folders) => {
          const respond = serveFolders(folders);
          heldResponses = [];
          return jest.fn(
            (variables) =>
              new Promise((resolve) => {
                heldResponses.push(() => resolve(respond(variables)));
              }),
          );
        };

        const releaseOldestResponse = async () => {
          heldResponses.shift()();
          await waitForPromises();
        };

        const releaseHeldResponses = async () => {
          if (!heldResponses.length) return;
          await releaseOldestResponse();
          await releaseHeldResponses();
        };

        const serveWithFailedPages = (folders, failedPages) => {
          const respond = serveFolders(folders);
          return jest.fn((variables) =>
            failedPages.includes(`${variables.path} page ${Number(variables.nextPageCursor) + 1}`)
              ? Promise.reject(new Error('Request failed'))
              : respond(variables),
          );
        };

        const oldAndNewPathFolders = {
          '/': pages(1, { 1: { trees: ['a', 'b'] } }),
          a: pages(6, { 6: { trees: ['a/a1'] } }),
          'a/a1': pages(1),
          b: pages(1, { 1: { blobs: ['b/b.txt'] } }),
        };

        describe('when the route changes while a folder of the old path is loading', () => {
          beforeEach(async () => {
            await mountWithHandler('a/a1', holdResponses(oldAndNewPathFolders));
            await releaseOldestResponse();
            await changeRoute('b/b.txt');
            await releaseHeldResponses();
            await showRows();
          });

          it('sends no more requests for the old path', () => {
            expect(requestedPaths()).toEqual(['/', 'a', 'b']);
          });

          it('selects the new target row', () => {
            expect(findSelectedPath()).toBe('/b/b.txt');
          });
        });

        describe('when the route changes to the root while a folder of the old path is loading', () => {
          beforeEach(async () => {
            await mountWithHandler('a/a1', holdResponses(oldAndNewPathFolders));
            await releaseOldestResponse();
            await changeRoute('');
            await releaseHeldResponses();
          });

          it('sends no more requests for the old path', () => {
            expect(requestedPaths()).toEqual(['/', 'a']);
          });
        });

        describe('when the route changes to a path through the page that is loading', () => {
          beforeEach(async () => {
            await mountWithHandler(
              'a/one.txt',
              holdResponses({
                '/': pages(1, { 1: { trees: ['a'] } }),
                a: pages(3, {
                  1: { trees: ['a/a0'] },
                  2: { trees: ['a/a2'] },
                  3: { blobs: ['a/one.txt'] },
                }),
                'a/a2': pages(1, { 1: { blobs: ['a/a2/two.txt'] } }),
              }),
            );
            await releaseOldestResponse();
            await releaseOldestResponse();
            await changeRoute('a/a2/two.txt');
            await releaseHeldResponses();
            await showRows();
          });

          it('waits for that page, then requests the next folder of the new path', () => {
            expect(requestedPaths()).toEqual(['/', 'a', 'a', 'a/a2']);
          });

          it('selects the new target row', () => {
            expect(findSelectedPath()).toBe('/a/a2/two.txt');
          });
        });

        describe('when the route changes to a loaded row while the first walk is loading', () => {
          let scrollIntoView;

          beforeEach(async () => {
            scrollIntoView = jest
              .spyOn(HTMLElement.prototype, 'scrollIntoView')
              .mockImplementation(() => {});
            await mountWithHandler(
              'a/one.txt',
              holdResponses({
                '/': pages(1, { 1: { trees: ['a'], blobs: ['c.txt'] } }),
                a: pages(1, { 1: { blobs: ['a/one.txt'] } }),
              }),
            );
            await releaseOldestResponse();
            await showRows();
            await changeRoute('c.txt');
            await releaseHeldResponses();
            await showRows();
          });

          it('scrolls the new row into view only once', () => {
            expect(scrollIntoView.mock.contexts).toEqual([findSelectedItem().element]);
          });
        });

        describe('when the tree is destroyed while a walk is loading', () => {
          beforeEach(async () => {
            await mountWithHandler('a/a1', holdResponses(oldAndNewPathFolders));
            await releaseOldestResponse();
            wrapper.destroy();
            await releaseHeldResponses();
          });

          it('sends no more requests', () => {
            expect(requestedPaths()).toEqual(['/', 'a']);
          });
        });

        describe('when the route changes while the root page is loading', () => {
          const folderPaths = Array.from({ length: 6 }, (_, depth) =>
            Array.from({ length: depth + 1 }, (__, index) => `dir_${index}`).join('/'),
          );
          const target = folderPaths.at(-1);

          beforeEach(async () => {
            const folders = {
              '/': pages(1, { 1: { trees: ['dir_0'] } }),
              [target]: pages(1),
            };
            folderPaths.slice(0, -1).forEach((folderPath, depth) => {
              folders[folderPath] = pages(6, { 6: { trees: [folderPaths[depth + 1]] } });
            });

            await mountWithHandler('dir_0', holdResponses(folders));
            await changeRoute(target);
            await releaseHeldResponses();
            await showRows();
          });

          it('selects the new target row', () => {
            expect(findSelectedPath()).toBe(`/${target}`);
          });

          it('waits for the root page and still sends 30 requests for the new path', () => {
            const sixPagesOfEachFolder = folderPaths
              .slice(0, -1)
              .flatMap((folderPath) => Array(6).fill(folderPath));

            expect(requestedPaths()).toEqual(['/', ...sixPagesOfEachFolder]);
          });
        });

        describe.each([
          { failure: 'the root page fails', failedPage: '/ page 1', expectedPaths: ['/'] },
          {
            failure: 'a folder on the path fails',
            failedPage: 'dir page 1',
            expectedPaths: ['/', 'dir'],
          },
          {
            failure: 'a later page of a folder fails',
            failedPage: 'dir page 2',
            expectedPaths: ['/', 'dir', 'dir'],
          },
        ])('when $failure', ({ failedPage, expectedPaths }) => {
          beforeEach(() =>
            mountWithHandler(
              'dir/file.txt',
              serveWithFailedPages(
                {
                  '/': pages(1, { 1: { trees: ['dir'] } }),
                  dir: pages(3, { 3: { blobs: ['dir/file.txt'] } }),
                },
                [failedPage],
              ),
            ),
          );

          it('stops the walk at that request', () => {
            expect(requestedPaths()).toEqual(expectedPaths);
          });

          it('shows one alert', () => {
            expect(createAlert).toHaveBeenCalledTimes(1);
          });
        });

        describe('when a folder on the path fails to load', () => {
          beforeEach(async () => {
            await mountWithHandler(
              'dir/file.txt',
              serveWithFailedPages({ '/': pages(1, { 1: { trees: ['dir'] } }) }, ['dir page 1']),
            );
            await showRows();
          });

          it('closes the folder', () => {
            expect(findFileRowByPath('/dir').props('file').opened).toBe(false);
          });

          describe('when the user opens it again', () => {
            beforeEach(async () => {
              getQueryHandlerSuccess.mockClear();
              findFileRowByPath('/dir').vm.$emit('toggle-tree', { stopPropagation: jest.fn() });
              await waitForPromises();
            });

            it('requests it again', () => {
              expect(requestedPaths()).toEqual(['dir']);
            });
          });
        });

        describe('when a folder on the path is not in the ref', () => {
          beforeEach(async () => {
            const respond = serveFolders({ '/': pages(1, { 1: { trees: ['dir'] } }) });
            const noFolder = cloneDeep(mockResponse);
            noFolder.data.project.repository.paginatedTree.nodes = [];
            await mountWithHandler(
              'dir/file.txt',
              jest.fn((variables) =>
                variables.path === 'dir' ? Promise.resolve(noFolder) : respond(variables),
              ),
            );
            await showRows();
          });

          it('closes the folder', () => {
            expect(findFileRowByPath('/dir').props('file').opened).toBe(false);
          });
        });
      });

      describe('scrolling the target row into view', () => {
        let scrollIntoView;

        beforeEach(() => {
          scrollIntoView = jest
            .spyOn(HTMLElement.prototype, 'scrollIntoView')
            .mockImplementation(() => {});
        });

        describe('when the route changes to a row that is not loaded yet', () => {
          beforeEach(async () => {
            await mountAtPath('a/one.txt', {
              '/': pages(1, { 1: { trees: ['a', 'b'] } }),
              a: pages(1, { 1: { blobs: ['a/one.txt'] } }),
              b: pages(1, { 1: { blobs: ['b/two.txt'] } }),
            });
            scrollIntoView.mockClear();
            await navigateTo('b/two.txt');
          });

          it('scrolls the row into view once it loads', () => {
            expect(scrollIntoView.mock.contexts).toEqual([findSelectedItem().element]);
          });
        });

        describe('when the route changes to the project root of a root with more pages', () => {
          beforeEach(async () => {
            await mountAtPath('a/one.txt', {
              '/': pages(2, { 1: { trees: ['a'] } }),
              a: pages(1, { 1: { blobs: ['a/one.txt'] } }),
            });
            scrollIntoView.mockClear();
            await navigateTo('');
          });

          it('does not scroll the tree', () => {
            expect(scrollIntoView).not.toHaveBeenCalled();
          });
        });

        describe.each(['a"b.txt', 'a\\b.txt'])('when the file name is %s', (fileName) => {
          beforeEach(() =>
            mountWithHandler(
              fileName,
              serveFolders({ '/': pages(1, { 1: { blobs: [fileName] } }) }),
            ),
          );

          it('scrolls its row into view', () => {
            expect(scrollIntoView.mock.contexts).toEqual([findSelectedItem().element]);
          });
        });
      });

      describe('when every folder of a deep path needs every page', () => {
        beforeEach(() => mountAtDeepPath({ rootPageCount: 6 }));

        it('stops after 30 requests', () => {
          expect(getQueryHandlerSuccess).toHaveBeenCalledTimes(30);
        });

        it('does not show an alert', () => {
          expect(createAlert).not.toHaveBeenCalled();
        });

        it('leaves no expanded folder without children', () => {
          const items = findTreeItems().wrappers;
          const level = (item) => Number(item?.attributes('aria-level'));
          const expandedItems = items.filter((item) => item.attributes('aria-expanded') === 'true');
          const expandedWithoutChildren = expandedItems.filter(
            (item) => !(level(items[items.indexOf(item) + 1]) > level(item)),
          );

          expect(expandedItems).toHaveLength(4);
          expect(expandedWithoutChildren).toHaveLength(0);
        });
      });

      describe('when the route changes after a walk that reached the request limit', () => {
        const target = 'dir_0/dir_1/dir_2/dir_3/dir_4/dir_5';

        beforeEach(async () => {
          await mountAtDeepPath({ rootPageCount: 1 });
          await navigateTo(target);
        });

        it('requests the pages the new path needs', () => {
          expect(requestedPaths()).toEqual(['dir_0/dir_1/dir_2/dir_3/dir_4', target]);
        });

        it('selects the new target row', () => {
          expect(findSelectedPath()).toBe(`/${target}`);
        });
      });

      describe('when the route changes to a path on a loaded page of a root with more pages', () => {
        beforeEach(async () => {
          await mountAtPath('a/one.txt', {
            '/': pages(2, { 1: { trees: ['a', 'b'] } }),
            a: pages(1, { 1: { blobs: ['a/one.txt'] } }),
            b: pages(1, { 1: { blobs: ['b/two.txt'] } }),
          });
          await navigateTo('b/two.txt');
        });

        it('requests only the folder on the path', () => {
          expect(requestedPaths()).toEqual(['b']);
        });

        it('selects the new target row', () => {
          expect(findSelectedPath()).toBe('/b/two.txt');
        });
      });

      describe('when the route changes to a path on a root page that is not loaded yet', () => {
        beforeEach(async () => {
          await mountAtPath('a/one.txt', {
            '/': pages(2, { 1: { trees: ['a'] }, 2: { trees: ['b'] } }),
            a: pages(1, { 1: { blobs: ['a/one.txt'] } }),
            b: pages(1, { 1: { blobs: ['b/two.txt'] } }),
          });
          await navigateTo('b/two.txt');
        });

        it('requests the next root page and the folder on the path', () => {
          expect(requestedPaths()).toEqual(['/', 'b']);
        });

        it('selects the new target row', () => {
          expect(findSelectedPath()).toBe('/b/two.txt');
        });
      });
    });
  });

  describe('keyboard navigation', () => {
    const mockDir = (items = []) => {
      const response = cloneDeep(mockResponse);
      response.data.project.repository.paginatedTree.nodes[0].trees.nodes = items.filter(
        (i) => !i.sha,
      );
      response.data.project.repository.paginatedTree.nodes[0].blobs.nodes = items.filter(
        (i) => i.sha,
      );
      return response;
    };

    it.each([
      ['ArrowDown', 1],
      ['ArrowUp', 0],
    ])('moves focus with %s key', async (key, expectedIndex) => {
      await createComponent();
      await nextTick();

      const items = findTreeItems();
      findTree().trigger('keydown', { key });
      await nextTick();

      expect(items.at(expectedIndex).attributes('tabindex')).toBe('0');
    });

    it.each(['Enter', ' '])('expands directory with %s key', async (key) => {
      await createComponent();

      const subdirResponse = cloneDeep(mockResponse);
      subdirResponse.data.project.repository.paginatedTree.nodes[0].trees.nodes = [];
      subdirResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
      getQueryHandlerSuccess.mockResolvedValueOnce(subdirResponse);

      findTree().trigger('keydown', { key }); // Trigger keyboard
      await waitForPromises();

      expect(getQueryHandlerSuccess).toHaveBeenLastCalledWith(
        expect.objectContaining({ path: 'dir_1/dir_2' }),
      );
    });

    it.each(['Enter', ' '])('triggers show more with %s key', async (key) => {
      const paginatedResponse = cloneDeep(mockResponse);
      paginatedResponse.data.project.repository.paginatedTree.pageInfo.hasNextPage = true;
      await createComponent(paginatedResponse);

      const secondPageResponse = cloneDeep(mockResponse);
      secondPageResponse.data.project.repository.paginatedTree.nodes[0].trees.nodes = [];
      secondPageResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
      getQueryHandlerSuccess.mockResolvedValueOnce(secondPageResponse);

      findTree().trigger('keydown', { key: 'ArrowDown' });
      findTree().trigger('keydown', { key: 'ArrowDown' });
      await nextTick();

      findTree().trigger('keydown', { key, preventDefault: jest.fn() });
      await waitForPromises();

      expect(getQueryHandlerSuccess).toHaveBeenLastCalledWith(
        expect.objectContaining({ nextPageCursor: 'cursor123' }),
      );
    });

    it.each(['Enter', ' '])('navigates to file with %s key', async (key) => {
      await createComponent();
      await nextTick();

      findTree().trigger('keydown', { key: 'ArrowDown' });
      await nextTick();

      findTree().trigger('keydown', { key });
      await nextTick();

      expect(routerPush).toHaveBeenCalledWith('/-/blob/main/dir_1/file.txt?ref_type=heads');
    });

    describe.each(['Enter', ' '])('with %s key', (key) => {
      describe('when peek is on', () => {
        beforeEach(async () => {
          store.fileTreeBrowserIsPeekOn = true;
          await createComponent();
          await nextTick();
        });

        describe('when the item is a directory', () => {
          beforeEach(async () => {
            const emptyDirectoryResponse = cloneDeep(mockResponse);
            const [emptyDirectory] =
              emptyDirectoryResponse.data.project.repository.paginatedTree.nodes;
            emptyDirectory.trees.nodes = [];
            emptyDirectory.blobs.nodes = [];
            getQueryHandlerSuccess.mockResolvedValue(emptyDirectoryResponse);

            findTree().trigger('keydown', { key });
            await waitForPromises();
          });

          it('does not call resetFileTreeBrowserAllStates', () => {
            expect(store.resetFileTreeBrowserAllStates).not.toHaveBeenCalled();
          });
        });

        describe('when the item is a file', () => {
          beforeEach(async () => {
            findTree().trigger('keydown', { key: 'ArrowDown' });
            await nextTick();

            findTree().trigger('keydown', { key });
            await nextTick();
          });

          it('calls resetFileTreeBrowserAllStates', () => {
            expect(store.resetFileTreeBrowserAllStates).toHaveBeenCalled();
          });
        });
      });

      describe('when peek is off', () => {
        beforeEach(async () => {
          await createComponent();
          await nextTick();

          findTree().trigger('keydown', { key: 'ArrowDown' });
          await nextTick();

          findTree().trigger('keydown', { key });
          await nextTick();
        });

        it('does not call resetFileTreeBrowserAllStates', () => {
          expect(store.resetFileTreeBrowserAllStates).not.toHaveBeenCalled();
        });
      });
    });

    it('does not move focus beyond list boundaries', async () => {
      await createComponent();
      await nextTick();

      const items = findTreeItems();

      findTree().trigger('keydown', { key: 'ArrowUp' });
      await nextTick();
      expect(items.at(0).attributes('tabindex')).toBe('0');

      findTree().trigger('keydown', { key: 'ArrowDown' });
      await nextTick();
      findTree().trigger('keydown', { key: 'ArrowDown' });
      await nextTick();

      expect(items.at(1).attributes('tabindex')).toBe('0');
    });

    it.each([
      ['Home', 'dir_2'],
      ['End', 'file.txt'],
    ])('moves focus to %s item with %s key', async (key, expectedName) => {
      await createComponent();

      findTree().trigger('keydown', { key });
      await nextTick();

      const items = findTreeItems();
      const focusedItem = items.wrappers.find((item) => item.attributes('tabindex') === '0');
      const fileRow = focusedItem.findComponent(FileRow);
      expect(fileRow.props('file').name).toBe(expectedName);
    });

    describe.each`
      modifier  | modifiers
      ${'meta'} | ${{ metaKey: true, ctrlKey: false, altKey: false }}
      ${'ctrl'} | ${{ metaKey: false, ctrlKey: true, altKey: false }}
      ${'alt'}  | ${{ metaKey: false, ctrlKey: false, altKey: true }}
    `('when the $modifier key is pressed', ({ modifiers }) => {
      let activeItemIdBefore;

      beforeEach(async () => {
        const activeItemBefore = findTreeItems().wrappers.find(
          (item) => item.attributes('tabindex') === '0',
        );
        activeItemIdBefore = activeItemBefore?.attributes('data-item-id');

        const event = new KeyboardEvent('keydown', {
          key: 'ArrowDown',
          ...modifiers,
          bubbles: true,
        });

        findTree().element.dispatchEvent(event);
        await waitForPromises();
      });

      it('does not intercept keydown', () => {
        const activeItemAfter = findTreeItems().wrappers.find(
          (item) => item.attributes('tabindex') === '0',
        );

        expect(activeItemAfter.attributes('data-item-id')).toBe(activeItemIdBefore);
      });
    });

    it('expands sibling directories at same level with * key', async () => {
      const response = cloneDeep(mockResponse);
      const treeNode = response.data.project.repository.paginatedTree.nodes[0];
      const baseTree = treeNode.trees.nodes[0];
      treeNode.trees.nodes = [
        {
          ...baseTree,
          id: 'gid://gitlab/Tree/1',
          name: 'dir_1',
          path: 'dir_1',
          flatPath: 'dir_1',
          webPath: '/dir_1',
        },
        {
          ...baseTree,
          id: 'gid://gitlab/Tree/2',
          name: 'dir_2',
          path: 'dir_2',
          flatPath: 'dir_2',
          webPath: '/dir_2',
        },
      ];
      treeNode.blobs.nodes = [];
      await createComponent(response);

      const emptyResponse = cloneDeep(mockResponse);
      emptyResponse.data.project.repository.paginatedTree.nodes[0].trees.nodes = [];
      emptyResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
      getQueryHandlerSuccess.mockResolvedValue(emptyResponse);

      findTree().trigger('keydown', { key: '*' });
      await waitForPromises();

      const fileRows = findFileRows();
      expect(fileRows.at(0).props('file').opened).toBe(true);
      expect(fileRows.at(1).props('file').opened).toBe(true);
      expect(findTreeItems().at(0).attributes('tabindex')).toBe('0');
    });

    describe('* key with many siblings', () => {
      const siblingCount = FTB_FETCH_CONCURRENCY + 2;
      const emptyResponse = cloneDeep(mockResponse);
      emptyResponse.data.project.repository.paginatedTree.nodes[0].trees.nodes = [];
      emptyResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [];
      let pendingResponses;
      const requestedPaths = () =>
        getQueryHandlerSuccess.mock.calls.map(([variables]) => variables.path);
      const findSkeletonRows = () =>
        findFileRows().filter((fileRow) => fileRow.props('file').isSkeleton);
      const resolvePendingResponses = async () => {
        getQueryHandlerSuccess.mockResolvedValue(emptyResponse);
        pendingResponses.forEach(({ resolve }) => resolve());
        await waitForPromises();
      };

      beforeEach(async () => {
        const response = cloneDeep(mockResponse);
        const treeNode = response.data.project.repository.paginatedTree.nodes[0];
        const baseTree = treeNode.trees.nodes[0];
        treeNode.trees.nodes = Array.from({ length: siblingCount }, (_, index) => ({
          ...baseTree,
          id: `gid://gitlab/Tree/${index + 1}`,
          name: `dir_${index + 1}`,
          path: `dir_${index + 1}`,
          flatPath: `dir_${index + 1}`,
          webPath: `/dir_${index + 1}`,
        }));
        treeNode.blobs.nodes = [];
        await createComponent(response);

        pendingResponses = [];
        getQueryHandlerSuccess.mockClear();
        getQueryHandlerSuccess.mockImplementation(
          () =>
            new Promise((resolve, reject) => {
              pendingResponses.push({ resolve: () => resolve(emptyResponse), reject });
            }),
        );

        findTree().trigger('keydown', { key: '*' });
        await waitForPromises();
      });

      it('expands all siblings but fetches only a few at a time', async () => {
        expect(getQueryHandlerSuccess).toHaveBeenCalledTimes(FTB_FETCH_CONCURRENCY);
        expect(findSkeletonRows()).toHaveLength(siblingCount);

        await resolvePendingResponses();

        expect(getQueryHandlerSuccess).toHaveBeenCalledTimes(siblingCount);
        expect(findSkeletonRows()).toHaveLength(0);
      });

      it('starts the next queued sibling as soon as one finishes, top to bottom', async () => {
        expect(requestedPaths()).toEqual(['dir_1', 'dir_2', 'dir_3', 'dir_4']);

        pendingResponses[0].resolve();
        await waitForPromises();

        expect(requestedPaths()).toEqual(['dir_1', 'dir_2', 'dir_3', 'dir_4', 'dir_5']);
      });

      describe('when a queued sibling is collapsed before its turn', () => {
        beforeEach(async () => {
          findFileRows()
            .wrappers.find((fileRow) => fileRow.props('file').name === 'dir_5')
            .vm.$emit('toggle-tree', { stopPropagation: jest.fn() });
          await resolvePendingResponses();
        });

        it('does not fetch it', () => {
          expect(requestedPaths()).toEqual(['dir_1', 'dir_2', 'dir_3', 'dir_4', 'dir_6']);
        });
      });

      describe('when a fetch fails', () => {
        beforeEach(async () => {
          pendingResponses[0].reject(new Error('Request failed'));
          await waitForPromises();
          await resolvePendingResponses();
        });

        it('does not fetch the remaining queued siblings', () => {
          expect(requestedPaths()).toEqual(['dir_1', 'dir_2', 'dir_3', 'dir_4']);
          expect(findSkeletonRows()).toHaveLength(0);
        });

        it('closes the queued siblings so they can be retried', () => {
          const isOpened = (name) =>
            findFileRows()
              .wrappers.find((fileRow) => fileRow.props('file').name === name)
              .props('file').opened;

          expect(isOpened('dir_5')).toBe(false);
          expect(isOpened('dir_6')).toBe(false);
        });
      });

      describe('when the tree is destroyed', () => {
        beforeEach(async () => {
          wrapper.destroy();
          await resolvePendingResponses();
        });

        it('does not fetch queued siblings', () => {
          expect(getQueryHandlerSuccess).toHaveBeenCalledTimes(FTB_FETCH_CONCURRENCY);
        });
      });
    });

    describe('ArrowRight', () => {
      it('opens closed node', async () => {
        await createComponent();
        getQueryHandlerSuccess.mockResolvedValueOnce(mockDir());
        findTree().trigger('keydown', { key: 'ArrowRight' });
        await waitForPromises();

        expect(findFileRows().at(0).props('file').opened).toBe(true);
      });

      it('moves to first child on open node', async () => {
        await createComponent();
        getQueryHandlerSuccess.mockResolvedValueOnce(
          mockDir([
            { id: 'gid://child', name: 'child_dir', path: 'dir_1/dir_2/child_dir', webPath: '...' },
          ]),
        );
        findTree().trigger('keydown', { key: 'ArrowRight' });
        await waitForPromises();
        triggerIntersectionForAll();
        await nextTick();

        findTree().trigger('keydown', { key: 'ArrowRight' });
        await nextTick();

        expect(findTreeItems().at(1).attributes('tabindex')).toBe('0');
      });

      it('does nothing on end node', async () => {
        await createComponent();
        findTree().trigger('keydown', { key: 'ArrowDown' });
        findTree().trigger('keydown', { key: 'ArrowRight' });
        await nextTick();

        expect(findTreeItems().at(1).attributes('tabindex')).toBe('0');
      });
    });

    describe('ArrowLeft', () => {
      it('closes open node', async () => {
        await createComponent();
        getQueryHandlerSuccess.mockResolvedValueOnce(mockDir());
        findTree().trigger('keydown', { key: 'ArrowRight' });
        await waitForPromises();

        findTree().trigger('keydown', { key: 'ArrowLeft' });
        await nextTick();

        expect(findFileRows().at(0).props('file').opened).toBe(false);
      });

      it('moves to parent from child node', async () => {
        await createComponent();
        getQueryHandlerSuccess.mockResolvedValueOnce(
          mockDir([
            { id: 'gid://child', name: 'child_dir', path: 'dir_1/dir_2/child_dir', webPath: '...' },
          ]),
        );
        findTree().trigger('keydown', { key: 'ArrowRight' });
        await waitForPromises();
        triggerIntersectionForAll();
        await nextTick();

        findTree().trigger('keydown', { key: 'ArrowRight' });
        await nextTick();

        expect(findTreeItems().at(1).attributes('tabindex')).toBe('0'); // Verify we're on child

        findTree().trigger('keydown', { key: 'ArrowLeft' });
        await nextTick();

        expect(findTreeItems().at(0).attributes('tabindex')).toBe('0'); // Should be back on parent
      });

      it('does nothing on root node', async () => {
        await createComponent();
        findTree().trigger('keydown', { key: 'ArrowLeft' });
        await nextTick();

        expect(findTreeItems().at(0).attributes('tabindex')).toBe('0');
      });
    });

    describe('letter navigation', () => {
      it.each([
        ['f', 'file.txt', 'moves to next match'],
        ['F', 'file.txt', 'is case-insensitive'],
      ])('pressing "%s" %s', async (key, expectedName) => {
        await createComponent();

        findTree().trigger('keydown', { key });
        await nextTick();

        const focusedItem = findTreeItems().wrappers.find((w) => w.attributes('tabindex') === '0');
        expect(focusedItem.findComponent(FileRow).props('file').name).toBe(expectedName);
      });

      it('wraps around to find match from beginning', async () => {
        await createComponent();

        findTree().trigger('keydown', { key: 'ArrowDown' });
        await nextTick();
        findTree().trigger('keydown', { key: 'd' });
        await nextTick();

        const focusedItem = findTreeItems().wrappers.find((w) => w.attributes('tabindex') === '0');
        expect(focusedItem.findComponent(FileRow).props('file').name).toBe('dir_2');
      });
    });

    describe('RAF throttling', () => {
      beforeEach(() => {
        jest.spyOn(window, 'requestAnimationFrame').mockImplementation((cb) => {
          cb();
          return 1;
        });
        jest.spyOn(window, 'cancelAnimationFrame');
      });

      it('throttles focus operations using requestAnimationFrame', async () => {
        await createComponent();
        await nextTick();

        findTree().trigger('keydown', { key: 'ArrowDown' });
        await nextTick();

        expect(window.requestAnimationFrame).toHaveBeenCalled();
      });

      describe('when navigating rapidly', () => {
        beforeEach(async () => {
          await createComponent();
          await nextTick();

          window.requestAnimationFrame.mockImplementation(() => {
            // Don't execute callback immediately to simulate pending RAF
            return 1;
          });

          findTree().trigger('keydown', { key: 'ArrowDown' });
          findTree().trigger('keydown', { key: 'ArrowDown' });
          findTree().trigger('keydown', { key: 'ArrowDown' });
          await nextTick();
        });

        it('does not schedule multiple RAF callbacks', () => {
          expect(window.requestAnimationFrame).toHaveBeenCalledTimes(1);
        });
      });

      it('cancels pending RAF on component destroy', async () => {
        await createComponent();
        await nextTick();

        window.requestAnimationFrame.mockImplementation(() => 123); // Return a mock RAF ID

        findTree().trigger('keydown', { key: 'ArrowDown' });
        await nextTick();

        wrapper.destroy();

        expect(window.cancelAnimationFrame).toHaveBeenCalledWith(123);
      });

      it('focuses correct item after RAF callback executes', async () => {
        let rafCallback;
        window.requestAnimationFrame.mockImplementation((cb) => {
          rafCallback = cb;
          return 1;
        });

        await createComponent();
        await nextTick();

        const items = findTreeItems();
        const secondItem = items.at(1).element;

        expect(items.at(0).attributes('tabindex')).toBe('0');
        jest.spyOn(secondItem, 'focus');

        findTree().trigger('keydown', { key: 'ArrowDown' });
        await nextTick();

        // Active item ID changed but focus() not called yet (RAF pending)
        expect(items.at(1).attributes('tabindex')).toBe('0');
        expect(secondItem.focus).not.toHaveBeenCalled();

        // Execute the RAF callback
        rafCallback();
        await nextTick();

        // Now focus() should have been called
        expect(secondItem.focus).toHaveBeenCalled();
      });
    });
  });

  describe('Tree toggle', () => {
    it('passes show-tree-toggle="true" prop to all FileRow components', () => {
      findFileRows().wrappers.forEach((fileRow) =>
        expect(fileRow.props('showTreeToggle')).toBe(true),
      );
    });

    describe('when chevron is clicked', () => {
      beforeEach(async () => {
        const subdirResponse = cloneDeep(mockResponse);
        subdirResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [
          {
            id: 'gid://file1',
            name: 'subfile.txt',
            path: 'dir_1/dir_2/subfile.txt',
            sha: 'xyz789',
            webPath: 'dir_1/dir_2/subfile.txt',
          },
        ];
        getQueryHandlerSuccess.mockResolvedValueOnce(subdirResponse);

        const treeFileRow = findFileRows().at(0); // First row is the tree based on mockResponse
        treeFileRow.vm.$emit('click-tree', treeFileRow.props('file').path);

        await waitForPromises();
      });

      it('fetches directory contents', () => {
        expect(getQueryHandlerSuccess).toHaveBeenLastCalledWith(
          expect.objectContaining({ path: 'dir_1/dir_2' }),
        );
      });
    });
  });

  describe('intersection observer', () => {
    it('renders placeholders before intersection and FileRows after', async () => {
      getQueryHandlerSuccess = jest.fn().mockResolvedValue(mockResponse);
      apolloProvider = createMockApolloWithRef([[paginatedTreeQuery, getQueryHandlerSuccess]]);

      wrapper = shallowMountExtended(TreeList, {
        apolloProvider,
        global: { plugins: [pinia] },
        propsData: { projectPath: 'group/project', currentRef: 'main', refType: 'branch' },
        mocks: { $route: { params: {} } },
        stubs: {
          UserCalloutDismisser: makeMockUserCalloutDismisser({
            shouldShowCallout: true,
          }),
        },
      });

      await waitForPromises();
      await nextTick();

      // Before intersection: placeholders only
      expect(findFileRowPlaceholders()).toHaveLength(2);
      expect(findFileRows()).toHaveLength(0);
      expect(findTreeItemLabels()).toEqual(['dir_2', 'file.txt']);

      // After intersection: FileRows rendered
      triggerIntersectionForAll();
      await nextTick();

      expect(findFileRows()).toHaveLength(2);
      expect(findFileRowPlaceholders()).toHaveLength(0);
      expect(findTreeItemLabels()).toEqual([undefined, undefined]);
    });

    describe('when a row leaves the viewport', () => {
      beforeEach(async () => {
        const [firstItem] = wrapper.element.querySelectorAll('[data-item-id]');
        triggerIntersection(firstItem, { entry: { isIntersecting: false } });
        await nextTick();
      });

      it('renders a placeholder again', () => {
        expect(findFileRows()).toHaveLength(1);
        expect(findFileRowPlaceholders()).toHaveLength(1);
      });
    });
  });

  describe('rows across responses', () => {
    let resolveResponse;

    const findRow = (path) =>
      findFileRows().wrappers.find((row) => row.props('file').path === path);
    const findShowMoreRow = () =>
      findFileRows().wrappers.find((row) => row.props('file').isShowMore);
    const findRenderedRows = async () => {
      triggerIntersectionForAll();
      await nextTick();
      return findFileRows().wrappers.map((row) => {
        const { path, isShowMore, isSkeleton } = row.props('file');
        if (isShowMore) return 'show more';
        if (isSkeleton) return 'skeleton';
        return path;
      });
    };
    const findLinks = async () => {
      await findRenderedRows();
      return findFileRows()
        .wrappers.map((row) => row.props('file').href)
        .filter(Boolean);
    };
    const pendingResponse = () =>
      new Promise((resolve) => {
        resolveResponse = resolve;
      });

    beforeEach(async () => {
      // Directive stubs stop setProps from reaching the component in the Vue 3 compat build
      await createComponent(
        buildPage({
          trees: [['a', 'gid://a']],
          blobs: [['one.txt', 'gid://one']],
          hasNextPage: true,
        }),
        { directives: {} },
      );
      getQueryHandlerSuccess.mockImplementationOnce(pendingResponse);
      findRow('/a').vm.$emit('click-tree');
      await nextTick();
    });

    describe('while a folder loads', () => {
      it('marks the folder row open and loading, with a skeleton for its entries', async () => {
        expect(await findRenderedRows()).toEqual(['/a', 'skeleton', '/one.txt', 'show more']);
        expect(findRow('/a').props('file')).toMatchObject({ opened: true, loading: true });
      });
    });

    describe('after the folder loads', () => {
      beforeEach(async () => {
        resolveResponse(buildPage({ blobs: [['a/x.txt', 'gid://x']] }));
        await waitForPromises();
      });

      it('shows its entries and clears the loading state', async () => {
        expect(await findRenderedRows()).toEqual(['/a', '/a/x.txt', '/one.txt', 'show more']);
        expect(findRow('/a').props('file')).toMatchObject({ opened: true, loading: false });
      });

      describe('after the folder is closed', () => {
        beforeEach(() => {
          findRow('/a').vm.$emit('toggle-tree', { stopPropagation: jest.fn() });
          return nextTick();
        });

        it('marks the row closed and hides its entries', async () => {
          expect(await findRenderedRows()).toEqual(['/a', '/one.txt', 'show more']);
          expect(findRow('/a').props('file').opened).toBe(false);
        });
      });

      describe('while the next root page loads', () => {
        beforeEach(() => {
          getQueryHandlerSuccess.mockImplementationOnce(pendingResponse);
          findShowMoreRow().vm.$emit('show-more', { target: { closest: () => null } });
          return nextTick();
        });

        it('replaces the show more row with a skeleton', async () => {
          expect(await findRenderedRows()).toEqual(['/a', '/a/x.txt', '/one.txt', 'skeleton']);
        });

        describe('after the next root page loads', () => {
          beforeEach(async () => {
            resolveResponse(
              buildPage({ trees: [['b', 'gid://b']], blobs: [['two.txt', 'gid://two']] }),
            );
            await waitForPromises();
          });

          it('keeps the loaded rows and adds the new entries in order', async () => {
            expect(await findRenderedRows()).toEqual([
              '/a',
              '/a/x.txt',
              '/b',
              '/one.txt',
              '/two.txt',
            ]);
            expect(findRow('/a').props('file')).toMatchObject({ opened: true, loading: false });
            expect(findRow('/b').props('file')).toMatchObject({ opened: false, loading: false });
          });
        });
      });

      describe.each([
        {
          change: 'the ref type',
          applyChange: () => wrapper.setProps({ refType: 'tags' }),
          links: [
            'http://test.host/group/project/-/tree/main/a?ref_type=tags',
            'http://test.host/group/project/-/blob/main/a/x.txt?ref_type=tags',
            'http://test.host/group/project/-/blob/main/one.txt?ref_type=tags',
          ],
        },
        {
          change: 'the ref',
          applyChange: () => {
            apolloProvider.defaultClient.cache.writeQuery({
              query: refQuery,
              data: { ref: 'v1', escapedRef: 'v1' },
            });
            // In the mock client, a cache write alone does not reach the ref query
            apolloProvider.defaultClient.reFetchObservableQueries();
            return waitForPromises();
          },
          links: [
            'http://test.host/group/project/-/tree/v1/a?ref_type=heads',
            'http://test.host/group/project/-/blob/v1/a/x.txt?ref_type=heads',
            'http://test.host/group/project/-/blob/v1/one.txt?ref_type=heads',
          ],
        },
        {
          change: 'the project path',
          applyChange: () => wrapper.setProps({ projectPath: 'group/other' }),
          links: [
            'http://test.host/group/other/-/tree/main/a?ref_type=heads',
            'http://test.host/group/other/-/blob/main/a/x.txt?ref_type=heads',
            'http://test.host/group/other/-/blob/main/one.txt?ref_type=heads',
          ],
        },
      ])('after $change changes', ({ applyChange, links }) => {
        beforeEach(() => applyChange());

        it('rebuilds the links of the loaded rows', async () => {
          expect(await findLinks()).toEqual(links);
        });
      });
    });
  });

  describe('special character encoding', () => {
    it('correctly encodes special characters in file paths', async () => {
      const specialCharResponse = cloneDeep(mockResponse);
      specialCharResponse.data.project.repository.paginatedTree.nodes[0].blobs.nodes.push({
        __typename: 'Blob',
        id: 'gid://special',
        sha: 'xyz789',
        name: 'file with spaces & special#chars.txt',
        path: 'dir_1/file with spaces & special#chars.txt',
        mode: '100644',
        webPath: '/dir_1/file with spaces & special#chars.txt',
        flatPath: 'dir_1/file with spaces & special#chars.txt',
        type: 'text',
        lfsOid: null,
      });

      await createComponent(specialCharResponse);

      const fileRows = findFileRows();
      expect(fileRows.at(2).props('file')).toMatchObject({
        name: 'file with spaces & special#chars.txt',
        path: '/dir_1/file with spaces & special#chars.txt',
        routerPath:
          '/-/blob/main/dir_1/file%20with%20spaces%20%26%20special%23chars.txt?ref_type=heads',
      });
    });

    it('correctly encodes special characters in directory paths', async () => {
      const specialCharResponse = cloneDeep(mockResponse);
      specialCharResponse.data.project.repository.paginatedTree.nodes[0].trees.nodes.push({
        __typename: 'TreeEntry',
        id: 'gid://special-dir',
        sha: 'def456',
        name: 'dir with spaces & special#chars',
        path: 'dir_1/dir with spaces & special#chars',
        flatPath: 'dir_1/dir with spaces & special#chars',
        type: 'tree',
        webPath: '/root/jerasmus-test-project/-/tree/master/dir_1/dir with spaces & special#chars',
      });

      await createComponent(specialCharResponse);

      expect(findFileRows().at(1).props('file')).toMatchObject({
        name: 'dir with spaces & special#chars',
        path: '/dir_1/dir with spaces & special#chars',
        routerPath: '/-/tree/main/dir_1/dir%20with%20spaces%20%26%20special%23chars?ref_type=heads',
      });
    });
  });

  describe('ref_type preservation in URLs', () => {
    describe('when refType prop is provided', () => {
      beforeEach(() => createComponent());

      it('includes ref_type in router paths', () => {
        const fileRows = findFileRows();

        expect(fileRows.at(0).props('file').routerPath).toBe(
          '/-/tree/main/dir_1/dir_2?ref_type=heads',
        );
        expect(fileRows.at(1).props('file').routerPath).toBe(
          '/-/blob/main/dir_1/file.txt?ref_type=heads',
        );
      });
    });

    describe('when refType prop is empty', () => {
      beforeEach(() => createComponent(mockResponse, { propsData: { refType: '' } }));

      it('excludes ref_type', () => {
        const fileRows = findFileRows();

        expect(fileRows.at(0).props('file').routerPath).toBe('/-/tree/main/dir_1/dir_2');
        expect(fileRows.at(1).props('file').routerPath).toBe('/-/blob/main/dir_1/file.txt');
      });
    });
  });

  describe('submodule handling', () => {
    const webUrl = 'https://example.com/submodule-project';
    beforeEach(async () => {
      const response = cloneDeep(mockResponse);
      response.data.project.repository.paginatedTree.pageInfo.hasNextPage = true;
      response.data.project.repository.paginatedTree.nodes[0].submodules.nodes.push({
        __typename: 'Submodule',
        id: 'gid://Submodule123',
        sha: '1234567890abcdef',
        name: 'submodule-project',
        flatPath: 'submodule-project',
        type: 'commit',
        path: 'submodule-project',
        treeUrl: webUrl,
        webUrl,
      });

      await createComponent(response);
    });

    it('renders submodules with correct properties', () => {
      expect(findFileRows().at(1).props('file')).toMatchObject({
        webUrl,
        submodule: true,
        href: webUrl,
      });
    });

    describe('when the submodule is clicked', () => {
      beforeEach(() => {
        findFileRows().at(1).vm.$emit('click-submodule', webUrl);
      });

      it('navigates to submodule', () => {
        expect(visitUrl).toHaveBeenCalledWith(webUrl);
      });
    });

    it.each(['Enter', ' '])('navigates to submodule with %s key', async (key) => {
      findTree().trigger('keydown', { key: 'ArrowDown' });
      await nextTick();
      findTree().trigger('keydown', { key });

      expect(visitUrl).toHaveBeenCalledWith(webUrl);
    });

    it('sorts content in correct order: directories, submodules, then files', () => {
      const fileRows = findFileRows();

      expect(fileRows.at(0).props('file').path).toBe('/dir_1/dir_2');
      expect(fileRows.at(1).props('file').path).toBe('/submodule-project');
      expect(fileRows.at(2).props('file').path).toBe('/dir_1/file.txt');
    });

    it('renders the show more button after the files', () => {
      expect(findFileRows().at(3).props('file')).toMatchObject({ isShowMore: true });
    });
  });

  describe('file tree browser popover and user callout', () => {
    describe('when `shouldShowCallout` is true', () => {
      beforeEach(async () => {
        await createComponent(mockResponse, { shouldShowCallout: true });
        await waitForPromises();
        await nextTick();
      });

      it('renders UserCalloutDismisser with correct feature-name', () => {
        expect(findUserCalloutDismisser().props('featureName')).toBe('file_tree_browser_popover');
      });

      it('passes targetElement prop to FileTreeBrowserPopover', () => {
        expect(findFileTreeBrowserPopover().props('targetElement')).not.toBeNull();
      });

      describe('when popover emits dismiss event', () => {
        beforeEach(async () => {
          findFileTreeBrowserPopover().vm.$emit('dismiss');
          await nextTick();
        });

        it('calls dismiss', () => {
          expect(userCalloutDismissSpy).toHaveBeenCalled();
        });
      });
    });
  });

  describe('hover preload', () => {
    let getBlobQueryHandlerSuccess;

    beforeEach(async () => {
      getBlobQueryHandlerSuccess = jest.fn().mockResolvedValue({ data: { project: null } });
      await createComponent(mockResponse, { blobQueryHandler: getBlobQueryHandlerSuccess });
    });

    it('preloads folder data on hover over a tree item', async () => {
      const hoverLoadDirective = getBinding(findFileRows().at(0).element, 'gl-hover-load');
      hoverLoadDirective.value();
      await waitForPromises();

      expect(getQueryHandlerSuccess).toHaveBeenCalledWith(
        expect.objectContaining({ path: 'dir_1/dir_2' }),
      );
    });

    it('preloads blob data on hover over a blob item', () => {
      const hoverLoadDirective = getBinding(findFileRows().at(1).element, 'gl-hover-load');
      hoverLoadDirective.value();

      expect(getBlobQueryHandlerSuccess).toHaveBeenCalledWith(
        expect.objectContaining({ filePath: ['dir_1/file.txt'] }),
      );
    });

    it('ignores a failed folder preload', async () => {
      getQueryHandlerSuccess.mockRejectedValueOnce(new Error('fetch error'));
      getBinding(findFileRows().at(0).element, 'gl-hover-load').value();
      await waitForPromises();

      expect(getQueryHandlerSuccess).toHaveBeenCalledWith(
        expect.objectContaining({ path: 'dir_1/dir_2' }),
      );
    });

    it('ignores a failed blob preload', async () => {
      getBlobQueryHandlerSuccess.mockRejectedValueOnce(new Error('fetch error'));
      getBinding(findFileRows().at(1).element, 'gl-hover-load').value();
      await waitForPromises();

      expect(getBlobQueryHandlerSuccess).toHaveBeenCalledWith(
        expect.objectContaining({ filePath: ['dir_1/file.txt'] }),
      );
    });

    it('does not preload on hover over a submodule item', async () => {
      const response = cloneDeep(mockResponse);
      response.data.project.repository.paginatedTree.nodes[0].submodules.nodes.push({
        __typename: 'Submodule',
        id: 'gid://Submodule123',
        sha: '1234567890abcdef',
        name: 'submodule-project',
        flatPath: 'submodule-project',
        type: 'commit',
        path: 'submodule-project',
        treeUrl: 'https://example.com/submodule-project',
        webUrl: 'https://example.com/submodule-project',
      });
      await createComponent(response, { blobQueryHandler: getBlobQueryHandlerSuccess });
      triggerIntersectionForAll();
      await nextTick();

      const callCountBefore = getQueryHandlerSuccess.mock.calls.length;
      const submoduleRow = findFileRows().wrappers.find((w) => w.props('file').submodule);
      const hoverLoadDirective = getBinding(submoduleRow.element, 'gl-hover-load');
      hoverLoadDirective.value();
      await waitForPromises();

      expect(getQueryHandlerSuccess.mock.calls).toHaveLength(callCountBefore);
      expect(getBlobQueryHandlerSuccess).not.toHaveBeenCalled();
    });
  });

  describe('when the callout has been dismissed', () => {
    beforeEach(async () => {
      await createComponent(mockResponse, { shouldShowCallout: false });
      await waitForPromises();
    });

    it('does not render the popover', () => {
      expect(findFileTreeBrowserPopover().exists()).toBe(false);
    });
  });

  describe('when a file is clicked', () => {
    beforeEach(() => {
      findFileRows().at(1).vm.$emit('click-file');
    });

    it('navigates to the file', () => {
      expect(routerPush).toHaveBeenCalledWith('/-/blob/main/dir_1/file.txt?ref_type=heads');
    });
  });

  describe('when peek is off', () => {
    beforeEach(() => {
      store.fileTreeBrowserIsPeekOn = false;
    });

    describe('when a file is clicked', () => {
      beforeEach(() => {
        findFileRows().at(1).vm.$emit('click-file');
      });

      it('does not call resetFileTreeBrowserAllStates', () => {
        expect(store.resetFileTreeBrowserAllStates).not.toHaveBeenCalled();
      });
    });
  });

  describe('when peek is on', () => {
    beforeEach(() => {
      store.fileTreeBrowserIsPeekOn = true;
    });

    describe('when a file is clicked', () => {
      beforeEach(() => {
        findFileRows().at(1).vm.$emit('click-file');
      });

      it('calls resetFileTreeBrowserAllStates', () => {
        expect(store.resetFileTreeBrowserAllStates).toHaveBeenCalled();
      });
    });

    describe('when a directory is clicked', () => {
      beforeEach(() => {
        findFileRows().at(0).vm.$emit('click-file');
      });

      it('does not call resetFileTreeBrowserAllStates', () => {
        expect(store.resetFileTreeBrowserAllStates).not.toHaveBeenCalled();
      });
    });
  });

  describe('when a row is clicked', () => {
    let trackEventSpy;

    beforeEach(async () => {
      ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));

      findFileRows().at(1).vm.$emit('click-row');
      await nextTick();
    });

    it('calls scrollUp', () => {
      expect(scrollUp).toHaveBeenCalled();
    });

    it('tracks event', () => {
      expect(trackEventSpy).toHaveBeenCalledWith(
        'click_file_tree_browser_on_repository_page',
        {},
        undefined,
      );
    });
  });

  describe('when paginatedTree.nodes is empty', () => {
    beforeEach(() => {
      const response = cloneDeep(mockResponse);
      response.data.project.repository.paginatedTree.nodes = [];

      return createComponent(response);
    });

    it('does not throw and renders no tree', () => {
      expect(findTree().exists()).toBe(false);
    });
  });

  it('scrolls element into view on initial load', async () => {
    const scrollIntoViewSpy = jest.fn();
    jest.spyOn(HTMLElement.prototype, 'scrollIntoView').mockImplementation(scrollIntoViewSpy);

    const response = cloneDeep(mockResponse);
    response.data.project.repository.paginatedTree.nodes[0].blobs.nodes = [
      {
        __typename: 'Blob',
        id: 'gid://gitlab/Blob/root1',
        sha: 'abc123',
        name: 'file.txt',
        path: 'file.txt',
        mode: '100644',
        webPath: '/file.txt',
        flatPath: 'file.txt',
        type: 'text',
        lfsOid: null,
      },
    ];

    wrapper = shallowMountExtended(TreeList, {
      apolloProvider: createMockApolloWithRef([
        [paginatedTreeQuery, jest.fn().mockResolvedValueOnce(response)],
      ]),
      global: { plugins: [pinia] },
      propsData: { projectPath: 'group/project', currentRef: 'main', refType: 'heads' },
      mocks: {
        $router: { push: jest.fn() },
        $route: { params: { path: 'file.txt' } },
      },
      stubs: {
        UserCalloutDismisser: makeMockUserCalloutDismisser({ shouldShowCallout: false }),
      },
    });

    await waitForPromises();

    expect(scrollIntoViewSpy).toHaveBeenCalledWith({
      behavior: 'instant',
      block: 'center',
    });
  });
});
