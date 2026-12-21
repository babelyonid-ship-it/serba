<script>
import { defineAsyncComponent } from 'vue';

const GRAPHQL_TYPENAME_TO_COMPONENT_MAP = {
  VulnerabilityDetailUrl: defineAsyncComponent(() => import('./types/report_type_url.vue')),
  VulnerabilityDetailDiff: defineAsyncComponent(() => import('./types/report_type_diff.vue')),
  VulnerabilityDetailCode: defineAsyncComponent(() => import('./types/report_type_code.vue')),
  VulnerabilityDetailFileLocation: defineAsyncComponent(
    () => import('./types/report_type_file_location.vue'),
  ),
  VulnerabilityDetailModuleLocation: defineAsyncComponent(
    () => import('./types/report_type_module_location.vue'),
  ),
  VulnerabilityDetailCommit: defineAsyncComponent(() => import('./types/report_type_commit.vue')),
  VulnerabilityDetailValue: defineAsyncComponent(() => import('./types/report_type_value.vue')),
  VulnerabilityDetailText: defineAsyncComponent(() => import('./types/report_type_value.vue')),
  VulnerabilityDetailMarkdown: defineAsyncComponent(
    () => import('~/vue_shared/components/markdown/markdown_content.vue'),
  ),
  VulnerabilityDetailBoolean: defineAsyncComponent(() => import('./types/report_type_value.vue')),
  VulnerabilityDetailInt: defineAsyncComponent(() => import('./types/report_type_value.vue')),
  VulnerabilityDetailList: defineAsyncComponent(
    () => import('./types/report_type_list_graphql.vue'),
  ),
  VulnerabilityDetailNamedList: defineAsyncComponent(
    () => import('./types/report_type_named_list_graphql.vue'),
  ),
  VulnerabilityDetailTable: defineAsyncComponent(
    () => import('./types/report_type_table_graphql.vue'),
  ),
};

export const GRAPHQL_TYPENAMES = Object.keys(GRAPHQL_TYPENAME_TO_COMPONENT_MAP);

export default {
  name: 'GenericReportItemGraphql',
  components: {
    // Register the components that are currently mapped to a GraphQL type, so they can be rendered dynamically
    ...GRAPHQL_TYPENAME_TO_COMPONENT_MAP,
  },
  props: {
    item: {
      type: Object,
      required: true,
    },
  },
};
</script>
<template>
  <component :is="item.type" v-bind="item" data-testid="report-component" />
</template>
