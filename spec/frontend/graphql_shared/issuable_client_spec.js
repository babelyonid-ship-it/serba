import { InMemoryCache } from '@apollo/client/core';
import gql from 'graphql-tag';
import { config } from '~/graphql_shared/issuable_client';
import workItemNotesByIidQuery from '~/work_items/graphql/notes/work_item_notes_by_iid.query.graphql';
import { mockWorkItemNotesByIidResponse } from 'ee_else_ce_jest/work_items/mock_data';
import { WORK_ITEM_ID, workItemFeaturesData, workItemFeaturesMergeScenarios } from './mock_data';

const featuresQuery = (widget, selection) => gql`
  query {
    workItem(id: "${WORK_ITEM_ID}") {
      __typename
      id
      features {
        __typename
        ${widget} {
          __typename
          ${selection}
        }
      }
    }
  }
`;

describe('issuable_client cache config', () => {
  describe('WorkItem.features merge', () => {
    let cache;

    beforeEach(() => {
      cache = new InMemoryCache(config.cacheConfig);
    });

    describe.each(workItemFeaturesMergeScenarios)(
      '$widget written by two documents',
      ({ widget, typename, dataSelection, dataValue, partialSelection, partialValue }) => {
        const dataQuery = featuresQuery(widget, dataSelection);
        const partialQuery = featuresQuery(widget, partialSelection);
        const write = (query, value) =>
          cache.writeQuery({ query, data: workItemFeaturesData({ widget, typename, value }) });

        describe('when the partial one writes last', () => {
          beforeEach(() => {
            write(dataQuery, dataValue);
            write(partialQuery, partialValue);
          });

          it('keeps both documents', () => {
            expect(cache.readQuery({ query: dataQuery })).not.toBeNull();
            expect(cache.readQuery({ query: partialQuery })).not.toBeNull();
          });
        });

        describe('when the partial one writes first', () => {
          beforeEach(() => {
            write(partialQuery, partialValue);
            write(dataQuery, dataValue);
          });

          it('keeps both documents', () => {
            expect(cache.readQuery({ query: dataQuery })).not.toBeNull();
            expect(cache.readQuery({ query: partialQuery })).not.toBeNull();
          });
        });

        describe('when the widget arrives as null', () => {
          beforeEach(() => {
            write(dataQuery, dataValue);
            write(partialQuery, null);
          });

          it('replaces the widget, so clearing still works', () => {
            expect(cache.readQuery({ query: partialQuery }).workItem.features[widget]).toBeNull();
          });
        });
      },
    );
  });

  describe('WorkItemWidgetNotes.discussions under WorkItem.features', () => {
    // The variables `work_item_notes.vue` passes, apart from `after`
    const notesVariables = { fullPath: 'group/project', iid: '1' };
    const mockWorkItem = mockWorkItemNotesByIidResponse.data.namespace.workItem;
    const { notes } = mockWorkItem.features;
    // The work item query selects `notes` without `discussions`
    const workItemQuery = featuresQuery('notes', 'type');
    const notesData = (value) =>
      workItemFeaturesData({ widget: 'notes', typename: 'WorkItemWidgetNotes', value });
    const page = (from, to, hasNextPage) => ({
      namespace: {
        __typename: 'Project',
        id: 'gid://gitlab/Project/1',
        workItem: {
          ...mockWorkItem,
          id: WORK_ITEM_ID,
          iid: notesVariables.iid,
          features: {
            ...mockWorkItem.features,
            notes: {
              ...notes,
              discussions: {
                ...notes.discussions,
                pageInfo: { ...notes.discussions.pageInfo, hasNextPage, endCursor: `cursor-${to}` },
                nodes: Array.from({ length: to - from + 1 }, (_, i) => ({
                  ...notes.discussions.nodes[0],
                  id: `gid://gitlab/Discussion/${from + i}`,
                })),
              },
            },
          },
        },
      },
    });

    let cache;

    const writePage = (data, after) =>
      cache.writeQuery({
        query: workItemNotesByIidQuery,
        variables: { ...notesVariables, after },
        data,
      });
    const readDiscussionIds = () =>
      cache
        .readQuery({ query: workItemNotesByIidQuery, variables: notesVariables })
        ?.namespace.workItem.features.notes.discussions.nodes.map(({ id }) => id);

    beforeEach(() => {
      cache = new InMemoryCache(config.cacheConfig);

      writePage(page(1, 15, true));
      writePage(page(16, 30, true), 'cursor-15');
      writePage(page(31, 40, false), 'cursor-30');
    });

    it('concatenates every page of discussions', () => {
      expect(readDiscussionIds()).toHaveLength(40);
    });

    describe('when the work item query is merged in', () => {
      // A work item refetch must be merged in (see `refetchWritePolicy` in work_item_detail.vue):
      // with an overwrite write, Apollo hides `existing` from the `features` merge, which then
      // drops the discussions.
      beforeEach(() => {
        cache.writeQuery({ query: workItemQuery, data: notesData({ type: 'NOTES' }) });
      });

      it('keeps every page of discussions', () => {
        expect(readDiscussionIds()).toHaveLength(40);
      });
    });

    describe('when the work item query overwrites the cache', () => {
      // Apollo's default `refetchWritePolicy`
      beforeEach(() => {
        cache.writeQuery({
          query: workItemQuery,
          data: notesData({ type: 'NOTES' }),
          overwrite: true,
        });
      });

      it('drops the discussions', () => {
        expect(readDiscussionIds()).toBeUndefined();
      });
    });

    describe('when the first page is fetched again', () => {
      beforeEach(() => {
        writePage(page(41, 42, true));
      });

      it('replaces the discussions', () => {
        expect(readDiscussionIds()).toEqual([
          'gid://gitlab/Discussion/41',
          'gid://gitlab/Discussion/42',
        ]);
      });
    });
  });

  describe('WorkItem.features discussion lock', () => {
    const notesVariables = { fullPath: 'group/project', iid: '1' };
    const lockedQuery = featuresQuery('notes', 'type discussionLocked');
    const readDiscussionLocked = (cache) =>
      cache.readQuery({ query: lockedQuery })?.workItem.features.notes.discussionLocked;

    let cache;
    let staleNotesPage;

    beforeEach(() => {
      cache = new InMemoryCache(config.cacheConfig);
      staleNotesPage = mockWorkItemNotesByIidResponse;
      staleNotesPage.data.namespace.workItem.id = WORK_ITEM_ID;

      cache.writeQuery({
        query: lockedQuery,
        data: workItemFeaturesData({
          widget: 'notes',
          typename: 'WorkItemWidgetNotes',
          value: { type: 'NOTES', discussionLocked: true },
        }),
      });
    });

    it('stores the lock state written by the lock mutation', () => {
      expect(readDiscussionLocked(cache)).toBe(true);
    });

    describe('when a stale notes page arrives', () => {
      beforeEach(() => {
        cache.writeQuery({
          query: workItemNotesByIidQuery,
          variables: notesVariables,
          data: staleNotesPage.data,
        });
      });

      it('stores the notes page', () => {
        const notesPage = cache.readQuery({
          query: workItemNotesByIidQuery,
          variables: notesVariables,
        });

        expect(notesPage.namespace.workItem.features.notes.discussions.nodes).toHaveLength(
          staleNotesPage.data.namespace.workItem.features.notes.discussions.nodes.length,
        );
      });

      it('keeps the lock state', () => {
        expect(readDiscussionLocked(cache)).toBe(true);
      });
    });
  });
});
