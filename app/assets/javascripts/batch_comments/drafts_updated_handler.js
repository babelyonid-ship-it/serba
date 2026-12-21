import { debounce } from 'lodash-es';
import * as Sentry from '~/sentry/sentry_browser_wrapper';

const REMOVED_ACTIONS = ['deleted', 'published'];

/**
 * Handles `drafts_updated` events from the notes channel. Deleted and published drafts
 * are dropped without a request. Other changes are collected and fetched together after
 * `wait` ms, leaving out drafts this page created itself.
 *
 * @param {Object} batchComments the batch comments store
 * @param {number} wait debounce timeout in ms
 * @returns {Function} receives the event data
 */
export function createDraftsUpdatedHandler(batchComments, wait) {
  const changedDrafts = new Map();

  const refresh = debounce(() => {
    const knownDraftIds = new Set(batchComments.drafts.map(({ id }) => id));
    const ids = [...changedDrafts]
      .filter(([id, action]) => action !== 'created' || !knownDraftIds.has(id))
      .map(([id]) => id);

    changedDrafts.clear();

    if (!ids.length) return;

    batchComments.refreshDrafts(ids).catch((error) => Sentry.captureException(error));
  }, wait);

  return ({ action, draft_ids: draftIds }) => {
    if (REMOVED_ACTIONS.includes(action)) {
      draftIds.forEach((id) => changedDrafts.delete(id));
      batchComments.removeDrafts(draftIds);
      return;
    }

    draftIds.forEach((id) => {
      if (changedDrafts.get(id) !== 'updated') changedDrafts.set(id, action);
    });
    refresh();
  };
}
