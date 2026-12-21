import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import RiskScoreGroupBy from 'ee/security_dashboard/components/panels/risk_score_group_by.vue';

describe('RiskScoreGroupBy', () => {
  let wrapper;

  const createComponent = (props = { value: 'default' }) => {
    wrapper = shallowMountExtended(RiskScoreGroupBy, {
      propsData: {
        ...props,
      },
    });
  };

  const findNoGroupingButton = () => wrapper.findComponentByTestId('default-button');
  const findProjectButton = () => wrapper.findComponentByTestId('project-button');

  it('renders no grouping group by button', () => {
    createComponent();
    expect(findNoGroupingButton().text()).toBe('No grouping');
  });

  it('renders project group by button', () => {
    createComponent();
    expect(findProjectButton().text()).toBe('Project');
  });

  describe.each([
    ['default', findNoGroupingButton, findProjectButton],
    ['project', findProjectButton, findNoGroupingButton],
  ])('when %p value is passed', (value, selectedFn, unselectedFn) => {
    beforeEach(() => {
      createComponent({ value });
    });

    it('sets the correct button as selected', () => {
      expect(selectedFn().props('selected')).toBe(true);
      expect(unselectedFn().props('selected')).toBe(false);
    });
  });

  describe.each([
    ['default', findNoGroupingButton],
    ['project', findProjectButton],
  ])('when %p button is clicked', (value, findFn) => {
    beforeEach(() => {
      createComponent({ value });
      findFn().vm.$emit('click');
    });

    it('emits the correct event', () => {
      expect(wrapper.emitted('input')).toMatchObject([[value]]);
    });
  });
});
