import { GlDatepicker } from '@gitlab/ui';
import { mount } from '@vue/test-utils';
import { member } from 'jest/members/mock_data';
import ExpirationDatepicker from '~/members/components/table/expiration_datepicker.vue';
import { MEMBERS_TAB_TYPES } from '~/members/constants';

describe('ExpirationDatepicker', () => {
  let wrapper;

  const createComponent = (propsData = {}) => {
    wrapper = mount(ExpirationDatepicker, {
      provide: {
        namespace: MEMBERS_TAB_TYPES.user,
      },
      propsData,
    });
  };

  const findDatepicker = () => wrapper.findComponent(GlDatepicker);

  describe.each`
    canOverride | isOverridden | expected
    ${true}     | ${true}      | ${false}
    ${true}     | ${false}     | ${true}
    ${false}    | ${false}     | ${false}
  `(
    'when `canOverride` is $canOverride and `member.isOverridden` is $isOverridden',
    ({ canOverride, isOverridden, expected }) => {
      beforeEach(() => {
        createComponent({
          permissions: {
            canUpdate: true,
            canOverride,
          },
          member: { ...member, isOverridden },
        });
      });

      it('sets `disabled` prop to the expected value', () => {
        expect(findDatepicker().props('disabled')).toBe(expected);
      });
    },
  );
});
