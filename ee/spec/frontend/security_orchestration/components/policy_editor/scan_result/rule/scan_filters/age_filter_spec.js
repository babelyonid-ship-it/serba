import { GlCollapsibleListbox } from '@gitlab/ui';
import NumberRangeSelect from 'ee/security_orchestration/components/policy_editor/scan_result/rule/number_range_select.vue';
import AgeFilter from 'ee/security_orchestration/components/policy_editor/scan_result/rule/scan_filters/age_filter.vue';
import {
  AGE,
  AGE_INTERVALS,
} from 'ee/security_orchestration/components/policy_editor/scan_result/rule/scan_filters/constants';
import SectionLayout from 'ee/security_orchestration/components/policy_editor/section_layout.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import {
  ANY_OPERATOR,
  GREATER_THAN_OPERATOR,
  LESS_THAN_OPERATOR,
} from 'ee/security_orchestration/components/policy_editor/constants';

describe('AgeFilter', () => {
  let wrapper;

  const [{ value: intervalDay }, { value: intervalWeek }] = AGE_INTERVALS;

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(AgeFilter, {
      propsData: {
        ...props,
      },
      stubs: {
        SectionLayout,
        GlCollapsibleListbox,
      },
    });
  };

  const findSectionLayout = () => wrapper.findComponent(SectionLayout);
  const findNumberRangeSelect = () => wrapper.findComponent(NumberRangeSelect);
  const findIntervalSelect = () => wrapper.findComponent(GlCollapsibleListbox);

  it('renders operator dropdown', () => {
    createComponent();

    expect(findNumberRangeSelect().exists()).toBe(true);
  });

  it('renders initially as ANY_OPERATOR', () => {
    createComponent();

    expect(findNumberRangeSelect().props('selected')).toEqual(ANY_OPERATOR);
  });

  it.each([GREATER_THAN_OPERATOR, LESS_THAN_OPERATOR])(
    'renders the interval listbox for %s operator',
    (operator) => {
      createComponent({ selected: { operator } });

      expect(findIntervalSelect().exists()).toEqual(true);
    },
  );

  describe('when setting an operator', () => {
    beforeEach(() => {
      createComponent();
    });

    it('emits change', async () => {
      await findNumberRangeSelect().vm.$emit('operator-change', GREATER_THAN_OPERATOR);

      expect(wrapper.emitted('input')).toEqual([
        [{ interval: intervalDay, operator: GREATER_THAN_OPERATOR, value: 0 }],
      ]);
    });
  });

  describe('when setting a value', () => {
    beforeEach(() => {
      createComponent({
        selected: { operator: GREATER_THAN_OPERATOR, interval: intervalDay, value: 1 },
      });
    });

    it('emits change', async () => {
      await findNumberRangeSelect().vm.$emit('input', 2);

      expect(wrapper.emitted('input')).toEqual([
        [{ interval: intervalDay, operator: GREATER_THAN_OPERATOR, value: 2 }],
      ]);
    });
  });

  describe('when setting an interval', () => {
    beforeEach(() => {
      createComponent({ selected: { operator: GREATER_THAN_OPERATOR } });
    });

    it('emits change', async () => {
      await findIntervalSelect().vm.$emit('select', intervalWeek);

      expect(wrapper.emitted('input')).toEqual([
        [{ interval: intervalWeek, operator: GREATER_THAN_OPERATOR, value: 0 }],
      ]);
    });
  });

  describe('remove', () => {
    it('should emit remove event', async () => {
      createComponent({
        selected: { operator: GREATER_THAN_OPERATOR, value: 1, interval: intervalDay },
      });

      await findSectionLayout().vm.$emit('remove');

      expect(wrapper.emitted('remove')).toEqual([[AGE]]);
    });
  });
});
