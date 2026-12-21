import { MOCK_FIELDS, MOCK_ISSUES } from 'jest/glql/mock_data';
import AnalyticsDashboardPanel from '~/explore/analytics_dashboards/components/analytics_dashboard_panel.vue';
import GlqlVisualization from '~/explore/analytics_dashboards/components/visualizations/glql.vue';
import {
  dashboardThemeArgTypes,
  withDashboardTheme,
} from '~/explore/analytics_dashboards/stories_decorators';
import DataPresenter from '~/glql/components/presenters/data.vue';
import { MODE_STANDARD } from '~/glql/constants';
import DataExplorer from './data_explorer.vue';

export default {
  component: DataExplorer,
  title: 'ee/explore/analytics_dashboards/components/data_explorer',
};

// The real resolver runs Apollo. This stub replays the change payload the story provides and
// renders the real, pure DataPresenter, as in the glql facade stories.
const GlqlResolverStub = {
  emits: ['change'],
  inject: { resolverChange: { default: () => null } },
  mounted() {
    if (this.resolverChange) this.$emit('change', this.resolverChange);
  },
  render(h) {
    const { config, data, fields, loading } = this.resolverChange || {};
    if (!config?.display) return null;

    return h(DataPresenter, {
      props: {
        displayType: config.display,
        data,
        fields,
        loading,
        displayConfig: config.displayConfig,
      },
    });
  },
};

// The Glql visualization sits inside the panel inside DataExplorer, so the stub is wired in at
// each level: DataExplorer -> panel -> Glql visualization -> resolver.
const GlqlVisualizationStub = {
  extends: GlqlVisualization,
  components: { ...GlqlVisualization.components, GlqlResolver: GlqlResolverStub },
};

const PanelStub = {
  extends: AnalyticsDashboardPanel,
  components: { Glql: GlqlVisualizationStub },
};

const QUERY = `display: table
title: Recent issues
query: state = opened`;

// Seeds `submittedQuery` so a result shows without clicking Run query.
const DataExplorerStory = {
  extends: DataExplorer,
  // `extends` does not carry `model` over under @vue/compat, so v-model would bind `value`.
  model: DataExplorer.model,
  components: { ...DataExplorer.components, AnalyticsDashboardPanel: PanelStub },
  data() {
    return { submittedQuery: QUERY };
  },
};

const baseProvide = {
  namespaceFullPath: 'gitlab-org',
  dataSourceClickhouse: false,
  overviewCountsAggregationEnabled: true,
};

const Template = () => ({
  components: { DataExplorer },
  // Run query mounts an analytics dashboard panel, which needs these.
  provide: baseProvide,
  data() {
    return { query: '' };
  },
  template: `<data-explorer v-model="query" />`,
});

export const Default = Template.bind({});

const WithResultTemplate = () => ({
  components: { DataExplorerStory },
  provide: {
    ...baseProvide,
    isProject: true,
    glAbilities: {},
    glLicensedFeatures: {},
    resolverChange: {
      loading: false,
      query: 'query GLQL { __typename }',
      config: { display: 'table', title: 'Recent issues' },
      data: { count: MOCK_ISSUES.nodes.length, ...MOCK_ISSUES },
      fields: MOCK_FIELDS,
      mode: MODE_STANDARD,
      error: null,
    },
  },
  data() {
    return { query: QUERY };
  },
  template: `<data-explorer-story v-model="query" />`,
});

export const WithResult = WithResultTemplate.bind({});
WithResult.decorators = [withDashboardTheme()];
WithResult.argTypes = dashboardThemeArgTypes;
