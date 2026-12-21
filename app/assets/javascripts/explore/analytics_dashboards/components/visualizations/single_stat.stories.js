import SingleStat from './single_stat.vue';

export default {
  component: SingleStat,
  title: 'explore/analytics_dashboards/components/visualizations/single_stat',
};

const Template = (args, { argTypes }) => ({
  components: { SingleStat },
  props: Object.keys(argTypes),
  template: `<single-stat :data="data" :options="options" />`,
});

export const Default = Template.bind({});
Default.args = {
  data: 1234,
  options: { title: 'Merge requests' },
};

export const WithUnit = Template.bind({});
WithUnit.args = {
  data: 12,
  options: { title: 'Lead time', unit: 'days' },
};

export const WithDecimalPlaces = Template.bind({});
WithDecimalPlaces.args = {
  data: 87.456,
  options: { title: 'Pipeline success rate', unit: 'percent', decimalPlaces: 2 },
};

export const WithMetaTextAndIcons = Template.bind({});
WithMetaTextAndIcons.args = {
  data: 35,
  options: {
    title: 'Sessions',
    metricIcon: 'users',
    metaText: 'Last 30 days',
    metaIcon: 'clock',
    metaTooltip: 'Counted from the start of the period',
  },
};

export const WithDescription = Template.bind({});
WithDescription.args = {
  data: 12,
  options: { title: 'Failed pipelines', description: '12/100 pipelines' },
};

export const NoData = Template.bind({});
NoData.args = {
  data: '-',
  options: { title: 'Lead time', unit: 'days', decimalPlaces: 1 },
};

const VariantsTemplate = (args, { argTypes }) => ({
  components: { SingleStat },
  props: Object.keys(argTypes),
  template: `
    <div class="gl-flex gl-flex-wrap gl-gap-6">
      <single-stat
        v-for="options in optionsList"
        :key="options.variant"
        :data="data"
        :options="options"
      />
    </div>`,
});

export const Variants = VariantsTemplate.bind({});
Variants.args = {
  data: 42,
  optionsList: ['neutral', 'info', 'success', 'warning', 'danger'].map((variant) => ({
    title: 'Deployments',
    metaText: variant,
    metaIcon: 'information-o',
    variant,
  })),
};
