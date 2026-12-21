import base from 'test_fixtures/graphql/ai_duo_panel/integration/get_sessions_merge_request.query.graphql.json';
import missing from 'test_fixtures/graphql/ai_duo_panel/integration/get_sessions_merge_request_missing.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'getSessionsMergeRequest',
  variants: {
    BASE: base,
    MISSING: missing,
  },
});
