import produce from 'immer';
import createDecisionMutation from './graphql/create_decision.mutation.graphql';
import decisionLogQuery from './graphql/decision_log.query.graphql';

// A created decision is a new node, so Apollo cannot place it by normalising the payload the way
// the update mutation is. The mutation selects the same fields as the list query, so the node can
// go straight into the cached list.
const addDecisionToCache = (cache, variables, decision) => {
  const sourceData = cache.readQuery({ query: decisionLogQuery, variables });

  if (!sourceData) return;

  cache.writeQuery({
    query: decisionLogQuery,
    variables,
    data: produce(sourceData, (draftData) => {
      // Newest first, matching the order the list is read in.
      draftData.namespace.workItem.features.decisionLog.decisions.nodes.unshift(decision);
    }),
  });
};

/**
 * Records a decision that is already made and adds it to the cached decision log.
 *
 * @param {Object} apolloClient The Apollo client.
 * @param {Object} options
 * @param {string} options.workItemId Global ID of the work item.
 * @param {string} options.fullPath Full path of the work item namespace.
 * @param {string} options.workItemIid IID of the work item.
 * @param {Object} options.fields The fields that the decision form emits.
 * @returns {Promise<{decision: Object, error: string}>} The created decision, and the first error the mutation returned, if any.
 */
export const createResolvedDecision = async (
  apolloClient,
  { workItemId, fullPath, workItemIid, fields },
) => {
  const { title, resolvedBy, description, resolutionRationale, sourceLink, discussionId } = fields;

  const { data } = await apolloClient.mutate({
    mutation: createDecisionMutation,
    variables: {
      input: {
        workItemId,
        // The form asks for a decision, not the question behind one, so the text is sent only as
        // the settled option. Leaving the question unset keeps the card from repeating it as the
        // question line.
        question: null,
        description,
        sourceLink: sourceLink?.trim() || null,
        ...(discussionId && { discussionId }),
        resolution: {
          decision: title.trim(),
          rationale: resolutionRationale || null,
          resolvedById: resolvedBy?.id ?? null,
        },
      },
    },
    update: (cache, { data: payload }) => {
      const { decision, errors } = payload?.workItemDecisionCreate ?? {};

      if (!decision || errors?.length) return;

      addDecisionToCache(cache, { fullPath, iid: workItemIid }, decision);
    },
  });

  const { decision, errors } = data?.workItemDecisionCreate ?? {};

  return { decision, error: errors?.[0] };
};
