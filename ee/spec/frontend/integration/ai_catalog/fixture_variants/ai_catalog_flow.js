import flowBase from 'test_fixtures/graphql/ai_catalog/integration/ai_catalog_flow.query.graphql.json';
import flowPinnedToLatest from 'test_fixtures/graphql/ai_catalog/integration/ai_catalog_flow_pinned_to_latest.query.graphql.json';
import flowWithVariablesMaintainer from 'test_fixtures/graphql/ai_catalog/integration/ai_catalog_flow_with_variables_maintainer.query.graphql.json';
import flowWithVariablesDeveloper from 'test_fixtures/graphql/ai_catalog/integration/ai_catalog_flow_with_variables_developer.query.graphql.json';
import flowNotEnabled from 'test_fixtures/graphql/ai_catalog/integration/ai_catalog_flow_not_enabled.query.graphql.json';
import flowDeveloper from 'test_fixtures/graphql/ai_catalog/integration/ai_catalog_flow_developer.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'aiCatalogFlow',
  variants: {
    BASE: flowBase,
    NOT_ENABLED: flowNotEnabled,
    DEVELOPER: flowDeveloper,
    PINNED_TO_LATEST: flowPinnedToLatest,
    WITH_VARIABLES_MAINTAINER: flowWithVariablesMaintainer,
    WITH_VARIABLES_DEVELOPER: flowWithVariablesDeveloper,
  },
});
