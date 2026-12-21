import base from 'test_fixtures/graphql/packages_and_registries/container_registry/integration/rest_security_configuration.json';
import { defineRestFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineRestFixtureVariants({
  query: 'restSecurityConfiguration',
  variants: {
    BASE: base,
    ENABLED: { ...base, container_scanning_for_registry_enabled: true },
  },
});
