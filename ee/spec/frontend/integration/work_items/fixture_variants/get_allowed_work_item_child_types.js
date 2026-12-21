import getAllowedWorkItemChildTypesBase from 'test_fixtures/graphql/work_items/integration/get_allowed_work_item_child_types.query.graphql.json';
import getAllowedWorkItemChildTypesObjective from 'test_fixtures/graphql/work_items/integration/get_allowed_work_item_child_types_objective.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'getAllowedWorkItemChildTypes',
  variants: {
    BASE: getAllowedWorkItemChildTypesBase,
    OBJECTIVE: getAllowedWorkItemChildTypesObjective,
  },
});
