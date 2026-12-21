import { shallowMount } from '@vue/test-utils';
import FormatNumber from '~/explore/analytics_dashboards/components/visualizations/data_table/format_number.vue';

describe('FormatNumber', () => {
  let wrapper;

  const createWrapper = (propsData = {}) => {
    wrapper = shallowMount(FormatNumber, {
      propsData,
    });
  };

  it('renders the number with no decimals by default', () => {
    createWrapper({ value: 10.164 });
    expect(wrapper.text()).toEqual('10');
  });

  it('renders the number of decimals specified by fractionDigits', () => {
    createWrapper({ value: 10.164, fractionDigits: 2 });
    expect(wrapper.text()).toEqual('10.16');
  });

  describe.each([null, undefined])('when value is %s', (value) => {
    beforeEach(() => {
      createWrapper({ value });
    });

    it('renders -', () => {
      expect(wrapper.text()).toEqual('-');
    });
  });
});
