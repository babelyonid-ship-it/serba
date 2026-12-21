import { GlButton } from '@gitlab/ui';
import ConfirmDanger from '~/vue_shared/components/confirm_danger/confirm_danger.vue';
import ConfirmDangerModal from '~/vue_shared/components/confirm_danger/confirm_danger_modal.vue';
import { CONFIRM_DANGER_MODAL_ID } from '~/vue_shared/components/confirm_danger/constants';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

describe('Confirm Danger Modal', () => {
  let wrapper;

  const phrase = 'En Taro Adun';
  const buttonText = 'Click me!';
  const buttonClass = 'gl-w-full';
  const buttonVariant = 'info';
  const modalId = CONFIRM_DANGER_MODAL_ID;

  const findBtn = () => wrapper.findComponent(GlButton);
  const findModal = () => wrapper.findComponent(ConfirmDangerModal);
  const findModalProps = () => findModal().props();

  const createComponent = (props = {}) =>
    shallowMountExtended(ConfirmDanger, {
      propsData: {
        buttonText,
        buttonClass,
        buttonVariant,
        phrase,
        ...props,
      },
    });

  beforeEach(() => {
    wrapper = createComponent();
  });

  it('renders the button', () => {
    expect(wrapper.html()).toContain(buttonText);
  });

  it('sets the modal properties', () => {
    expect(findModalProps()).toMatchObject({
      modalId,
      phrase,
      confirmLoading: false,
    });
  });

  it('passes `confirmLoading` prop to the modal', () => {
    wrapper = createComponent({ confirmLoading: true });

    expect(findModalProps()).toMatchObject({ confirmLoading: true });
  });

  it('will disable the button if `disabled=true`', () => {
    expect(findBtn().attributes('disabled')).toBeUndefined();

    wrapper = createComponent({ disabled: true });

    expect(findBtn().attributes('disabled')).toBeDefined();
  });

  it('passes `buttonClass` prop to button', () => {
    expect(findBtn().classes()).toContain(buttonClass);
  });

  it('passes `buttonVariant` prop to button', () => {
    expect(findBtn().attributes('variant')).toBe(buttonVariant);
  });

  it('does not emit `confirm` before the modal confirms', () => {
    expect(wrapper.emitted('confirm')).toBeUndefined();
  });

  describe('when the modal confirms', () => {
    const modalEvent = { preventDefault: jest.fn() };

    beforeEach(() => {
      findModal().vm.$emit('confirm', modalEvent);
    });

    it('emits `confirm` with the modal event', () => {
      expect(wrapper.emitted('confirm')).toEqual([[modalEvent]]);
    });
  });
});
