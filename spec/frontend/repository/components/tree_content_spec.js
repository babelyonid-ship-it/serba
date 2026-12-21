import { shallowMount } from '@vue/test-utils';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import FilePreview from '~/repository/components/preview/index.vue';
import FileTable from '~/repository/components/table/index.vue';
import TreeContent from 'jh_else_ce/repository/components/tree_content.vue';
import { TREE_PAGE_LIMIT, LOCK_UPDATED_EVENT, i18n } from '~/repository/constants';
import {
  loadCommits,
  reloadCommits,
  isRequested,
  resetRequestedCommits,
} from '~/repository/commits_service';
import eventHub from '~/repository/event_hub';
import createApolloProvider from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import paginatedTreeQuery from 'shared_queries/repository/paginated_tree.query.graphql';
import projectPathQuery from '~/repository/queries/project_path.query.graphql';

import { createAlert } from '~/alert';
import { performanceMarkAndMeasure } from '~/performance/utils';
import { graphQLErrors, paginatedTreeResponseFactory } from '../mock_data';

jest.mock('~/repository/commits_service', () => ({
  loadCommits: jest.fn(() => Promise.resolve()),
  reloadCommits: jest.fn(() => Promise.resolve([])),
  isRequested: jest.fn(),
  resetRequestedCommits: jest.fn(),
}));
jest.mock('~/alert');
jest.mock('~/performance/utils');

