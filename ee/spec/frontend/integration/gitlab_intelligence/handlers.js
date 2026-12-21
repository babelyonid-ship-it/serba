import { join } from 'node:path';
import { HttpResponse } from 'msw';
import {
  loadFixturesMap,
  mapStaticOperationHandlers,
} from 'ee_jest/integration/core/fixture_utils';

const FIXTURES_PATH = join(
  'tmp/tests/frontend/fixtures-ee/graphql/explore/gitlab_intelligence/integration/',
);
const fixtures = loadFixturesMap(FIXTURES_PATH);

const OPERATION_HANDLERS = mapStaticOperationHandlers(fixtures);

export function handleGitlabIntelligenceOperation({ operationName }) {
  const handler = OPERATION_HANDLERS[operationName];

  if (!handler) {
    return null;
  }

  return HttpResponse.json(handler());
}
