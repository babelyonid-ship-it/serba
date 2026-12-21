import { shallowMount } from '@vue/test-utils';
import { GlButton } from '@gitlab/ui';
import ConfigToggle from '~/boards/components/config_toggle.vue';
import { mockTracking } from 'helpers/tracking_helper';

describe('ConfigToggle', () => {
  let wrapper;

  const createComponent = (provide = {}, props = {}) =>
    shallowMount(ConfigToggle, {
      provide: {
        canAdminList: true,
        ...provide,
      },
      propsData: props,
    });

  const findButton = () => wrapper.findComponent(GlButton);

  describe('when `canAdminList` is `false`', () => {
    beforeEach(() => {
      wrapper = createComponent({ canAdminList: false });
    });

    it('renders a button with label `Board configuration`', () => {
      expect(findButton().attributes('title')).toBe('Board configuration');
    });
  });

  describe('when `canAdminList` is `true`', () => {
    beforeEach(() => {
      wrapper = createComponent();
    });

    it('renders a button with label `Configure board`', () => {
      expect(findButton().element.title).toBe('Configure board');
    });
  });

  describe('when button is clicked', () => {
    beforeEach(() => {
      wrapper = createComponent();

      findButton().vm.$emit('click', { preventDefault: () => {} });
    });

    it('emits `show-board-modal`', () => {
      expect(wrapper.emitted('show-board-modal')).toEqual([['edit']]);
    });
  });

  it('tracks clicking the button', () => {
    const trackingSpy = mockTracking(undefined, wrapper.element, jest.spyOn);
    wrapper = createComponent();

    findButton().vm.$emit('click', { preventDefault: () => {} });

    expect(trackingSpy).toHaveBeenCalledWith(undefined, 'click_button', {
      label: 'edit_board',
    });
  });
});
