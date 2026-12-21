import createState from '~/batch_comments/stores/modules/batch_comments/state';
import * as types from '../stores/modules/batch_comments/mutation_types';

const processDraft = (draft) => ({
  isEditing: false,
  editedNote: null,
  ...draft,
  isDraft: true,
});

// Keeps what the page holds locally, like an edit in progress, when the server sends a draft again.
const refreshDraft = (draft, currentDraft = {}) => {
  const { isEditing = false, editedNote = null, publish_errors: publishErrors } = currentDraft;
  return processDraft({ ...draft, isEditing, editedNote, publish_errors: publishErrors });
};

export default {
  [types.ADD_NEW_DRAFT](draft) {
    // A live update can add the draft before the request that created it returns.
    if (this.drafts.some(({ id }) => id === draft.id)) return;

    this.drafts.push(processDraft(draft));
    if (this.drafts.length === 1) {
      this.shouldAnimateReviewButton = true;
    }
  },

  [types.DELETE_DRAFT](draftId) {
    this.drafts = this.drafts.filter((draft) => draft.id !== draftId);
  },

  [types.SET_BATCH_COMMENTS_DRAFTS](drafts) {
    const currentDrafts = new Map(this.drafts.map((draft) => [draft.id, draft]));

    this.drafts = Array.isArray(drafts)
      ? drafts.map((draft) => refreshDraft(draft, currentDrafts.get(draft.id)))
      : [];
  },

  // Replaces the drafts in `ids` with the fetched ones. A requested draft missing from `drafts` is gone.
  [types.UPDATE_DRAFTS]({ ids, drafts }) {
    const requestedIds = new Set(ids);
    const fetchedDrafts = new Map(drafts.map((draft) => [draft.id, draft]));

    const keptDrafts = this.drafts
      .filter(({ id }) => !requestedIds.has(id) || fetchedDrafts.has(id))
      .map((draft) =>
        fetchedDrafts.has(draft.id) ? refreshDraft(fetchedDrafts.get(draft.id), draft) : draft,
      );
    const keptIds = new Set(keptDrafts.map(({ id }) => id));
    const newDrafts = drafts
      .filter(({ id }) => !keptIds.has(id))
      .map((draft) => refreshDraft(draft));

    this.drafts = [...keptDrafts, ...newDrafts];
  },

  [types.REQUEST_PUBLISH_DRAFT](draftId) {
    this.currentlyPublishingDrafts.push(draftId);
  },
  [types.RECEIVE_PUBLISH_DRAFT_SUCCESS](draftId) {
    this.currentlyPublishingDrafts = this.currentlyPublishingDrafts.filter(
      (publishingDraftId) => publishingDraftId !== draftId,
    );
    this.drafts = this.drafts.filter((d) => d.id !== draftId);
  },
  [types.RECEIVE_PUBLISH_DRAFT_ERROR](draftId) {
    this.currentlyPublishingDrafts = this.currentlyPublishingDrafts.filter(
      (publishingDraftId) => publishingDraftId !== draftId,
    );
  },

  [types.REQUEST_PUBLISH_REVIEW]() {
    this.isPublishing = true;
  },
  [types.RECEIVE_PUBLISH_REVIEW_SUCCESS]() {
    this.isPublishing = false;
  },
  [types.RECEIVE_PUBLISH_REVIEW_ERROR]() {
    this.isPublishing = false;
  },
  [types.RECEIVE_DRAFT_UPDATE_SUCCESS](data) {
    const index = this.drafts.findIndex((draft) => draft.id === data.id);

    if (index >= 0) {
      this.drafts.splice(index, 1, processDraft(data));
    }
  },
  [types.CLEAR_DRAFTS]() {
    this.drafts = [];
    this.publishReviewId = null;
  },
  [types.SET_DRAFT_EDITING]({ draftId, isEditing }) {
    const draftIndex = this.drafts.findIndex((draft) => draft.id === draftId);
    const draft = this.drafts[draftIndex];
    this.drafts.splice(draftIndex, 1, { ...draft, isEditing });
  },
  reset() {
    Object.assign(this, createState());
  },
};
