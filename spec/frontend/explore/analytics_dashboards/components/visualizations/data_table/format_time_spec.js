import { shallowMount } from '@vue/test-utils';
import FormatTime from '~/explore/analytics_dashboards/components/visualizations/data_table/format_time.vue';

describe('FormatTime', () => {
  describe.each([
    ['2020-05-04', 'May 4, 2020'],
    ['', ''],
    [null, ''],
    [undefined, ''],
  ])('when time is `%s`, render `%s`', (timestamp, output) => {
    let wrapper;

    beforeEach(() => {
      wrapper = shallowMount(FormatTime, {
        propsData: {
          timestamp,
        },
      });
    });

    it('renders the formatted time', () => {
      expect(wrapper.text()).toBe(output);
    });
  });
});
