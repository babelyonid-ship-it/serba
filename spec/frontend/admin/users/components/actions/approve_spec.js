import { shallowMount } from '@vue/test-utils';
import Approve from '~/admin/users/components/actions/approve.vue';
import eventHub, { EVENT_OPEN_CONFIRM_MODAL } from '~/vue_shared/components/confirm_modal_eventhub';

jest.mock('~/vue_shared/components/confirm_modal_eventhub', () => ({
  ...jest.requireActual('~/vue_shared/components/confirm_modal_eventhub'),
  __esModule: true,
  default: {
    $emit: jest.fn(),
  },
}));

describe('Approve component', () => {
  let wrapper;

  const createComponent = (props = {}, isAtSeatsLimit = false) => {
    wrapper = shallowMount(Approve, {
      propsData: {
        username: 'test_user',
        path: '/admin/users/test_user/approve',
        ...props,
      },
      provide: {
        isAtSeatsLimit,
      },
    });
  };

  describe('onClick method', () => {
    beforeEach(() => {
      jest.spyOn(eventHub, '$emit');
    });

    describe('when not at users limit', () => {
      beforeEach(() => {
        createComponent();
        wrapper.vm.onClick();
      });

      it('emits EVENT_OPEN_CONFIRM_MODAL with correct props', () => {
        expect(eventHub.$emit).toHaveBeenCalledWith(
          EVENT_OPEN_CONFIRM_MODAL,
          expect.objectContaining({
            path: '/admin/users/test_user/approve',
            modalAttributes: expect.objectContaining({
              errorAlertMessage: null,
              actionPrimary: expect.objectContaining({
                attributes: expect.objectContaining({
                  disabled: false,
                }),
              }),
            }),
          }),
        );
      });
    });

    describe('when at users limit', () => {
      beforeEach(() => {
        createComponent({}, true);
        wrapper.vm.onClick();
      });

      it('emits EVENT_OPEN_CONFIRM_MODAL with disabled button', () => {
        expect(eventHub.$emit).toHaveBeenCalledWith(
          EVENT_OPEN_CONFIRM_MODAL,
          expect.objectContaining({
            modalAttributes: expect.objectContaining({
              errorAlertMessage:
                'There are no more seats left in your subscription. New users cannot be approved for this instance.',
              actionPrimary: expect.objectContaining({
                attributes: expect.objectContaining({
                  disabled: true,
                }),
              }),
            }),
          }),
        );
      });
    });
  });
});
