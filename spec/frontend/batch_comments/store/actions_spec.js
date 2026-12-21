import MockAdapter from 'axios-mock-adapter';
import { createTestingPinia } from '@pinia/testing';
import { TEST_HOST } from 'helpers/test_constants';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import service from '~/batch_comments/services/drafts_service';
import axios from '~/lib/utils/axios_utils';
import { HTTP_STATUS_INTERNAL_SERVER_ERROR, HTTP_STATUS_OK } from '~/lib/utils/http_status';
import { createTestPiniaAction, createCustomGetters } from 'helpers/pinia_helpers';
import { globalAccessorPlugin } from '~/pinia/plugins';
import { useBatchComments } from '~/batch_comments/store';
import { useLegacyDiffs } from '~/diffs/stores/legacy_diffs';
import { useNotes } from '~/notes/store/legacy_notes';
import * as types from '~/batch_comments/stores/modules/batch_comments/mutation_types';

jest.mock('~/alert');

describe('Batch comments store actions', () => {
  let res = {};
  let mock;
  let legacyNotesGetters = {};
  let batchCommentsGetters = {};
  let store;
  let testAction;

  beforeEach(() => {
    mock = new MockAdapter(axios);
    createTestingPinia({
      stubActions: false,
      plugins: [
        createCustomGetters(() => ({
          legacyDiffs: {},
          fileBrowser: {},
          discussions: {},
          legacyNotes: legacyNotesGetters,
          batchComments: batchCommentsGetters,
        })),
        globalAccessorPlugin,
      ],
    });
    useLegacyDiffs();
    useNotes();
    store = useBatchComments();
    testAction = createTestPiniaAction(store);
  });

  afterEach(() => {
    res = {};
    mock.restore();
  });

  describe('saveDraft', () => {
    it('dispatches saveNote on root', () => {
      useNotes().saveNote.mockResolvedValueOnce();
      store.saveDraft({ id: 1 });

      expect(useNotes().saveNote).toHaveBeenCalledWith({ id: 1, isDraft: true });
    });
  });

  describe('addDraftToDiscussion', () => {
    it('commits ADD_NEW_DRAFT if no errors returned', () => {
      res = { id: 1 };
      mock.onAny().reply(HTTP_STATUS_OK, res);

      return testAction(
        store.addDraftToDiscussion,
        { endpoint: TEST_HOST, data: 'test' },
        null,
        [{ type: store[types.ADD_NEW_DRAFT], payload: res }],
        [],
      );
    });

    it('does not commit ADD_NEW_DRAFT if errors returned', () => {
      mock.onAny().reply(HTTP_STATUS_INTERNAL_SERVER_ERROR);

      return store.addDraftToDiscussion({ endpoint: TEST_HOST, data: 'test' }).catch(() => {
        expect(store[types.ADD_NEW_DRAFT]).not.toHaveBeenCalled();
      });
    });
  });

  describe('createNewDraft', () => {
    it('commits ADD_NEW_DRAFT if no errors returned', () => {
      res = { id: 1 };
      mock.onAny().reply(HTTP_STATUS_OK, res);

      return testAction(
        store.createNewDraft,
        { endpoint: TEST_HOST, data: 'test' },
        null,
        [{ type: store[types.ADD_NEW_DRAFT], payload: res }],
        [],
      );
    });

    it('dispatchs addDraftToFile if draft is on file', () => {
      useLegacyDiffs().addDraftToFile.mockResolvedValueOnce();
      res = { id: 1, position: { position_type: 'file' }, file_path: 'index.js' };
      mock.onAny().reply(HTTP_STATUS_OK, res);

      return testAction(
        store.createNewDraft,
        { endpoint: TEST_HOST, data: 'test' },
        null,
        [{ type: store[types.ADD_NEW_DRAFT], payload: res }],
        [{ type: useLegacyDiffs().addDraftToFile, payload: { draft: res, filePath: 'index.js' } }],
      );
    });

    it('does not commit ADD_NEW_DRAFT if errors returned', () => {
      mock.onAny().reply(HTTP_STATUS_INTERNAL_SERVER_ERROR);

      return store.createNewDraft({ endpoint: TEST_HOST, data: 'test' }).catch(() => {
        expect(store[types.ADD_NEW_DRAFT]).not.toHaveBeenCalled();
      });
    });
  });

  describe('deleteDraft', () => {
    beforeEach(() => {
      batchCommentsGetters = {
        getNotesData: {
          draftsDiscardPath: TEST_HOST,
        },
      };
    });

    it('commits DELETE_DRAFT if no errors returned', () => {
      res = { id: 1 };
      mock.onAny().reply(HTTP_STATUS_OK);

      return store.deleteDraft({ id: 1 }).then(() => {
        expect(store[types.DELETE_DRAFT]).toHaveBeenCalledWith(1);
      });
    });

    it('does not commit DELETE_DRAFT if errors returned', () => {
      mock.onAny().reply(HTTP_STATUS_INTERNAL_SERVER_ERROR);

      return store.deleteDraft({ id: 1 }).then(() => {
        expect(store[types.DELETE_DRAFT]).not.toHaveBeenCalled();
      });
    });
  });

  describe('fetchDrafts', () => {
    beforeEach(() => {
      batchCommentsGetters = {
        getNotesData: {
          draftsPath: TEST_HOST,
        },
      };
    });

    it('commits SET_BATCH_COMMENTS_DRAFTS with returned data', () => {
      useNotes().convertToDiscussion.mockResolvedValueOnce();
      store.$patch({ drafts: [{ line_code: '123' }, { line_code: null, discussion_id: '1' }] });
      res = [{ id: 1, discussion_id: '2' }];
      mock.onAny().reply(HTTP_STATUS_OK, res);

      return store.fetchDrafts().then(() => {
        expect(store[types.SET_BATCH_COMMENTS_DRAFTS]).toHaveBeenCalledWith(res);
        expect(useNotes().convertToDiscussion).toHaveBeenCalledWith('2');
      });
    });

    it('clears memoized promise on failure so retries are possible', async () => {
      mock.onAny().reply(HTTP_STATUS_INTERNAL_SERVER_ERROR);

      await expect(store.fetchDrafts()).rejects.toThrow();

      expect(store.fetchDraftsPromise).toBeNull();
    });

    it('only places drafts that are new to the page', async () => {
      store.$patch({ drafts: [{ id: 1, discussion_id: '1' }] });
      mock.onAny().reply(HTTP_STATUS_OK, [
        { id: 1, discussion_id: '1' },
        { id: 2, discussion_id: '2' },
      ]);

      await store.fetchDrafts();

      expect(useNotes().convertToDiscussion).toHaveBeenCalledTimes(1);
      expect(useNotes().convertToDiscussion).toHaveBeenCalledWith('2');
    });
  });

  describe('refreshDrafts', () => {
    beforeEach(() => {
      batchCommentsGetters = {
        getNotesData: {
          draftsPath: TEST_HOST,
        },
      };
      mock.onAny().reply(HTTP_STATUS_OK, [{ id: 1 }, { id: 2 }]);
    });

    it('requests drafts again after the first fetch', async () => {
      await store.fetchDrafts();
      await store.refreshDrafts();

      expect(mock.history.get).toHaveLength(2);
      expect(store.drafts.map(({ id }) => id)).toEqual([1, 2]);
    });

    it('does nothing before the first fetch', async () => {
      await store.refreshDrafts();

      expect(mock.history.get).toHaveLength(0);
    });

    it('fetches and updates only the given drafts', async () => {
      store.$patch({ isDraftsFetched: true, drafts: [{ id: 1 }, { id: 2 }] });
      mock.reset();
      mock.onGet(TEST_HOST).reply(HTTP_STATUS_OK, [
        { id: 2, note: 'new' },
        { id: 3, discussion_id: '3' },
      ]);

      await store.refreshDrafts([2, 3]);

      expect(mock.history.get[0].params).toEqual({ ids: [2, 3] });
      expect(store.drafts.map(({ id }) => id)).toEqual([1, 2, 3]);
      expect(store.drafts[1].note).toBe('new');
      expect(useNotes().convertToDiscussion).toHaveBeenCalledTimes(1);
      expect(useNotes().convertToDiscussion).toHaveBeenCalledWith('3');
    });

    it('starts a refresh only after the previous one finished', async () => {
      const responses = [];
      jest.spyOn(service, 'fetchDrafts').mockImplementation(
        () =>
          new Promise((resolve) => {
            responses.push(resolve);
          }),
      );
      store.$patch({ isDraftsFetched: true });

      const first = store.refreshDrafts([1]);
      const second = store.refreshDrafts([1]);
      await waitForPromises();

      expect(service.fetchDrafts).toHaveBeenCalledTimes(1);

      responses[0]({ data: [{ id: 1, note: 'older' }] });
      await first;
      await waitForPromises();

      expect(service.fetchDrafts).toHaveBeenCalledTimes(2);

      responses[1]({ data: [{ id: 1, note: 'newer' }] });
      await second;

      expect(store.drafts[0].note).toBe('newer');
    });

    it('still runs a refresh after the previous one failed', async () => {
      store.$patch({ isDraftsFetched: true });
      mock.reset();
      mock.onGet(TEST_HOST).replyOnce(HTTP_STATUS_INTERNAL_SERVER_ERROR);
      mock.onGet(TEST_HOST).replyOnce(HTTP_STATUS_OK, [{ id: 1 }]);

      await expect(store.refreshDrafts([1])).rejects.toThrow();
      await store.refreshDrafts([1]);

      expect(store.drafts.map(({ id }) => id)).toEqual([1]);
    });
  });

  describe('removeDrafts', () => {
    it('removes the given drafts', async () => {
      store.$patch({ drafts: [{ id: 1 }, { id: 2 }, { id: 3 }] });

      await store.removeDrafts([1, 3]);

      expect(store.drafts.map(({ id }) => id)).toEqual([2]);
    });

    it('waits for an in-flight refresh so its response cannot add the draft back', async () => {
      let respond;
      jest.spyOn(service, 'fetchDrafts').mockImplementation(
        () =>
          new Promise((resolve) => {
            respond = resolve;
          }),
      );
      store.$patch({ isDraftsFetched: true, drafts: [{ id: 1 }] });

      const refresh = store.refreshDrafts([1]);
      const removal = store.removeDrafts([1]);
      await waitForPromises();

      expect(store.drafts.map(({ id }) => id)).toEqual([1]);

      respond({ data: [{ id: 1, note: 'stale' }] });
      await refresh;
      await removal;

      expect(store.drafts).toEqual([]);
    });
  });

  describe('publishReview', () => {
    beforeEach(() => {
      batchCommentsGetters = {
        getNotesData: { draftsPublishPath: TEST_HOST, discussionsPath: TEST_HOST },
      };
    });

    it('dispatches actions & commits', () => {
      mock.onAny().reply(HTTP_STATUS_OK);

      return store.publishReview().then(() => {
        expect(store[types.REQUEST_PUBLISH_REVIEW]).toHaveBeenCalled();
        expect(store[types.RECEIVE_PUBLISH_REVIEW_SUCCESS]).toHaveBeenCalled();
      });
    });

    it('resolves with the response body', async () => {
      mock.onAny().reply(HTTP_STATUS_OK, { review_id: 5, reviewer_state_error: 'error' });

      await expect(store.publishReview()).resolves.toEqual({
        review_id: 5,
        reviewer_state_error: 'error',
      });
    });

    it('calls service with notes data', () => {
      mock.onAny().reply(HTTP_STATUS_OK);
      jest.spyOn(axios, 'post');

      return store.publishReview({ note: 'test' }).then(() => {
        expect(axios.post.mock.calls[0]).toEqual(['http://test.host', { note: 'test' }]);
      });
    });

    it('dispatches error commits', () => {
      mock.onAny().reply(HTTP_STATUS_INTERNAL_SERVER_ERROR);

      return store.publishReview().catch(() => {
        expect(store[types.REQUEST_PUBLISH_REVIEW]).toHaveBeenCalled();
        expect(store[types.RECEIVE_PUBLISH_REVIEW_ERROR]).toHaveBeenCalled();
      });
    });
  });

  describe('publishReviewInBatches', () => {
    it('publishes draft notes in batches', async () => {
      mock.onAny().reply(HTTP_STATUS_OK);
      jest.spyOn(axios, 'post');

      store.$patch({ drafts: [{ id: 1 }, { id: 2 }] });

      await store.publishReviewInBatches({}, 1);

      expect(axios.post.mock.calls[0]).toEqual([
        'http://test.host',
        { ids: [1], defer_notifications: true },
      ]);
      expect(axios.post.mock.calls[1]).toEqual(['http://test.host', { ids: [2] }]);
      expect(store[types.RECEIVE_PUBLISH_REVIEW_SUCCESS]).toHaveBeenCalled();
    });

    it('resolves with the last batch response body', async () => {
      mock
        .onPost()
        .replyOnce(HTTP_STATUS_OK, { review_id: 5 })
        .onPost()
        .replyOnce(HTTP_STATUS_OK, { review_id: 5, reviewer_state_error: 'error' });

      store.$patch({ drafts: [{ id: 1 }, { id: 2 }] });

      await expect(store.publishReviewInBatches({}, 1)).resolves.toEqual({
        review_id: 5,
        reviewer_state_error: 'error',
        unpublished_drafts: [],
      });
    });

    it('keeps drafts that failed to publish and publishes the remaining batches', async () => {
      mock
        .onPost()
        .replyOnce(HTTP_STATUS_OK, {
          review_id: 5,
          unpublished_drafts: [{ id: 1, errors: ['boom'] }],
        })
        .onPost()
        .replyOnce(HTTP_STATUS_OK, { review_id: 5 })
        .onPost()
        .replyOnce(HTTP_STATUS_OK, {
          review_id: 5,
          unpublished_drafts: [{ id: 3, errors: ['bang'] }],
        });
      jest.spyOn(axios, 'post');

      store.$patch({ drafts: [{ id: 1 }, { id: 2 }, { id: 3 }] });

      await expect(store.publishReviewInBatches({}, 1)).resolves.toEqual({
        review_id: 5,
        unpublished_drafts: [
          { id: 1, errors: ['boom'] },
          { id: 3, errors: ['bang'] },
        ],
      });
      expect(axios.post).toHaveBeenCalledTimes(3);
      expect(store.drafts).toEqual([
        { id: 1, publish_errors: ['boom'] },
        { id: 3, publish_errors: ['bang'] },
      ]);
    });

    describe('when a batch fails', () => {
      beforeEach(() => {
        mock.onPost().replyOnce(HTTP_STATUS_INTERNAL_SERVER_ERROR);
        store.$patch({ drafts: [{ id: 1 }] });
      });

      it('stops publishing', async () => {
        await expect(store.publishReviewInBatches({}, 1)).rejects.toThrow();
        expect(store[types.RECEIVE_PUBLISH_REVIEW_ERROR]).toHaveBeenCalled();
      });
    });

    it('publishes every batch into one review', async () => {
      mock.onAny().reply(HTTP_STATUS_OK, { review_id: 5 });
      jest.spyOn(axios, 'post');

      store.$patch({ drafts: [{ id: 1 }, { id: 2 }, { id: 3 }] });

      await store.publishReviewInBatches({ note: 'Summary' }, 1);

      expect(axios.post.mock.calls.map(([, data]) => data)).toEqual([
        { ids: [1], defer_notifications: true },
        { ids: [2], defer_notifications: true, review_id: 5 },
        { ids: [3], note: 'Summary', review_id: 5 },
      ]);
    });

    describe('when a failed batch is retried', () => {
      it('continues the same review', async () => {
        mock
          .onPost()
          .replyOnce(HTTP_STATUS_OK, { review_id: 5 })
          .onPost()
          .replyOnce(HTTP_STATUS_INTERNAL_SERVER_ERROR)
          .onPost()
          .reply(HTTP_STATUS_OK, { review_id: 5 });
        jest.spyOn(axios, 'post');

        store.$patch({ drafts: [{ id: 1 }, { id: 2 }] });

        await expect(store.publishReviewInBatches({}, 1)).rejects.toThrow();
        await store.publishReviewInBatches({}, 1);

        expect(axios.post.mock.calls.map(([, data]) => data)).toEqual([
          { ids: [1], defer_notifications: true },
          { ids: [2], review_id: 5 },
          { ids: [2], review_id: 5 },
        ]);
        expect(store.publishReviewId).toBeNull();
      });
    });
  });

  describe('updateDraft', () => {
    service.update = jest.fn();
    service.update.mockResolvedValue({ data: { id: 1 } });

    let params;

    beforeEach(() => {
      batchCommentsGetters = {
        getNotesData: {
          draftsPath: TEST_HOST,
        },
      };

      res = { id: 1 };
      mock.onAny().reply(HTTP_STATUS_OK, res);
      params = { note: { id: 1 }, noteText: 'test' };
    });

    it('commits RECEIVE_DRAFT_UPDATE_SUCCESS with returned data', async () => {
      await store.updateDraft(params);
      expect(store[types.RECEIVE_DRAFT_UPDATE_SUCCESS]).toHaveBeenCalledWith({ id: 1 });
    });

    it('does not stringify empty position', async () => {
      await store.updateDraft({ ...params, position: {} });
      expect(service.update.mock.calls[0][1].position).toBeUndefined();
    });

    it('stringifies a non-empty position', async () => {
      const position = { test: true };
      const expectation = JSON.stringify(position);
      await store.updateDraft({ ...params, position });
      expect(service.update.mock.calls[0][1].position).toBe(expectation);
    });

    describe('when updating a draft returns an error', () => {
      const error = 'server error';

      it('rejects the promise', async () => {
        service.update.mockRejectedValue({ response: { data: { errors: error } } });
        await expect(store.updateDraft(params)).rejects.toEqual(
          expect.objectContaining({ response: expect.any(Object) }),
        );
      });
    });
  });

  describe('expandAllDiscussions', () => {
    it('dispatches expandDiscussion for all drafts', () => {
      useNotes().expandDiscussion.mockResolvedValue();
      const state = {
        drafts: [
          {
            discussion_id: '1',
          },
        ],
      };

      return testAction(
        store.expandAllDiscussions,
        null,
        state,
        [],
        [
          {
            type: useNotes().expandDiscussion,
            payload: { discussionId: '1' },
          },
        ],
      );
    });
  });

  describe('scrollToDraft', () => {
    beforeEach(() => {
      window.mrTabs = {
        currentAction: 'notes',
        tabShown: jest.fn(),
      };
    });

    it('scrolls to draft item', () => {
      useLegacyDiffs().setFileCollapsedAutomatically.mockResolvedValueOnce();
      useNotes().expandDiscussion.mockResolvedValueOnce();
      legacyNotesGetters = {
        getDiscussion: () => ({
          id: '1',
          diff_discussion: true,
        }),
      };
      const draft = {
        discussion_id: '1',
        id: '2',
        file_path: 'lib/example.js',
      };

      store.scrollToDraft(draft);

      expect(useLegacyDiffs().setFileCollapsedAutomatically).toHaveBeenCalledWith({
        filePath: draft.file_path,
        collapsed: false,
      });
      expect(useNotes().expandDiscussion).toHaveBeenCalledWith({ discussionId: '1' });
      expect(window.mrTabs.tabShown).toHaveBeenCalledWith('diffs');
    });
  });

  describe('clearDrafts', () => {
    it('commits CLEAR_DRAFTS', () => {
      return testAction(store.clearDrafts, null, null, [{ type: store[types.CLEAR_DRAFTS] }], []);
    });
  });

  describe('discardDrafts', () => {
    beforeEach(() => {
      batchCommentsGetters = {
        getNotesData: { draftsDiscardPath: TEST_HOST },
      };
    });

    it('dispatches actions & commits', async () => {
      mock.onAny().reply(HTTP_STATUS_OK);

      await store.discardDrafts();

      expect(store[types.CLEAR_DRAFTS]).toHaveBeenCalled();
    });

    describe('when server returns an error', () => {
      beforeEach(async () => {
        mock.onAny().reply(HTTP_STATUS_INTERNAL_SERVER_ERROR);
        await store.discardDrafts();
      });

      it('calls createAlert', () => {
        expect(createAlert).toHaveBeenCalledWith({
          error: expect.anything(),
          captureError: true,
          message: 'An error occurred while discarding your review. Please try again.',
        });
      });
    });
  });

  describe('setDrawerOpened', () => {
    it('sets drawerOpened state', () => {
      store.setDrawerOpened(true);
      expect(store.drawerOpened).toBe(true);
    });
  });
});
