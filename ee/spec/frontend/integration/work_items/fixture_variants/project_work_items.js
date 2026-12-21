import projectWorkItemsBase from 'test_fixtures/graphql/work_items/integration/project_work_items.query.graphql.json';
import projectWorkItemsThreeResults from 'test_fixtures/graphql/work_items/integration/project_work_items_three_results.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

// The work item search behind the linked items token selector.
export default defineFixtureVariants({
  query: 'projectWorkItems',
  variants: {
    BASE: projectWorkItemsBase,
    THREE_RESULTS: projectWorkItemsThreeResults,
  },
});
