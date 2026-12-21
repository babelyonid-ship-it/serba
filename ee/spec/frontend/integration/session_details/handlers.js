import { join } from 'node:path';
import {
  loadFixturesMap,
  mapStaticOperationHandlers,
} from 'ee_jest/integration/core/fixture_utils';
import agentFlowVariants from './fixture_variants/get_agent_flow';

const FIXTURES_PATH = join('tmp/tests/frontend/fixtures-ee/graphql/session_details/integration/');
const fixtures = loadFixturesMap(FIXTURES_PATH);

export { agentFlowVariants };

const OPERATION_HANDLERS = mapStaticOperationHandlers(fixtures);

export function handleSessionDetailsOperation({ operationName, variables }) {
  const handler = OPERATION_HANDLERS[operationName];

  return handler ? handler({ variables }) : null;
}
