import base from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/revoke_artifact_registry_repository_role.mutation.graphql.json';
import errors from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/revoke_role_errors.mutation.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'revokeArtifactRegistryRepositoryRole',
  variants: {
    BASE: base,
    ERRORS: errors,
  },
});
