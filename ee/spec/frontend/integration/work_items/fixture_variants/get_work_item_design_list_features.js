import getWorkItemDesignListFeaturesBase from 'test_fixtures/graphql/work_items/integration/get_work_item_design_list_features.query.graphql.json';
import getWorkItemDesignListFeaturesSvg from 'test_fixtures/graphql/work_items/integration/get_work_item_design_list_features_svg.query.graphql.json';
import { defineFixtureVariants } from 'ee_jest/integration/core/fixture_variant_schema';

export default defineFixtureVariants({
  query: 'getWorkItemDesignListFeatures',
  variants: {
    BASE: getWorkItemDesignListFeaturesBase,
    // A single design named xss.svg.
    SVG_DESIGN: getWorkItemDesignListFeaturesSvg,
  },
});
