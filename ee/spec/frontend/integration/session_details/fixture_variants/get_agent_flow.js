import running from 'test_fixtures/graphql/session_details/integration/get_agent_flow.query.graphql.json';
import failed from 'test_fixtures/graphql/session_details/integration/get_agent_flow_failed.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'getAgentFlow',
  variants: {
    BASE: running,
    FAILED: failed,
  },
});
