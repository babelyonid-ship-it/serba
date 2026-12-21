import { GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import IssueCount from '~/boards/components/item_count.vue';

describe('IssueCount', () => {
  let wrapper;
  let maxCount;
  let currentCount;

  const createComponent = (props) => {
    wrapper = shallowMountExtended(IssueCount, { propsData: props });
  };

  const findGlSprintf = () => wrapper.findComponent(GlSprintf);
  const findItemsCount = () => wrapper.findByTestId('board-items-count');

  afterEach(() => {
    maxCount = 0;
    currentCount = 0;
  });

  describe('when maxCount is zero', () => {
    beforeEach(() => {
      currentCount = 3;

      createComponent({ maxCount: 0, currentCount });
    });

    it('contains currentCount in the template', () => {
      expect(findItemsCount().text()).toEqual(String(currentCount));
    });

    it('does not contains maxCount in the template', () => {
      expect(wrapper.find('.max-issue-size').exists()).toBe(false);
    });
  });

  describe('when maxCount is greater than zero', () => {
    beforeEach(() => {
      maxCount = 2;
      currentCount = 1;

      createComponent({ maxCount, currentCount });
    });

    it('contains issueSize in the template', () => {
      expect(findItemsCount().text()).toEqual(String(currentCount));
    });

    it('contains maxCount in the template', () => {
      expect(findGlSprintf().attributes('message')).toContain(`/ %{maxCount}`);
    });

    describe('when issueSize is less than maxCount', () => {
      it('does not have red text', () => {
        expect(wrapper.find('.gl-text-red-700').exists()).toBe(false);
      });
    });
  });

  describe('when issueSize is greater than maxCount', () => {
    beforeEach(() => {
      currentCount = 3;
      maxCount = 2;

      createComponent({ maxCount, currentCount });
    });

    it('contains issueSize in the template', () => {
      expect(findItemsCount().text()).toEqual(String(currentCount));
    });

    it('contains maxCount in the template', () => {
      expect(findGlSprintf().attributes('message')).toContain(`/ %{maxCount}`);
    });

    it('has red text', () => {
      expect(wrapper.find('.gl-text-red-700').text()).toEqual(String(currentCount));
    });
  });
});
