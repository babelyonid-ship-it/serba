import workspaceAutocompleteUsersSearchBase from 'test_fixtures/graphql/work_items/integration/workspace_autocomplete_users_search.query.graphql.json';
import workspaceAutocompleteUsersSearchGroup from 'test_fixtures/graphql/work_items/integration/workspace_autocomplete_users_search_group.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'workspaceAutocompleteUsersSearch',
  variants: {
    BASE: workspaceAutocompleteUsersSearchBase,
    // On a group page the users come back under `groupNamespace` instead of `namespace`.
    GROUP: workspaceAutocompleteUsersSearchGroup,
  },
});
