import { GlPopover } from '@gitlab/ui';
import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import InlineBlamePopover from '~/blob/components/inline_blame_popover.vue';

describe('InlineBlamePopover', () => {
  let wrapper;
  let targetElement;
  let observe;
  let disconnect;
  let intersectionObserverCallback;
  let resizeObserve;
  let resizeDisconnect;

  const findPopover = () => wrapper.findComponent(GlPopover);

  const createComponent = () => {
    targetElement = document.createElement('button');
    wrapper = shallowMountExtended(InlineBlamePopover, {
      propsData: { targetElement: () => targetElement },
    });
  };

  beforeEach(() => {
    observe = jest.fn();
    disconnect = jest.fn();
    window.IntersectionObserver = jest.fn((callback) => {
      intersectionObserverCallback = callback;
      return { observe, disconnect, unobserve: jest.fn() };
    });

    resizeObserve = jest.fn();
    resizeDisconnect = jest.fn();
    window.ResizeObserver = jest.fn(() => ({
      observe: resizeObserve,
      disconnect: resizeDisconnect,
    }));
  });

  it('renders a popover anchored to the target element with the expected copy', () => {
    createComponent();
    const popover = findPopover();

    expect(popover.props()).toMatchObject({
      show: true,
      placement: 'bottom',
      triggers: 'manual',
      title: 'Blame is now in page',
      cssClasses: 'gl-z-200',
    });
    expect(popover.props('target')).toBe(targetElement);
  });

  it('observes the target element for viewport intersections', () => {
    createComponent();

    expect(observe).toHaveBeenCalledWith(targetElement);
  });

  describe('when the target leaves the viewport', () => {
    beforeEach(async () => {
      createComponent();
      intersectionObserverCallback([{ isIntersecting: false }]);
      await nextTick();
    });

    it('hides the popover', () => {
      expect(findPopover().props('show')).toBe(false);
    });
  });

  describe('when the popover close button is clicked', () => {
    beforeEach(() => {
      createComponent();
      findPopover().vm.$emit('close-button-clicked');
    });

    it('emits `dismiss`', () => {
      expect(wrapper.emitted('dismiss')).toEqual([[]]);
    });
  });

  describe('when the target element is clicked', () => {
    beforeEach(() => {
      createComponent();
      targetElement.dispatchEvent(new MouseEvent('click'));
    });

    it('emits `dismiss`', () => {
      expect(wrapper.emitted('dismiss')).toEqual([[]]);
    });
  });

  describe('when IntersectionObserver is unavailable', () => {
    beforeEach(() => {
      window.IntersectionObserver = undefined;
    });

    it('does not throw', () => {
      expect(() => createComponent()).not.toThrow();
      expect(findPopover().props('show')).toBe(true);
    });
  });

  describe('repositioning on container resize', () => {
    it('observes the content container for size changes', () => {
      createComponent();
      expect(resizeObserve).toHaveBeenCalledWith(document.body);
    });
  });

  describe('on destroy', () => {
    it('removes the click listener from the target element', () => {
      createComponent();
      const removeEventListenerSpy = jest.spyOn(targetElement, 'removeEventListener');

      wrapper.destroy();

      expect(removeEventListenerSpy).toHaveBeenCalledWith('click', expect.any(Function));
    });

    it('disconnects the intersection observer', () => {
      createComponent();
      wrapper.destroy();

      expect(disconnect).toHaveBeenCalled();
    });

    it('disconnects the resize observer and cancels pending reposition', () => {
      createComponent();
      wrapper.destroy();

      expect(resizeDisconnect).toHaveBeenCalled();
    });
  });
});
