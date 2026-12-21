import { computed } from 'vue';
import AreaChartPresenter from '~/glql/components/presenters/area_chart.vue';
import BarChartPresenter from '~/glql/components/presenters/bar_chart.vue';
import ColumnChartPresenter from '~/glql/components/presenters/column_chart.vue';
import LineChartPresenter from '~/glql/components/presenters/line_chart.vue';
import StatPresenter from '~/glql/components/presenters/stat.vue';
import TablePresenter from '~/glql/components/presenters/table.vue';
import BarListChart from './bar_list_chart.vue';
import DivergingBarChart from './diverging_bar_chart.vue';
import HeatMapChart from './heat_map_chart.vue';
import { CHART_STYLER_INJECTION_KEY, CHART_STYLES, createStyler } from './chart_styles';

export default {
  title: 'explore/analytics_dashboards/components/visualizations/chart_styles',
  argTypes: {
    chartStyle: {
      control: { type: 'select' },
      options: CHART_STYLES,
      description: 'The style the dashboard provides. Every chart below follows it.',
    },
  },
};

const dimension = (key, label) => ({ key, label, name: key, type: 'dimension' });
// `field` is the GLQL field a series reads, which gives it a unit, so values format and totals add up.
const metric = (key, label, field) => ({ key, label, name: key, type: 'metric', field });

const days = ['Nov 3', 'Nov 4', 'Nov 5', 'Nov 6', 'Nov 7', 'Nov 8', 'Nov 9'];

// One row per day, with one column per series, as a GLQL aggregation returns it.
const byDay = (series) => ({
  nodes: days.map((day, index) => ({
    day,
    ...Object.fromEntries(series.map(({ key, data }) => [key, data[index]])),
  })),
});

const sessions = [
  { key: 'chat', label: 'Chat', field: 'totalCount', data: [420, 510, 480, 560, 610, 300, 280] },
  {
    key: 'codeReview',
    label: 'Code review',
    field: 'totalCount',
    data: [120, 160, 150, 190, 210, 90, 70],
  },
  {
    key: 'fixPipeline',
    label: 'Fix pipeline',
    field: 'totalCount',
    data: [60, 80, 70, 110, 95, 40, 30],
  },
];

const outcomes = [
  { key: 'approved', label: 'Approved', field: 'totalCount', data: [32, 41, 38, 45, 52, 47, 55] },
  {
    key: 'changesRequested',
    label: 'Changes requested',
    field: 'totalCount',
    data: [18, 22, 19, 24, 21, 26, 23],
  },
  { key: 'abandoned', label: 'Abandoned', field: 'totalCount', data: [6, 8, 5, 9, 7, 6, 8] },
];

const fieldsByDay = (series) => [
  dimension('day', 'Day'),
  ...series.map(({ key, label, field }) => metric(key, label, field)),
];

const creditsWent = [
  { name: 'Chat', value: 85600, share: 89 },
  { name: 'Software Dev', value: 4600, share: 5 },
  { name: 'Developer', value: 2200, share: 2 },
  { name: 'Code Suggestions', value: 833, share: 0.9 },
];

const creditsByModel = [
  ['Claude Sonnet', 41000, 9000, 3000],
  ['GPT-5', 18000, 6000, 1500],
  ['Codestral', 4000, 2500, 900],
].map(([name, chat, review, fix]) => ({
  name,
  segments: [
    { name: 'Chat', value: chat },
    { name: 'Code review', value: review },
    { name: 'Fix pipeline', value: fix },
  ],
}));

const usersVsSessions = [
  { name: 'Power (100+)', values: [107, 3467] },
  { name: 'Heavy (25–99)', values: [288, 2111] },
  { name: 'Regular (5–24)', values: [472, 902] },
  { name: 'Light (1–4)', values: [531, 172] },
];

const tiers = ['Power', 'Heavy', 'Regular', 'Light'];
const capabilities = ['Chat', 'Code review', 'Fix pipeline', 'Code suggestions', 'Security'];
const heatCells = tiers.flatMap((row, r) =>
  capabilities.map((column, c) => ({ row, column, value: Math.round(900 / (r + 1) / (c + 1)) })),
);

