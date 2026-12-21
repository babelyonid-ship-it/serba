import { markRaw, nextTick } from 'vue';
import * as echarts from 'echarts';
import { GlPopover } from '@gitlab/ui';
import { GlChart } from '@gitlab/ui/src/charts';
import { stubComponent } from 'helpers/stub_component';

// Stub for GitLab UI chart components: skips real ECharts rendering and
// exposes only the tooltip slots, driven by the given fixed params.
export const chartTooltipStub = (params) => ({
  template: `<div>
    <slot name="tooltip-title" :params="params"/>
    <slot name="tooltip-content" :params="params"/>
  </div>`,
  data: () => ({ params }),
});

// Stubs only GlChart and GlPopover, so the real GlChartTooltip runs. It reads the hovered rows
// from the axis-pointer formatter it registers, which `chartTooltipStub` never calls.
export const realChartStubs = () => ({
  GlChart: stubComponent(GlChart),
  GlPopover: stubComponent(GlPopover, { template: '<div><slot name="title" /><slot /></div>' }),
});

// Hovers `row`: `name` is its category, `valueAt` reads a drawn point's value.
export const hoverRealChart = async (wrapper, { row, name, valueAt = ({ value }) => value }) => {
  const glChart = wrapper.findComponent(GlChart);
  const drawnSeries = () => glChart.props('options').series;
  const dom = document.createElement('div');
  // GlChart emits its instance marked raw, so Vue 3 does not proxy it.
  const chart = markRaw({
    getDom: () => dom,
    on: jest.fn(),
    off: jest.fn(),
    getZr: () => ({ on: jest.fn(), off: jest.fn() }),
    getOption: () => ({ series: drawnSeries() }),
    setOption: jest.fn(),
  });
  jest.spyOn(echarts, 'getInstanceByDom').mockReturnValue(chart);
  glChart.vm.$emit('created', chart);
  await nextTick();

  const { formatter } = chart.setOption.mock.calls
    .map(([option]) => option.xAxis?.axisPointer?.label)
    .find((label) => label?.formatter);
  formatter({
    value: row,
    seriesData: drawnSeries().map((series, seriesIndex) => ({
      seriesName: series.name,
      seriesIndex,
      stack: series.stack,
      name,
      value: valueAt(series.data[row]),
      // ECharts hands over the drawn fill, which a modern bar draws as a gradient object.
      color: { type: 'linear' },
      borderColor: 'surface',
    })),
  });
  await nextTick();
};
