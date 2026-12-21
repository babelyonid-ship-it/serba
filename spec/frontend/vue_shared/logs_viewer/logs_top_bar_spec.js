import { GlButton } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import LogsTopBar from '~/vue_shared/components/logs_viewer/logs_top_bar.vue';

describe('logs_top_bar.vue', () => {
  let wrapper;

  const defaultSlots = {
    default: '<b>slot value</b>',
  };

  const createWrapper = ({ propsData = {}, slots = defaultSlots } = {}) => {
    wrapper = shallowMountExtended(LogsTopBar, {
      propsData,
      slots,
    });
  };

  const findButtons = () => wrapper.findAllComponents(GlButton);
  const findButton = (at) => findButtons().at(at);

  describe('by default', () => {
    beforeEach(() => {
      createWrapper();
    });

    it.each([
      ['scroll_down', 'Scroll to bottom', 0],
      ['scroll_up', 'Scroll to top', 1],
      ['maximize', 'Enter full screen', 2],
    ])('renders %s button with the correct props', (icon, label, index) => {
      expect(findButton(index).props('icon')).toBe(icon);
      expect(findButton(index).props('selected')).toBe(false);
      expect(findButton(index).attributes('title')).toBe(label);
      expect(findButton(index).attributes('aria-label')).toBe(label);
    });

    const buttonEvents = [
      { event: 'scroll-to-bottom', button: 'scroll_down', index: 0 },
      { event: 'scroll-to-top', button: 'scroll_up', index: 1 },
      { event: 'toggle-full-screen', button: 'maximize', index: 2 },
    ];

    it.each(buttonEvents)(
      'does not emit $event event before $button button is clicked',
      ({ event }) => {
        expect(wrapper.emitted(event)).toBeUndefined();
      },
    );

    describe.each(buttonEvents)('when the user clicks the $button button', ({ event, index }) => {
      beforeEach(() => {
        findButton(index).vm.$emit('click');
      });

      it(`emits ${event} event`, () => {
        expect(wrapper.emitted(event)).toHaveLength(1);
      });
    });

    it('renders default slot content', () => {
      expect(wrapper.html()).toContain(defaultSlots.default);
    });
  });

  describe('when isFullScreen prop is provided', () => {
    beforeEach(() => {
      createWrapper({ propsData: { isFullScreen: true } });
    });

    it('renders minimize button with the correct props', () => {
      expect(findButton(2).props('icon')).toBe('minimize');
      expect(findButton(2).attributes('title')).toBe('Exit full screen');
      expect(findButton(2).attributes('aria-label')).toBe('Exit full screen');
    });
  });

  describe('when isFollowing prop is provided', () => {
    beforeEach(() => {
      createWrapper({ propsData: { isFollowing: true } });
    });

    it('renders scroll_down button as selected', () => {
      expect(findButton(0).props('selected')).toBe(true);
    });
  });

  describe('when slot is provided', () => {
    const customSlot = '<span>custom value</span>';

    beforeEach(() => {
      createWrapper({ slots: { default: customSlot } });
    });

    it('renders label slot content', () => {
      expect(wrapper.html()).toContain(customSlot);
    });
  });
});
