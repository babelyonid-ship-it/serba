import * as Sentry from '~/sentry/sentry_browser_wrapper';
import decisionLogQuery from '../components/decision_log/graphql/decision_log.query.graphql';

const DECISION_QUICK_ACTION_REGEX = /^\/decision(?!\S)/im;

// Shared by every watcher of the decision log. A refetch otherwise overwrites `WorkItem.features`
// with only the decision log, so every other work item query refetches, and the notes list
// restarts its pagination.
export const decisionLogQueryOptions = () => ({
  query: decisionLogQuery,
  refetchWritePolicy: 'merge',
});

export const refetchDecisionLogIfQuickActionApplied = ({ apolloClient, commentText }) => {
  if (!DECISION_QUICK_ACTION_REGEX.test(commentText)) return;

  apolloClient
    .refetchQueries({ include: [decisionLogQuery] })
    .catch((error) => Sentry.captureException(error));
};
