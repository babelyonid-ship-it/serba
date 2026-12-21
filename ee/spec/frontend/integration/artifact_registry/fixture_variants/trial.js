import base from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/get_artifact_registry_trial.query.graphql.json';
import cannotStart from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/trial_cannot_start.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'getArtifactRegistryTrial',
  variants: {
    BASE: base,
    CANNOT_START: cannotStart,
  },
});
