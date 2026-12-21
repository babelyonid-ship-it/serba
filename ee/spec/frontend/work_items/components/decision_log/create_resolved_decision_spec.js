import createMockApollo from 'helpers/mock_apollo_helper';
import { createResolvedDecision } from 'ee/work_items/components/decision_log/create_resolved_decision';
import createDecisionMutation from 'ee/work_items/components/decision_log/graphql/create_decision.mutation.graphql';
import decisionLogQuery from 'ee/work_items/components/decision_log/graphql/decision_log.query.graphql';
import {
  buildMockDecision,
  decisionLogResponse,
  mockFullPath,
  mockWorkItemId,
  mockWorkItemIid,
} from './mock_data';

const logVariables = { fullPath: mockFullPath, iid: mockWorkItemIid };
const createdDecision = buildMockDecision({ id: 'gid://gitlab/WorkItems::Decision/99' });
const fields = {
  title: ' Use REST ',
  resolvedBy: { id: 'gid://gitlab/User/1' },
  description: 'Two options were on the table.',
  resolutionRationale: '',
  sourceLink: '',
};

describe('createResolvedDecision', () => {
  let apolloProvider;
  let createHandler;

  const createClient = (response) => {
    createHandler = jest.fn().mockResolvedValue(response);
    apolloProvider = createMockApollo([[createDecisionMutation, createHandler]]);
    apolloProvider.defaultClient.cache.writeQuery({
      query: decisionLogQuery,
      variables: logVariables,
      ...decisionLogResponse(),
    });
  };

  const create = (extraFields = {}) =>
    createResolvedDecision(apolloProvider.defaultClient, {
      workItemId: mockWorkItemId,
      fullPath: mockFullPath,
      workItemIid: mockWorkItemIid,
      fields: { ...fields, ...extraFields },
    });

  const cachedIds = () =>
    apolloProvider.defaultClient
      .readQuery({ query: decisionLogQuery, variables: logVariables })
      .namespace.workItem.features.decisionLog.decisions.nodes.map(({ id }) => id);

  describe('when the decision is created', () => {
    let result;

    beforeEach(async () => {
      createClient({ data: { workItemDecisionCreate: { decision: createdDecision, errors: [] } } });
      result = await create();
    });

    it('sends the decision without a thread', () => {
      expect(createHandler).toHaveBeenCalledWith({
        input: {
          workItemId: mockWorkItemId,
          question: null,
          description: fields.description,
          sourceLink: null,
          resolution: { decision: 'Use REST', rationale: null, resolvedById: fields.resolvedBy.id },
        },
      });
    });

    it('adds the decision to the top of the cached log', () => {
      expect(cachedIds()[0]).toBe(createdDecision.id);
    });

    it('returns the decision', () => {
      expect(result).toEqual({ decision: expect.objectContaining({ id: createdDecision.id }) });
    });
  });

  describe('when the decision comes from a thread', () => {
    beforeEach(async () => {
      createClient({ data: { workItemDecisionCreate: { decision: createdDecision, errors: [] } } });

      await create({ discussionId: 'gid://gitlab/Discussion/abc123' });
    });

    it('sends the thread', () => {
      expect(createHandler).toHaveBeenCalledWith({
        input: expect.objectContaining({ discussionId: 'gid://gitlab/Discussion/abc123' }),
      });
    });
  });

  describe('when the mutation returns an error', () => {
    let result;

    beforeEach(async () => {
      createClient({ data: { workItemDecisionCreate: { decision: null, errors: ['Too long'] } } });

      result = await create();
    });

    it('returns the error', () => {
      expect(result).toEqual({ decision: null, error: 'Too long' });
    });

    it('leaves the cached log unchanged', () => {
      expect(cachedIds()).not.toContain(createdDecision.id);
    });
  });
});
