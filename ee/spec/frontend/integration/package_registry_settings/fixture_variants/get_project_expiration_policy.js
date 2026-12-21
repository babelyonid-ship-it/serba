import base from 'test_fixtures/graphql/packages_and_registries/settings/integration/get_project_expiration_policy.query.graphql.json';
import withoutPolicy from 'test_fixtures/graphql/packages_and_registries/settings/integration/get_project_expiration_policy_empty.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'getProjectExpirationPolicy',
  variants: {
    BASE: base,
    WITHOUT_POLICY: withoutPolicy,
  },
});
