import base from 'test_fixtures/graphql/commits/integration/get_commit_list.query.graphql.json';
import multipleDays from 'test_fixtures/graphql/commits/integration/get_commit_list_multiple_days.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';
import {
  setFixtureData,
  setFixtureErrors,
  setFixtureItemsCount,
} from 'ee_jest/integration/core/fixture_utils';

export const COMMIT_LIST_ERROR = 'Commit list is unavailable';

export const AGENT_SESSION = {
  __typename: 'DuoWorkflow',
  id: 'gid://gitlab/Ai::DuoWorkflows::Workflow/1',
  webPath: '/gitlab-org/gitlab/-/automate/agent-sessions/1',
};

// BASE is recorded without includeAgentSessions, so the query skips agentSessions.
const withSessionOnFirstCommit = (fixture) => {
  const nodes = fixture.data.project.repository.commits.nodes.map((node, index) => ({
    ...node,
    agentSessions:
      index === 0
        ? { __typename: 'CommitAgentSessionConnection', count: 1, nodes: [AGENT_SESSION] }
        : null,
  }));

  return setFixtureData(fixture, { path: 'project.repository.commits.nodes' }, nodes);
};

export default defineFixtureVariants({
  query: 'getCommitList',
  variants: {
    BASE: base,
    // Recorded from 'master' in the seeded test repository, whose history
    // spans several days; BASE ('feature') commits all share one day.
    MULTIPLE_DAYS: multipleDays,
    // A search that matches no commits (served by the handler's fixture table).
    EMPTY: setFixtureItemsCount({ fixture: base, lookupKey: 'commits', itemCount: 0 }),
    // Commits whose author email has no GitLab account (sets every node's author).
    NO_AUTHOR: setFixtureData(base, 'author', null),
    // The newest commit links to one agent session.
    WITH_SESSION: withSessionOnFirstCommit(base),
    // A failed field comes back as null, as the server sends it.
    ERROR: { ...setFixtureErrors(base, [COMMIT_LIST_ERROR]), data: { project: null } },
  },
});
