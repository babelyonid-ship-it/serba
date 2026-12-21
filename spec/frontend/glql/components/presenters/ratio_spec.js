import { shallowMount } from '@vue/test-utils';
import RatioPresenter from '~/glql/components/presenters/ratio.vue';

describe('RatioPresenter', () => {
  let wrapper;

  const createComponent = (data) => {
    wrapper = shallowMount(RatioPresenter, {
      propsData: { data },
    });
  };

  it.each`
    data      | expected
    ${0}      | ${'0'}
    ${3}      | ${'3'}
    ${3.2368} | ${'3.24'}
    ${1234.5} | ${'1,234.5'}
  `('formats $data as $expected', ({ data, expected }) => {
    createComponent(data);
    expect(wrapper.text()).toBe(expected);
  });
});
