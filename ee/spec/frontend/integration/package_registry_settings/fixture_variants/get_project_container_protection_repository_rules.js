import base from 'test_fixtures/graphql/packages_and_registries/settings/integration/get_project_container_protection_repository_rules.query.graphql.json';
import withRule from 'test_fixtures/graphql/packages_and_registries/settings/integration/get_project_container_protection_repository_rules_with_rule.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'getProjectContainerProtectionRepositoryRules',
  variants: {
    BASE: base,
    WITH_RULE: withRule,
  },
});
