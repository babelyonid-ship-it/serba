import { defineAsyncComponent } from 'vue';
// Registers EE-only visualizations on top of the FOSS registry.
// FOSS is the source of truth — its entries are spread in first.
import ceVisualizations from '~/explore/analytics_dashboards/components/visualizations';

export default {
  ...ceVisualizations,
  ColumnChart: defineAsyncComponent(() => import('./column_chart.vue')),
  StackedColumnChart: defineAsyncComponent(() => import('./stacked_column_chart.vue')),
  BarChart: defineAsyncComponent(() => import('./bar_chart.vue')),
  DORAChart: defineAsyncComponent(() => import('./dora_chart.vue')),
  UsageOverview: defineAsyncComponent(() => import('./usage_overview.vue')),
  DoraPerformersScore: defineAsyncComponent(() => import('./dora_performers_score.vue')),
  DoraProjectsComparison: defineAsyncComponent(() => import('./dora_projects_comparison.vue')),
  AiImpactTable: defineAsyncComponent(() => import('./ai_impact_table.vue')),
  ContributionsPushesChart: defineAsyncComponent(
    () => import('./contributions/contributions_pushes_chart.vue'),
  ),
  ContributionsMergeRequestsChart: defineAsyncComponent(
    () => import('./contributions/contributions_merge_requests_chart.vue'),
  ),
  ContributionsIssuesChart: defineAsyncComponent(
    () => import('./contributions/contributions_issues_chart.vue'),
  ),
  ContributionsByUserTable: defineAsyncComponent(
    () => import('./contributions/contributions_by_user_table.vue'),
  ),
  NamespaceMetadata: defineAsyncComponent(() => import('./namespace_metadata.vue')),
};
