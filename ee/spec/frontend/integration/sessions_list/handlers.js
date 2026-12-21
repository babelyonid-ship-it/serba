import { join } from 'node:path';
import {
  loadFixturesMap,
  mapStaticOperationHandlers,
  matchFixture,
} from 'ee_jest/integration/core/fixture_utils';

const FIXTURES_PATH = join('tmp/tests/frontend/fixtures-ee/graphql/sessions_list/integration/');
const fixtures = loadFixturesMap(FIXTURES_PATH);

const MERGE_REQUEST_IID = '7';
const MISSING_MERGE_REQUEST_IID = '8';

const agentFlowsFixtureTable = [
  {
    matches: ({ mergeRequestIid }) => mergeRequestIid === undefined,
    fixture: () => fixtures.getAgentFlows,
  },
  {
    matches: ({ mergeRequestIid }) => mergeRequestIid === MERGE_REQUEST_IID,
    fixture: () => fixtures.getAgentFlowsMergeRequest,
  },
  {
    matches: ({ mergeRequestIid }) => mergeRequestIid === MISSING_MERGE_REQUEST_IID,
    fixture: () => fixtures.getAgentFlowsMissingMergeRequest,
  },
];

const mergeRequestFixtureTable = [
  {
    matches: ({ iid }) => iid === MERGE_REQUEST_IID,
    fixture: () => fixtures.getSessionsMergeRequest,
  },
  {
    matches: ({ iid }) => iid === MISSING_MERGE_REQUEST_IID,
    fixture: () => fixtures.getSessionsMergeRequestMissing,
  },
];

const searchMergeRequestsFixtureTable = [
  {
    matches: ({ search, iids }) => search === undefined && iids === undefined,
    fixture: () => fixtures.searchSessionsMergeRequests,
  },
  {
    matches: ({ iids }) => iids?.length === 1 && iids[0] === MERGE_REQUEST_IID,
    fixture: () => fixtures.searchSessionsMergeRequestsIid,
  },
  {
    matches: ({ iids }) => iids?.length === 1 && iids[0] === MISSING_MERGE_REQUEST_IID,
    fixture: () => fixtures.searchSessionsMergeRequestsMissingIid,
  },
  {
    matches: ({ search }) => search === 'abc',
    fixture: () => fixtures.searchSessionsMergeRequestsNoMatch,
  },
];

const OPERATION_HANDLERS = {
  ...mapStaticOperationHandlers(fixtures),
  getAgentFlows: ({ variables }) =>
    matchFixture(variables, agentFlowsFixtureTable, 'getAgentFlows').fixture(),
  getSessionsMergeRequest: ({ variables }) =>
    matchFixture(variables, mergeRequestFixtureTable, 'getSessionsMergeRequest').fixture(),
  searchSessionsMergeRequests: ({ variables }) =>
    matchFixture(
      variables,
      searchMergeRequestsFixtureTable,
      'searchSessionsMergeRequests',
    ).fixture(),
};

export function handleSessionsListOperation({ operationName, variables }) {
  const handler = OPERATION_HANDLERS[operationName];

  return handler ? handler({ variables }) : null;
}
