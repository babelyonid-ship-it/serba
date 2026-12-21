import base from 'test_fixtures/graphql/packages_and_registries/settings/integration/update_container_tags_expiration_policy.mutation.graphql.json';
import invalidRegex from 'test_fixtures/graphql/packages_and_registries/settings/integration/update_container_tags_expiration_policy_invalid_regex.mutation.graphql.json';
import { defineFixtureVariants, respond } from 'ee_jest/integration/core/fixture_variant_schema';

export const [INVALID_REGEX_PROBLEM] = invalidRegex.errors[0].extensions.problems;

export default defineFixtureVariants({
  query: 'updateContainerTagsExpirationPolicy',
  variants: {
    BASE: base,
    // A rejected argument fails validation, so the recorded response has no `data` key.
    INVALID_REGEX: respond({ status: 200, body: invalidRegex }),
  },
});
