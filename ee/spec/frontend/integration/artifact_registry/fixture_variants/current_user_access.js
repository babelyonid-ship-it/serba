import base from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/get_artifact_registry_repository_current_user_access.query.graphql.json';
import readsInheritedRoles from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/current_user_access_reads_inherited_roles.query.graphql.json';
import retained from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/current_user_access_retained.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'getArtifactRegistryRepositoryCurrentUserAccess',
  variants: {
    BASE: base,
    RETAINED: retained,
    READS_INHERITED_ROLES: readsInheritedRoles,
  },
});