describe('Repository table component', () => {
  Vue.use(VueApollo);
  let wrapper;

  const paginatedTreeResponseWithMoreThanLimit = jest
    .fn()
    .mockResolvedValue(paginatedTreeResponseFactory({ numberOfBlobs: TREE_PAGE_LIMIT + 2 }));
  const paginatedTreeQueryResponseHandler = jest
    .fn()
    .mockResolvedValue(paginatedTreeResponseFactory());
  const findFileTable = () => wrapper.findComponent(FileTable);

  const createComponent = ({
    path = '/',
    responseHandler = paginatedTreeQueryResponseHandler,
  } = {}) => {
    const apolloProvider = createApolloProvider([[paginatedTreeQuery, responseHandler]]);

    apolloProvider.clients.defaultClient.cache.writeQuery({
      query: projectPathQuery,
      data: {
        projectPath: path,
      },
    });

    wrapper = shallowMount(TreeContent, {
      apolloProvider,
      propsData: {
        path,
      },
      provide: { refType: 'heads' },
    });
  };

  describe('initial content timing', () => {
    it('waits for content in the DOM before measuring', async () => {
      createComponent();
      await waitForPromises();

      expect(performanceMarkAndMeasure).toHaveBeenCalledWith({
        mark: 'repository-tree-load-start',
        sync: true,
      });
      expect(performanceMarkAndMeasure).not.toHaveBeenCalledWith(
        expect.objectContaining({ mark: 'repository-tree-first-row-rendered' }),
      );

      findFileTable().vm.$emit('row-rendered');

      expect(performanceMarkAndMeasure).toHaveBeenCalledWith({
        mark: 'repository-tree-first-row-rendered',
        measures: [
          { name: 'Repository File List: First row', start: 'repository-tree-load-start' },
        ],
        sync: true,
      });
    });

    describe('when more content arrives', () => {
      let marks;

      beforeEach(async () => {
        createComponent();

        await waitForPromises();

        performanceMarkAndMeasure.mockClear();

        findFileTable().vm.$emit('row-rendered');

        findFileTable().vm.$emit('row-rendered');

        marks = performanceMarkAndMeasure.mock.calls.map(([call]) => call.mark);
      });

      it('keeps the first measurement', () => {
        expect(marks.filter((mark) => mark === 'repository-tree-first-row-rendered')).toHaveLength(
          1,
        );
      });
    });

    it('starts a fresh timing after being recreated for another path', async () => {
      jest.spyOn(performance, 'clearMarks');
      createComponent();
      await waitForPromises();
      findFileTable().vm.$emit('row-rendered');
      performanceMarkAndMeasure.mockClear();
      performance.clearMarks.mockClear();

      wrapper.destroy();
      createComponent({ path: 'another-directory' });
      await waitForPromises();
      expect(performance.clearMarks).toHaveBeenCalledWith('repository-tree-load-start');
      expect(performance.clearMarks).toHaveBeenCalledWith('repository-tree-first-row-rendered');
      expect(performance.clearMarks).toHaveBeenCalledWith('repository-tree-all-rows-rendered');
      expect(performanceMarkAndMeasure).toHaveBeenCalledWith({
        mark: 'repository-tree-load-start',
        sync: true,
      });
      findFileTable().vm.$emit('row-rendered');
      expect(performanceMarkAndMeasure).toHaveBeenCalledWith(
        expect.objectContaining({
          mark: 'repository-tree-first-row-rendered',
          measures: expect.any(Array),
        }),
      );
    });
  });

  describe('full list timing', () => {
    const allRowsMeasure = {
      mark: 'repository-tree-all-rows-rendered',
      measures: [{ name: 'Repository File List: All rows', start: 'repository-tree-load-start' }],
      sync: true,
    };
    const allRowsCalls = () =>
      performanceMarkAndMeasure.mock.calls.filter(
        ([{ mark }]) => mark === 'repository-tree-all-rows-rendered',
      );

    afterEach(() => {
      performanceMarkAndMeasure.mockReset();
    });

    it('measures all rows after the first row renders if fetching finishes first', async () => {
      createComponent();
      await waitForPromises();

      expect(allRowsCalls()).toHaveLength(0);

      findFileTable().vm.$emit('row-rendered');

      expect(performanceMarkAndMeasure.mock.calls.slice(-2).map(([call]) => call.mark)).toEqual([
        'repository-tree-first-row-rendered',
        'repository-tree-all-rows-rendered',
      ]);
    });

    it('measures after the last automatic fetch renders its entries', async () => {
      let resolveLastPage;
      const lastPage = new Promise((resolve) => {
        resolveLastPage = resolve;
      });
      const responseHandler = jest
        .fn()
        .mockResolvedValueOnce(paginatedTreeResponseFactory({ hasNextPage: true }))
        .mockReturnValueOnce(lastPage);
      const renderedEntries = [];
      performanceMarkAndMeasure.mockImplementation(({ mark }) => {
        if (mark !== 'repository-tree-all-rows-rendered') return;
        const { trees, submodules, blobs } = findFileTable().props('entries');
        renderedEntries.push(trees.length + submodules.length + blobs.length);
      });

      createComponent({ responseHandler });
      await waitForPromises();
      findFileTable().vm.$emit('row-rendered');
      expect(allRowsCalls()).toHaveLength(0);

      resolveLastPage(paginatedTreeResponseFactory());
      await waitForPromises();

      expect(responseHandler).toHaveBeenCalledTimes(2);
      expect(allRowsCalls()).toEqual([[allRowsMeasure]]);
      expect(renderedEntries).toEqual([12]);
    });

    describe('when the page limit stops fetching', () => {
      let responseHandler;

      beforeEach(async () => {
        responseHandler = jest
          .fn()
          .mockResolvedValue(
            paginatedTreeResponseFactory({ numberOfBlobs: TREE_PAGE_LIMIT, hasNextPage: true }),
          );
        createComponent({ responseHandler });
        await waitForPromises();
        findFileTable().vm.$emit('row-rendered');
      });

      it('measures the rows loaded so far', () => {
        expect(findFileTable().props('hasMore')).toBe(true);
        expect(allRowsCalls()).toEqual([[allRowsMeasure]]);
      });

      it('leaves out rows loaded with "Show more"', async () => {
        findFileTable().vm.$emit('show-more');
        await waitForPromises();

        expect(responseHandler).toHaveBeenCalledTimes(2);
        expect(allRowsCalls()).toHaveLength(1);
      });
    });

    it('measures an empty list after the last fetch', async () => {
      const responseHandler = jest
        .fn()
        .mockResolvedValue(paginatedTreeResponseFactory({ numberOfBlobs: 0, numberOfTrees: 0 }));
      createComponent({ responseHandler });
      await waitForPromises();

      expect(allRowsCalls()).toEqual([[allRowsMeasure]]);
    });

    describe('when fetching fails', () => {
      beforeEach(async () => {
        createComponent({ responseHandler: jest.fn().mockRejectedValue('Error') });
        await waitForPromises();
      });

      it('does not measure', () => {
        expect(allRowsCalls()).toHaveLength(0);
      });
    });

    describe.each([false, true])('when hasNextPage is %s', (hasNextPage) => {
      let oldFolder;
      let responseHandler;

      beforeEach(async () => {
        let resolveOldFolder;
        responseHandler = jest
          .fn()
          .mockReturnValueOnce(
            new Promise((resolve) => {
              resolveOldFolder = resolve;
            }),
          )
          .mockResolvedValue(paginatedTreeResponseFactory());
        createComponent({ path: 'old-folder', responseHandler });
        await waitForPromises();
        oldFolder = wrapper.vm;
        wrapper.destroy();

        createComponent({ path: 'new-folder' });
        await waitForPromises();
        performanceMarkAndMeasure.mockClear();

        resolveOldFolder(paginatedTreeResponseFactory({ hasNextPage }));
        await waitForPromises();
      });

      it('ignores a destroyed folder response', () => {
        expect(oldFolder.entries).toEqual({ trees: [], submodules: [], blobs: [] });
        expect(responseHandler).toHaveBeenCalledTimes(1);
        expect(allRowsCalls()).toHaveLength(0);
      });
    });

    it('ignores a render callback queued before the folder was destroyed', async () => {
      createComponent();
      await nextTick();

      wrapper.vm.recordAllRowsRendered();
      wrapper.destroy();
      performanceMarkAndMeasure.mockClear();

      await waitForPromises();

      expect(allRowsCalls()).toHaveLength(0);
    });
  });

  describe('when the response has README.md', () => {
    beforeEach(async () => {
      const paginatedTreeResponseWithReadMe = jest
        .fn()
        .mockResolvedValue(paginatedTreeResponseFactory({ numberOfBlobs: 1, blobHasReadme: true }));

      createComponent({ responseHandler: paginatedTreeResponseWithReadMe });

      await nextTick();

      await waitForPromises();
    });

    it('renders file preview', () => {
      expect(wrapper.findComponent(FilePreview).exists()).toBe(true);
    });
  });

  describe('when mounted', () => {
    beforeEach(async () => {
      createComponent();

      await nextTick();
    });

    it('calls tree response handler and resetRequestedCommits', () => {
      expect(paginatedTreeQueryResponseHandler).toHaveBeenCalled();

      expect(resetRequestedCommits).toHaveBeenCalled();
    });
  });

  describe('normalizeData', () => {
    it('normalizes edge nodes', async () => {
      createComponent();

      await nextTick();
      await waitForPromises();

      const [paginatedTreeNode] =
        paginatedTreeResponseFactory().data.project.repository.paginatedTree.nodes;

      const {
        blobs: { nodes: blobs },
        trees: { nodes: trees },
        submodules: { nodes: submodules },
      } = paginatedTreeNode;

      expect(findFileTable().props('entries')).toEqual({
        blobs,
        trees,
        submodules,
      });
    });
  });

  describe('when there is next page', () => {
    it('make sure it has the correct props to filetable', async () => {
      createComponent({ responseHandler: paginatedTreeResponseWithMoreThanLimit });

      await nextTick();
      await waitForPromises();

      expect(findFileTable().props('hasMore')).toBe(true);
    });
  });

  describe('FileTable', () => {
    describe('when "show-more" event is emitted', () => {
      beforeEach(async () => {
        createComponent();
        await nextTick();
        await waitForPromises();
      });

      it('changes hasShowMore to false', async () => {
        findFileTable().vm.$emit('show-more');

        await nextTick();

        expect(findFileTable().props('hasMore')).toBe(false);
      });

      it('triggers the tree responseHandler', () => {
        findFileTable().vm.$emit('show-more');

        expect(paginatedTreeQueryResponseHandler).toHaveBeenCalled();
      });
    });

    describe('"hasMore" props is correctly computed with the limit to 1000 per page', () => {
      it.each`
        totalBlobs | limitReached
        ${500}     | ${false}
        ${900}     | ${false}
        ${1000}    | ${true}
        ${1002}    | ${true}
        ${2000}    | ${true}
      `('is `$limitReached` for `$totalBlobs` entries', async ({ totalBlobs, limitReached }) => {
        const paginatedTreeResponseHandler = jest
          .fn()
          .mockResolvedValue(paginatedTreeResponseFactory({ numberOfBlobs: totalBlobs }));
        createComponent({ responseHandler: paginatedTreeResponseHandler });

        await nextTick();
        await waitForPromises();

        expect(findFileTable().props('hasMore')).toBe(limitReached);
      });
    });
  });

  describe('commit data', () => {
    const path = '';

    it('loads commit data for the nearest page', () => {
      createComponent({ path });
      findFileTable().vm.$emit('row-appear', 49);
      findFileTable().vm.$emit('row-appear', 15);

      expect(isRequested).toHaveBeenCalledWith(49);
      expect(isRequested).toHaveBeenCalledWith(15);

      expect(loadCommits.mock.calls).toEqual([
        ['', path, '', 25, 'heads'],
        ['', path, '', 0, 'heads'],
      ]);
    });

    describe('when a lock is updated', () => {
      const reloadedCommits = [{ fileName: 'file.js', lockLabel: 'Locked by User2' }];

      beforeEach(() => {
        reloadCommits.mockResolvedValue(reloadedCommits);
      });

      it('reloads commit data and passes it to the file table', async () => {
        createComponent({ path });

        eventHub.$emit(LOCK_UPDATED_EVENT, { path: 'some/directory', isLocked: true });
        await waitForPromises();

        expect(reloadCommits).toHaveBeenCalledWith(path, path, '', 'heads');
        expect(findFileTable().props('commits')).toEqual(reloadedCommits);
      });

      describe('when commit columns are hidden', () => {
        beforeEach(async () => {
          window.gon.show_commit_columns = false;

          createComponent({ path });

          await waitForPromises();

          eventHub.$emit(LOCK_UPDATED_EVENT, { path: 'some/directory', isLocked: true });

          await waitForPromises();
        });

        it('does not reload commit data', () => {
          expect(reloadCommits).not.toHaveBeenCalled();
        });
      });

      describe('when destroyed', () => {
        beforeEach(async () => {
          createComponent({ path });

          await waitForPromises();

          wrapper.destroy();

          eventHub.$emit(LOCK_UPDATED_EVENT, { path: 'some/directory', isLocked: true });

          await waitForPromises();
        });

        it('stops listening for lock updates', () => {
          expect(reloadCommits).not.toHaveBeenCalled();
        });
      });
    });
  });

  describe('error handling', () => {
    const gitalyError = { graphQLErrors };
    describe.each`
      error          | message
      ${gitalyError} | ${i18n.gitalyError}
      ${'Error'}     | ${i18n.generalError}
    `('when the graphql error is "$error"', ({ error, message }) => {
      beforeEach(async () => {
        createComponent({ path: '/', responseHandler: jest.fn().mockRejectedValue(error) });
        await waitForPromises();
      });

      it(`shows the message "${message}"`, () => {
        expect(createAlert).toHaveBeenCalledWith({ message, captureError: true });
      });
    });
  });
});
