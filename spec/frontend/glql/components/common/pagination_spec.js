import { mountExtended } from 'helpers/vue_test_utils_helper';
import Pagination from '~/glql/components/common/pagination.vue';

describe('GlqlPagination', () => {
  let wrapper;

  const createWrapper = (propsData) => {
    wrapper = mountExtended(Pagination, { propsData });
  };

  const findButton = () => wrapper.findByTestId('load-more-button');

  it('renders no footer once every row is loaded', () => {
    createWrapper({ count: 5, totalCount: 5 });

    expect(wrapper.find('.glql-load-more').exists()).toBe(false);
    expect(findButton().exists()).toBe(false);
  });

  it('renders the footer with a button for the rows left, up to a page', () => {
    createWrapper({ count: 20, totalCount: 25, pageSize: 20 });

    expect(wrapper.find('.glql-load-more').exists()).toBe(true);
    expect(findButton().text()).toBe('Load 5 more');
  });

  describe('when the button is clicked', () => {
    beforeEach(() => {
      createWrapper({ count: 20, totalCount: 60, pageSize: 20 });

      return findButton().trigger('click');
    });

    it('asks for the next page', () => {
      expect(wrapper.emitted('load-more')).toEqual([[20]]);
    });
  });
});
