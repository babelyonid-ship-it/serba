import * as Sentry from '~/sentry/sentry_browser_wrapper';
import getConfiguredAgents from 'ee/ai/graphql/get_configured_agents.query.graphql';
import getFoundationalChatAgents from 'ee/ai/graphql/get_foundational_chat_agents.graphql';
import {
  catalogAgentsFromResponse,
  getCatalogAgentsQuery,
  getFoundationalAgentsQuery,
  fetchMoreConfiguredAgents,
  CONFIGURED_AGENTS_PER_PAGE,
} from 'ee/ai/shared/utils/agent_catalog_utils';
import {
  MOCK_PROJECT_ID,
  MOCK_NAMESPACE_ID,
  DUO_CHAT_AGENT_MOCK,
  DUO_FOUNDATIONAL_AGENT_MOCK,
} from 'ee_jest/ai/shared/utils/mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');

describe('agent_catalog_utils', () => {
  describe('getCatalogAgentsQuery', () => {
    it.each`
      description      | queryVariables
      ${'projectId'}   | ${{ projectId: MOCK_PROJECT_ID }}
      ${'namespaceId'} | ${{ namespaceId: MOCK_NAMESPACE_ID }}
    `('returns correct query config with $description', ({ queryVariables }) => {
      const queryObject = getCatalogAgentsQuery(queryVariables);

      expect(queryObject.query).toBe(getConfiguredAgents);
      expect(queryObject.variables).toEqual({
        ...queryVariables,
        first: CONFIGURED_AGENTS_PER_PAGE,
      });
    });
  });

  describe('fetchMoreConfiguredAgents', () => {
    let mockQuery;
    let pageInfo;

    describe('when hasNextPage is false', () => {
      beforeEach(() => {
        mockQuery = { fetchMore: jest.fn() };
        pageInfo = { hasNextPage: false, endCursor: 'cursor' };

        fetchMoreConfiguredAgents(mockQuery, pageInfo);
      });

      it('does not fetch more', () => {
        expect(mockQuery.fetchMore).not.toHaveBeenCalled();
      });
    });

    describe('when pageInfo is null', () => {
      beforeEach(() => {
        mockQuery = { fetchMore: jest.fn() };

        fetchMoreConfiguredAgents(mockQuery, null);
      });

      it('does not fetch more', () => {
        expect(mockQuery.fetchMore).not.toHaveBeenCalled();
      });
    });

    describe('when hasNextPage is true', () => {
      beforeEach(() => {
        mockQuery = { fetchMore: jest.fn().mockResolvedValue({}) };
        pageInfo = { hasNextPage: true, endCursor: 'cursor123' };

        fetchMoreConfiguredAgents(mockQuery, pageInfo);
      });

      it('calls fetchMore with correct variables', () => {
        expect(mockQuery.fetchMore).toHaveBeenCalledWith({
          variables: {
            first: CONFIGURED_AGENTS_PER_PAGE,
            after: 'cursor123',
          },
          updateQuery: expect.any(Function),
        });
      });
    });

    it('merges previous and new nodes in updateQuery', () => {
      mockQuery = { fetchMore: jest.fn().mockResolvedValue({}) };
      pageInfo = { hasNextPage: true, endCursor: 'cursor' };

      fetchMoreConfiguredAgents(mockQuery, pageInfo);

      const { updateQuery } = mockQuery.fetchMore.mock.calls[0][0];

      const previousResult = {
        aiCatalogConfiguredItems: {
          nodes: [{ id: 'node1' }],
          pageInfo: { hasNextPage: true, endCursor: 'cursor1' },
        },
      };

      const fetchMoreResult = {
        aiCatalogConfiguredItems: {
          nodes: [{ id: 'node2' }],
          pageInfo: { hasNextPage: false, endCursor: 'cursor2' },
        },
      };

      const merged = updateQuery(previousResult, { fetchMoreResult });

      expect(merged.aiCatalogConfiguredItems.nodes).toEqual([{ id: 'node1' }, { id: 'node2' }]);
      expect(merged.aiCatalogConfiguredItems.pageInfo).toEqual({
        hasNextPage: false,
        endCursor: 'cursor2',
      });
    });
  });

  describe('getFoundationalAgentsQuery', () => {
    const queryVariables = {
      projectId: MOCK_PROJECT_ID,
      namespaceId: MOCK_NAMESPACE_ID,
    };

    it('returns correct query config with projectId and namespaceId', () => {
      const queryObject = getFoundationalAgentsQuery(queryVariables);

      expect(queryObject.query).toBe(getFoundationalChatAgents);
      expect(queryObject.variables).toBe(queryVariables);
    });

    it('correctly returns agents and adds foundational flag', () => {
      const queryObject = getFoundationalAgentsQuery(queryVariables);
      const { foundational, ...foundationalAgentWithoutFlag } = DUO_FOUNDATIONAL_AGENT_MOCK;
      const data = {
        aiFoundationalChatAgents: {
          nodes: [DUO_CHAT_AGENT_MOCK, foundationalAgentWithoutFlag],
        },
      };

      expect(DUO_CHAT_AGENT_MOCK).not.toHaveProperty('foundational');
      expect(foundationalAgentWithoutFlag).not.toHaveProperty('foundational');
      expect(queryObject.update(data)).toEqual([
        { ...DUO_CHAT_AGENT_MOCK, foundational: true },
        { ...foundationalAgentWithoutFlag, foundational: true },
      ]);
    });
  });

  describe('catalogAgentsFromResponse', () => {
    const validNode = {
      id: 'consumer-1',
      pinnedVersionPrefix: '1.0.0',
      pinnedItemVersion: { id: 'version-1' },
      item: { id: 'agent-1', name: 'Agent One', description: 'Works fine' },
    };

    const nullPinnedNode = {
      id: 'consumer-2',
      pinnedVersionPrefix: '1.2.3',
      pinnedItemVersion: null,
      item: { id: 'agent-2', name: 'Broken Agent', description: 'Missing version' },
    };

    let data;
    let result;

    describe('when all nodes have pinnedItemVersion', () => {
      beforeEach(() => {
        data = { aiCatalogConfiguredItems: { nodes: [validNode] } };
        result = catalogAgentsFromResponse(data);
      });

      it('maps nodes to agents with pinnedItemVersionId', () => {
        expect(result).toEqual([
          {
            ...validNode.item,
            pinnedItemVersionId: 'version-1',
            pinnedItemVersion: validNode.pinnedItemVersion,
          },
        ]);
      });

      it('does not call Sentry', () => {
        expect(Sentry.captureMessage).not.toHaveBeenCalled();
      });
    });

    describe('when a node has null pinnedItemVersion', () => {
      beforeEach(() => {
        data = { aiCatalogConfiguredItems: { nodes: [validNode, nullPinnedNode] } };
        result = catalogAgentsFromResponse(data);
      });

      it('filters out the node with null pinnedItemVersion', () => {
        expect(result).toEqual([
          {
            ...validNode.item,
            pinnedItemVersionId: 'version-1',
            pinnedItemVersion: validNode.pinnedItemVersion,
          },
        ]);
      });

      it('reports to Sentry with consumerId, itemId, pinnedVersionPrefix and totalNodes', () => {
        expect(Sentry.captureMessage).toHaveBeenCalledWith(
          'getConfiguredAgents: nodes with null pinnedItemVersion',
          {
            level: 'warning',
            extra: {
              affectedConsumers: [
                {
                  consumerId: nullPinnedNode.id,
                  itemId: nullPinnedNode.item.id,
                  pinnedVersionPrefix: nullPinnedNode.pinnedVersionPrefix,
                },
              ],
              totalNodes: 2,
            },
            fingerprint: ['workflow-catalog', 'pinned-version-null'],
          },
        );
      });
    });
  });
});
