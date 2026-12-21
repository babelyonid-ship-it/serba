import base from 'test_fixtures/graphql/boards/drawer/integration/board/project_board.query.graphql.json';
import currentIteration from 'test_fixtures/graphql/boards/drawer/integration/board/project_board_current_iteration.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'boardDrawerProjectBoard',
  variants: {
    BASE: base,
    CURRENT_ITERATION: currentIteration,
  },
});
