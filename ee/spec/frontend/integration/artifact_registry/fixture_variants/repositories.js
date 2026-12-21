import base from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/get_artifact_registry_repositories.query.graphql.json';
import empty from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/repositories_empty.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'getArtifactRegistryRepositories',
  variants: {
    BASE: base,
    EMPTY: empty,
  },
});
