import { join } from 'node:path';
import { HttpResponse } from 'msw';
import {
  loadFixturesMap,
  mapStaticOperationHandlers,
} from 'ee_jest/integration/core/fixture_utils';

const FIXTURES_PATH = join('tmp/tests/frontend/fixtures-ee/graphql/requirements/integration/');
const fixtures = loadFixturesMap(FIXTURES_PATH);

const OPERATION_HANDLERS = {
  ...mapStaticOperationHandlers(fixtures),
  // The fixture file name camelCases to `projectRequirementsEe`, not the operation's `EE`.
  projectRequirementsEE: () => fixtures.projectRequirementsEe,
};

export function handleRequirementsOperation({ operationName }) {
  const handler = OPERATION_HANDLERS[operationName];

  if (!handler) {
    return null;
  }

  return HttpResponse.json(handler());
}
