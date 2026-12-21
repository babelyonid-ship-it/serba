import base from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/get_artifact_registry_repository_role_assignments.query.graphql.json';
import denied from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/role_assignments_denied.query.graphql.json';
import empty from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/role_assignments_empty.query.graphql.json';
import firstPage from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/role_assignments_first_page.query.graphql.json';
import ownInheritedRole from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/role_assignments_own_inherited_role.query.graphql.json';
import inheritedRoleError from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/role_assignments_inherited_role_error.query.graphql.json';
import unavailable from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/role_assignments_unavailable.query.graphql.json';
import withInheritedRoles from 'test_fixtures/graphql/packages_and_registries/artifact_registry/integration/role_assignments_with_inherited_roles.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'getArtifactRegistryRepositoryRoleAssignments',
  variants: {
    BASE: base,
    WITH_INHERITED_ROLES: withInheritedRoles,
    OWN_INHERITED_ROLE: ownInheritedRole,
    INHERITED_ROLE_ERROR: inheritedRoleError,
    DENIED: denied,
    UNAVAILABLE: unavailable,
    EMPTY: empty,
    FIRST_PAGE: firstPage,
  },
});
