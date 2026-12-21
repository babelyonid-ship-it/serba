import { nextTick, reactive } from 'vue';
import * as echarts from 'echarts';
import { GlLineChart, GlStackedColumnChart } from '@gitlab/ui/src/charts';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import { StyledChart } from '~/explore/analytics_dashboards/components/visualizations/stories_styled_chart';

const CATEGORIES = ['Oct 13', 'Oct 14', 'Oct 15'];
const ONE_SERIES = [{ name: 'Reviews requested', data: [3, 5, 4] }];
const THREE_SERIES = [
  { name: 'Approved', data: [32, 41, 38] },
  { name: 'Changes requested', data: [18, 22, 19] },
  { name: 'Abandoned', data: [6, 8, 5] },
];

describe('StyledChart', () => {
  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;
  let chart;
  let trigger;
  let getInstanceByDom;

  // GlChart renders its legend after it creates the chart, so the stubs show it only once
  // `legend.rendered` is set, and record the entries clicked. Only GlLineChart can hide it.
  const legend = reactive({ rendered: true, clicked: [] });
  const chartStub = (component, { seriesProp, showsLegend }) =>
    stubComponent(component, {
      data: () => ({ legend }),
      template: `
        <div>
          <div v-if="${showsLegend}" data-testid="gl-chart-legend">
            <button
              v-for="{ name } in ${seriesProp}"
              :key="name"
              @click="legend.clicked.push(name)"
            >
              {{ name }}
            </button>
          </div>
        </div>`,
    });

  const findLegend = () => wrapper.findByTestId('gl-chart-legend');

  const createComponent = ({ props = {} } = {}) => {
    wrapper = shallowMountExtended(StyledChart, {
      propsData: { type: 'column', categories: CATEGORIES, series: THREE_SERIES, ...props },
      stubs: {
        GlLineChart: chartStub(GlLineChart, {
          seriesProp: 'data',
          showsLegend: 'showLegend && legend.rendered',
        }),
        GlStackedColumnChart: chartStub(GlStackedColumnChart, {
          seriesProp: 'bars',
          showsLegend: 'legend.rendered',
        }),
      },
    });
  };

  beforeEach(() => {
    legend.rendered = true;
    legend.clicked = [];
    trigger = jest.fn();
    chart = {
      convertToPixel: ({ xAxisIndex }) => (xAxisIndex === 0 ? 120 : 200),
      getZr: () => ({ trigger }),
    };
    getInstanceByDom = jest.spyOn(echarts, 'getInstanceByDom').mockReturnValue(chart);
  });

  const expectHoveredCategory = () =>
    expect(trigger).toHaveBeenCalledWith('mousemove', {
      offsetX: 120,
      offsetY: 192,
      event: { zrX: 120, zrY: 192 },
    });

  describe('when neither hideOnLoad nor hoverOnLoad is set', () => {
    beforeEach(() => {
      createComponent();
      jest.runAllTimers();
    });

    it('does not look for the chart', () => {
      expect(getInstanceByDom).not.toHaveBeenCalled();
    });
  });

  describe('with a single-series line chart', () => {
    const lineProps = { type: 'line', series: ONE_SERIES };

    describe('when hoverOnLoad is set', () => {
      beforeEach(() => {
        createComponent({ props: { ...lineProps, hoverOnLoad: 1 } });
        jest.runAllTimers();
      });

      it('renders no legend', () => {
        expect(findLegend().exists()).toBe(false);
      });

      it('hovers the category without waiting for a legend', () => {
        expectHoveredCategory();
      });
    });

    describe('when hideOnLoad is set', () => {
      beforeEach(() => {
        jest.spyOn(console, 'warn').mockImplementation();
      });

      describe('without hoverOnLoad', () => {
        beforeEach(() => {
          createComponent({ props: { ...lineProps, hideOnLoad: ['Reviews requested'] } });
          jest.runAllTimers();
        });

        it('warns that the chart has no legend to hide series in', () => {
          // eslint-disable-next-line no-console
          expect(console.warn).toHaveBeenCalledWith(
            'StyledChart: hideOnLoad needs a legend, and a line chart shows one only with more than one series.',
          );
        });

        it('does not look for the chart', () => {
          expect(getInstanceByDom).not.toHaveBeenCalled();
        });
      });

      describe('with hoverOnLoad', () => {
        beforeEach(() => {
          createComponent({
            props: { ...lineProps, hideOnLoad: ['Reviews requested'], hoverOnLoad: 1 },
          });
          jest.runAllTimers();
        });

        it('still hovers the category', () => {
          expectHoveredCategory();
        });
      });
    });
  });

  describe('with a multi-series line chart', () => {
    describe('when hideOnLoad is set', () => {
      beforeEach(() => {
        jest.spyOn(console, 'warn').mockImplementation();
        legend.rendered = false;
        createComponent({ props: { type: 'line', hideOnLoad: ['Abandoned'] } });
        jest.runOnlyPendingTimers();
      });

      it('does not warn', () => {
        // eslint-disable-next-line no-console
        expect(console.warn).not.toHaveBeenCalled();
      });

      describe('before the legend renders', () => {
        it('hides no series', () => {
          expect(legend.clicked).toEqual([]);
        });
      });

      describe('once the legend renders', () => {
        beforeEach(async () => {
          legend.rendered = true;
          await nextTick();
          jest.runOnlyPendingTimers();
        });

        it('clicks only the named legend entries', () => {
          expect(legend.clicked).toEqual(['Abandoned']);
        });
      });
    });
  });

  describe('with a column chart', () => {
    describe('when hideOnLoad is set', () => {
      beforeEach(() => {
        legend.rendered = false;
        createComponent({ props: { hideOnLoad: ['Abandoned'] } });
        jest.runOnlyPendingTimers();
      });

      describe('before the legend renders', () => {
        it('hides no series', () => {
          expect(legend.clicked).toEqual([]);
        });
      });

      describe('once the legend renders', () => {
        beforeEach(async () => {
          legend.rendered = true;
          await nextTick();
          jest.runOnlyPendingTimers();
        });

        it('clicks only the named legend entries', () => {
          expect(legend.clicked).toEqual(['Abandoned']);
        });
      });
    });

    describe('when hideOnLoad names a series the chart does not have', () => {
      beforeEach(() => {
        createComponent({ props: { series: ONE_SERIES, hideOnLoad: ['Abandoned'] } });
        jest.runAllTimers();
      });

      it('hides no series', () => {
        expect(legend.clicked).toEqual([]);
      });
    });

    describe('when hoverOnLoad is set', () => {
      beforeEach(() => {
        createComponent({ props: { hoverOnLoad: 1 } });
        jest.runAllTimers();
      });

      it('hovers the category', () => {
        expectHoveredCategory();
      });
    });
  });

  describe('when unmounted before the chart is ready', () => {
    beforeEach(() => {
      getInstanceByDom.mockReturnValue(null);
      createComponent({ props: { hoverOnLoad: 1 } });
      wrapper.unmount();
      getInstanceByDom.mockClear().mockReturnValue(chart);
      jest.runAllTimers();
    });

    it('stops looking for the chart', () => {
      expect(getInstanceByDom).not.toHaveBeenCalled();
    });

    it('does not hover', () => {
      expect(trigger).not.toHaveBeenCalled();
    });
  });
});