const panel = (title, body) => `
  <section class="gl-border gl-flex gl-min-w-0 gl-flex-col gl-gap-3 gl-rounded-lg gl-border-default gl-bg-default gl-p-5">
    <h3 class="gl-heading-5 gl-m-0">${title}</h3>
    ${body}
  </section>`;

const Template = (args, { argTypes }) => ({
  components: {
    AreaChartPresenter,
    BarChartPresenter,
    BarListChart,
    ColumnChartPresenter,
    DivergingBarChart,
    HeatMapChart,
    LineChartPresenter,
    StatPresenter,
    TablePresenter,
  },
  props: Object.keys(argTypes),
  // The same styler a dashboard would provide, so the control switches every chart at once.
  provide() {
    return { [CHART_STYLER_INJECTION_KEY]: computed(() => createStyler(this.chartStyle)) };
  },
  data() {
    return {
      stat: {
        data: { nodes: [{ sessionsCount: 3280 }] },
        comparisonData: { nodes: [{ sessionsCount: 2910 }] },
        fields: [metric('sessionsCount', 'Sessions')],
        displayConfig: { description: 'Agent sessions in the last 7 days' },
      },
      table: {
        data: {
          nodes: [
            { capability: 'Chat', sessions: 3180, users: 412 },
            { capability: 'Code review', sessions: 990, users: 205 },
            { capability: 'Fix pipeline', sessions: 485, users: 98 },
          ],
        },
        fields: [
          dimension('capability', 'Capability'),
          metric('sessions', 'Sessions'),
          metric('users', 'Users'),
        ],
      },
      columns: { data: byDay(sessions), fields: fieldsByDay(sessions) },
      lines: { data: byDay(outcomes), fields: fieldsByDay(outcomes) },
      area: { data: byDay(sessions.slice(0, 1)), fields: fieldsByDay(sessions.slice(0, 1)) },
      bars: {
        data: {
          nodes: creditsWent.map(({ name, value }) => ({ capability: name, credits: value })),
        },
        fields: [dimension('capability', 'Capability'), metric('credits', 'Credits')],
      },
      stacked: { stacked: true },
      creditsWent,
      creditsByModel,
      usersVsSessions,
      heatCells,
      divergingNames: ['Share of users', 'Share of sessions'],
    };
  },
  template: `
    <div class="gl-flex gl-flex-col gl-gap-5 gl-bg-subtle gl-p-5" data-testid="chart-style-gallery">
      <h2 class="gl-heading-4 gl-m-0">Follow the style</h2>
      <div class="gl-grid gl-grid-cols-1 gl-gap-5 @md/panel:gl-grid-cols-2">
        ${panel('Stat', '<stat-presenter v-bind="stat" />')}
        ${panel('Table', '<table-presenter v-bind="table" />')}
        ${panel('Bar list', '<bar-list-chart :data="creditsWent" color="blue" />')}
        ${panel('Stacked bar list', '<bar-list-chart :data="creditsByModel" />')}
        ${panel(
          'Diverging bars',
          '<diverging-bar-chart :data="usersVsSessions" :series-names="divergingNames" />',
        )}
        ${panel('Heat map', '<heat-map-chart :data="heatCells" />')}
        ${panel('Stacked columns', '<column-chart-presenter v-bind="columns" :display-config="stacked" />')}
        ${panel('Lines', '<line-chart-presenter v-bind="lines" />')}
      </div>
      <h2 class="gl-heading-4 gl-m-0">Not following the style yet</h2>
      <p class="gl-m-0">These display types don't read the chart style, so the control doesn't change them.</p>
      <div class="gl-grid gl-grid-cols-1 gl-gap-5 @md/panel:gl-grid-cols-2">
        ${panel('Area', '<area-chart-presenter v-bind="area" />')}
        ${panel('Bar chart', '<bar-chart-presenter v-bind="bars" />')}
      </div>
    </div>`,
});

export const Classic = Template.bind({});
Classic.args = { chartStyle: 'classic' };

export const Modern = Template.bind({});
Modern.args = { chartStyle: 'modern' };

export const Patterned = Template.bind({});
Patterned.args = { chartStyle: 'patterned' };
