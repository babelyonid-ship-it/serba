import {
  readWorkItemConnectionFromColumn,
  readWorkItemFromColumn,
  readWorkItemsFromColumn,
  removeWorkItemFromColumn,
  addWorkItemToColumn,
  adjustWorkItemCountInColumn,
} from '~/work_items/board/graphql/cache_updates';

describe('board cache_updates', () => {
  const query = { fake: 'query' };
  const variables = { fake: 'variables' };
  const workItemA = { id: 'gid://gitlab/WorkItem/1', title: 'A' };
  const workItemB = { id: 'gid://gitlab/WorkItem/2', title: 'B' };
  const workItemC = { id: 'gid://gitlab/WorkItem/3', title: 'C' };

  const buildRestData = (nodes, pageInfo) => ({
    restWorkItems: { nodes, ...(pageInfo ? { pageInfo } : {}) },
  });

  const buildCountData = (count) => ({
    namespace: {
      workItems: {
        ...(typeof count === 'number' ? { timeLimitedCount: count } : {}),
      },
    },
  });

  // Minimal cache stub that just holds a single "row" of data and lets the
  // helpers exercise both read and updateQuery flows.
  const createCache = (initialData) => {
    let stored = initialData;
    return {
      readQuery: jest.fn(() => stored),
      updateQuery: jest.fn((_options, updater) => {
        const result = updater(stored);
        if (result !== undefined) {
          stored = result;
        }
      }),
      getStored: () => stored,
    };
  };

  describe('column helpers', () => {
    describe('readWorkItemFromColumn', () => {
      it('returns a deep clone of the matching node', () => {
        const cache = createCache(buildRestData([workItemA, workItemB]));

        const result = readWorkItemFromColumn({
          cache,
          query,
          variables,
          workItemId: workItemA.id,
        });

        expect(result).toEqual(workItemA);
        expect(result).not.toBe(workItemA);
      });

      describe('when the item is not present', () => {
        let result;

        beforeEach(() => {
          const cache = createCache(buildRestData([workItemA]));
          result = readWorkItemFromColumn({
            cache,
            query,
            variables,
            workItemId: workItemB.id,
          });
        });

        it('returns null', () => {
          expect(result).toBeNull();
        });
      });

      describe('when the connection is missing', () => {
        let result;

        beforeEach(() => {
          const cache = createCache({});
          result = readWorkItemFromColumn({
            cache,
            query,
            variables,
            workItemId: workItemA.id,
          });
        });

        it('returns null', () => {
          expect(result).toBeNull();
        });
      });
    });

    describe('readWorkItemConnectionFromColumn', () => {
      it('returns the connection, including pageInfo', () => {
        const pageInfo = { hasNextPage: true };
        const cache = createCache(buildRestData([workItemA, workItemB], pageInfo));

        const result = readWorkItemConnectionFromColumn({ cache, query, variables });

        expect(result).toEqual({ nodes: [workItemA, workItemB], pageInfo });
      });

      describe('when the connection is missing', () => {
        let result;

        beforeEach(() => {
          const cache = createCache({});
          result = readWorkItemConnectionFromColumn({ cache, query, variables });
        });

        it('returns null', () => {
          expect(result).toBeNull();
        });
      });
    });

    describe('readWorkItemsFromColumn', () => {
      it('returns the connection nodes', () => {
        const cache = createCache(buildRestData([workItemA, workItemB]));

        const result = readWorkItemsFromColumn({ cache, query, variables });

        expect(result).toEqual([workItemA, workItemB]);
      });

      describe('when the connection is missing', () => {
        let result;

        beforeEach(() => {
          const cache = createCache({});
          result = readWorkItemsFromColumn({ cache, query, variables });
        });

        it('returns an empty array', () => {
          expect(result).toEqual([]);
        });
      });
    });

    describe('removeWorkItemFromColumn', () => {
      it('removes the matching node from the connection', () => {
        const cache = createCache(buildRestData([workItemA, workItemB]));

        removeWorkItemFromColumn({
          cache,
          query,
          variables,
          workItemId: workItemA.id,
        });

        expect(cache.getStored().restWorkItems.nodes).toEqual([workItemB]);
      });

      describe('when the connection is missing', () => {
        let cache;

        beforeEach(() => {
          cache = createCache({});
          removeWorkItemFromColumn({
            cache,
            query,
            variables,
            workItemId: workItemA.id,
          });
        });

        it('is a no-op', () => {
          expect(cache.getStored()).toEqual({});
        });
      });
    });

    describe('addWorkItemToColumn', () => {
      it('inserts the work item at the given index', () => {
        const cache = createCache(buildRestData([workItemA, workItemC]));

        addWorkItemToColumn({
          cache,
          query,
          variables,
          workItem: workItemB,
          index: 1,
        });

        expect(cache.getStored().restWorkItems.nodes).toEqual([workItemA, workItemB, workItemC]);
      });

      it('does not insert duplicates', () => {
        const cache = createCache(buildRestData([workItemA, workItemB]));

        addWorkItemToColumn({
          cache,
          query,
          variables,
          workItem: workItemA,
          index: 0,
        });

        expect(cache.getStored().restWorkItems.nodes).toEqual([workItemA, workItemB]);
      });

      it('runs patchCard on the cloned inserted node', () => {
        const cache = createCache(buildRestData([workItemA]));
        const patchCard = jest.fn((node) => {
          // eslint-disable-next-line no-param-reassign
          node.title = 'patched';
        });

        addWorkItemToColumn({
          cache,
          query,
          variables,
          workItem: workItemB,
          index: 1,
          patchCard,
        });

        expect(patchCard).toHaveBeenCalledTimes(1);
        expect(cache.getStored().restWorkItems.nodes[1]).toEqual({
          ...workItemB,
          title: 'patched',
        });
        // The original object is not mutated.
        expect(workItemB.title).toBe('B');
      });

      describe('when the connection is missing', () => {
        let cache;

        beforeEach(() => {
          cache = createCache({});
          addWorkItemToColumn({
            cache,
            query,
            variables,
            workItem: workItemA,
            index: 0,
          });
        });

        it('is a no-op', () => {
          expect(cache.getStored()).toEqual({});
        });
      });
    });
  });

  // The count-only query is a regular GraphQL query, so its cache entry always
  // lives at namespace.workItems.timeLimitedCount regardless of the REST API flag.
  describe('adjustWorkItemCountInColumn', () => {
    it('increments the count by delta', () => {
      const cache = createCache(buildCountData(5));

      adjustWorkItemCountInColumn({ cache, query, variables, delta: 2 });

      expect(cache.getStored().namespace.workItems.timeLimitedCount).toBe(7);
    });

    describe('when delta would drop it below zero', () => {
      let cache;

      beforeEach(() => {
        cache = createCache(buildCountData(1));
        adjustWorkItemCountInColumn({ cache, query, variables, delta: -5 });
      });

      it('clamps the count to zero', () => {
        expect(cache.getStored().namespace.workItems.timeLimitedCount).toBe(0);
      });
    });

    describe('when count is not a number', () => {
      let cache;

      beforeEach(() => {
        cache = createCache(buildCountData());
        adjustWorkItemCountInColumn({ cache, query, variables, delta: 1 });
      });

      it('is a no-op', () => {
        expect(cache.getStored().namespace.workItems.timeLimitedCount).toBeUndefined();
      });
    });

    it('leaves a count that exceeded the time limit unknown', () => {
      const cache = createCache({ namespace: { workItems: { timeLimitedCount: null } } });

      adjustWorkItemCountInColumn({ cache, query, variables, delta: 1 });

      expect(cache.getStored().namespace.workItems.timeLimitedCount).toBeNull();
    });

    it('leaves a capped count alone', () => {
      const cache = createCache(buildCountData(1001));
      const cappedVariables = { ...variables, countLimit: 1000 };

      adjustWorkItemCountInColumn({ cache, query, variables: cappedVariables, delta: -1 });

      expect(cache.getStored().namespace.workItems.timeLimitedCount).toBe(1001);
    });

    it('adjusts a count at the limit, so the header can tip over to the capped label', () => {
      const cache = createCache(buildCountData(1000));
      const cappedVariables = { ...variables, countLimit: 1000 };

      adjustWorkItemCountInColumn({ cache, query, variables: cappedVariables, delta: 1 });

      expect(cache.getStored().namespace.workItems.timeLimitedCount).toBe(1001);
    });

    describe('with totals', () => {
      const cappedVariables = { ...variables, countLimit: 1000 };
      const buildTotalsData = (totals) => ({
        namespace: { workItems: { timeLimitedTotals: totals } },
      });
      const storedTotals = (cache) => cache.getStored().namespace.workItems.timeLimitedTotals;

      it('adjusts the count and the weight', () => {
        const cache = createCache(buildTotalsData({ count: 5, weight: '8' }));

        adjustWorkItemCountInColumn({
          cache,
          query,
          variables: cappedVariables,
          delta: -1,
          weightDelta: -3,
        });

        expect(storedTotals(cache)).toEqual({ count: 4, weight: '5' });
      });

      describe('when no weight delta is given', () => {
        let cache;

        beforeEach(() => {
          cache = createCache(buildTotalsData({ count: 5, weight: '8' }));
          adjustWorkItemCountInColumn({ cache, query, variables: cappedVariables, delta: 1 });
        });

        it('leaves the weight unchanged', () => {
          expect(storedTotals(cache)).toEqual({ count: 6, weight: '8' });
        });
      });

      it('keeps an unavailable weight unavailable', () => {
        const cache = createCache(buildTotalsData({ count: 5, weight: null }));

        adjustWorkItemCountInColumn({
          cache,
          query,
          variables: cappedVariables,
          delta: 1,
          weightDelta: 2,
        });

        expect(storedTotals(cache)).toEqual({ count: 6, weight: null });
      });

      describe('when the count tips over the limit', () => {
        let cache;

        beforeEach(() => {
          cache = createCache(buildTotalsData({ count: 1000, weight: '40' }));
          adjustWorkItemCountInColumn({
            cache,
            query,
            variables: cappedVariables,
            delta: 1,
            weightDelta: 2,
          });
        });

        it('drops the weight', () => {
          expect(storedTotals(cache)).toEqual({ count: 1001, weight: null });
        });
      });

      it('leaves capped totals alone', () => {
        const cache = createCache(buildTotalsData({ count: 1001, weight: null }));

        adjustWorkItemCountInColumn({
          cache,
          query,
          variables: cappedVariables,
          delta: -1,
          weightDelta: -2,
        });

        expect(storedTotals(cache)).toEqual({ count: 1001, weight: null });
      });

      describe('when the totals exceeded the time limit', () => {
        let cache;

        beforeEach(() => {
          cache = createCache(buildTotalsData(null));
          adjustWorkItemCountInColumn({ cache, query, variables, delta: 1, weightDelta: 2 });
        });

        it('is a no-op', () => {
          expect(storedTotals(cache)).toBeNull();
        });
      });
    });
  });
});
