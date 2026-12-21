import { PIPELINE_CREATION_STATUSES } from '~/ci/constants';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';

/**
 * Reads a pipeline creation event for the pipeline row.
 *
 * @param {Object} options
 * @param {Array<{ id: string, status: string, pipelineId: string | null }>} options.creationRequests
 * @param {Set<string>} options.seenCreationRequestIds The creation requests the row saw in
 *   progress before.
 * @param {number} options.shownPipelineId The database ID of the pipeline the row shows, or 0.
 * @returns {{ isCreating: boolean, seenCreationRequestIds: Set<string>, newPipelineId: number | null }}
 *   `newPipelineId` is the database ID of the newest created pipeline, when it is newer than
 *   the shown one.
 */
export const readCreationRequests = ({
  creationRequests,
  seenCreationRequestIds,
  shownPipelineId,
}) => {
  const inProgressCreationRequestIds = creationRequests
    .filter(({ status }) => status === PIPELINE_CREATION_STATUSES.inProgress)
    .map(({ id }) => id);
  const nextSeenCreationRequestIds = new Set([
    ...seenCreationRequestIds,
    ...inProgressCreationRequestIds,
  ]);

  // Finished creation requests stay in the list for a while.
  // Only those this row saw in progress count.
  const createdPipelineIds = creationRequests
    .filter(({ id, pipelineId }) => pipelineId && nextSeenCreationRequestIds.has(id))
    .map(({ pipelineId }) => getIdFromGraphQLId(pipelineId));
  const newestPipelineId = Math.max(0, ...createdPipelineIds);

  return {
    isCreating: inProgressCreationRequestIds.length > 0,
    seenCreationRequestIds: nextSeenCreationRequestIds,
    newPipelineId: newestPipelineId > shownPipelineId ? newestPipelineId : null,
  };
};
