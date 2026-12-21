import base from 'test_fixtures/graphql/repository/integration/get_paginated_tree_root.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';
import { setFixtureErrors } from 'ee_jest/integration/core/fixture_utils';

export default defineFixtureVariants({
  query: 'getPaginatedTree',
  variants: {
    BASE: base,
    // A failed field comes back as null, as the server sends it.
    ERROR: { ...setFixtureErrors(base, ['Failed to load the tree']), data: { project: null } },
  },
});
