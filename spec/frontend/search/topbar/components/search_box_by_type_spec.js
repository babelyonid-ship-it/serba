//
// this component test should be here only temporary until this MR gets sorted:
// https://gitlab.com/gitlab-org/gitlab-ui/-/merge_requests/3969
//
import { mount, shallowMount } from '@vue/test-utils';
import { nextTick } from 'vue';
import { GlLoadingIcon } from '@gitlab/ui';
import ClearIcon from '~/search/topbar/components/clear_icon_button.vue';
import GlobalSearchInput from '~/search/topbar/components/global_search_input.vue';

const modelEvent = GlobalSearchInput.model.event;
const newValue = 'new value';

describe('search box by type component', () => {
  let wrapper;

  const createComponent = ({ listeners, ...propsData }, mountFn = shallowMount) => {
    wrapper = mountFn(GlobalSearchInput, { propsData, listeners });
  };

  const findClearIcon = () => wrapper.findComponent(ClearIcon);
  const findInput = () => wrapper.findComponent({ ref: 'input' });
  const findRegulareExpressionToggle = () =>
    wrapper.findComponent('[data-testid="reqular-expression-toggle"]');

  describe('borderless', () => {
    describe('when `borderless` prop is false', () => {
      beforeEach(() => {
        createComponent({ borderless: false });
      });

      it('renders default class on input', () => {
        expect(findInput().classes()).toContain('gl-search-box-by-type-input');
      });
    });

    describe('when `borderless` prop is true', () => {
      beforeEach(() => {
        createComponent({ borderless: true });
      });

      it('renders borderless class on input', () => {
        expect(findInput().classes()).toContain('gl-search-box-by-type-input-borderless');
      });
    });
  });

  describe('clear icon component', () => {
    beforeEach(() => {
      createComponent({ value: 'somevalue' });
    });

    describe('when value is empty', () => {
      beforeEach(() => {
        createComponent({ value: '' });
      });

      it('is not rendered', () => {
        expect(findClearIcon().exists()).toBe(false);
      });
    });

    describe('when it is disabled', () => {
      beforeEach(() => {
        createComponent({ disabled: true, value: 'somevalue' });
      });

      it('is not rendered', () => {
        expect(findClearIcon().exists()).toBe(false);
      });
    });

    describe('when value is provided', () => {
      it('is rendered', () => {
        expect(findClearIcon().exists()).toBe(true);
      });
    });

    describe('when clicked', () => {
      beforeEach(() => {
        findClearIcon().vm.$emit('click', { stopPropagation: jest.fn() });
      });

      it('emits empty value', () => {
        expect(wrapper.emitted('input')).toEqual([['']]);
      });
    });

    describe('when focus inside the component', () => {
      beforeEach(() => {
        findInput().vm.$emit('focusin', { preventDefault: jest.fn() });
      });

      it('emits `focusin` event', () => {
        expect(wrapper.emitted('focus')).toBe(undefined);
        expect(wrapper.emitted('focusin')).toHaveLength(1);
      });
    });
    describe('when focus moves outside the component', () => {
      beforeEach(() => {
        findInput().vm.$emit('focusout', { preventDefault: jest.fn() });
      });

      it('emits `focusout` event', () => {
        expect(wrapper.emitted('blur')).toBe(undefined);

        expect(wrapper.emitted('focusout')).toHaveLength(1);
      });
    });

    describe('when tabbing inside the component back and forth', () => {
      beforeEach(() => {
        findInput().vm.$emit('focusout', {
          preventDefault: jest.fn(),
          relatedTarget: wrapper.vm.$refs.input.$el,
        });
        findClearIcon().vm.$emit('focusout', {
          preventDefault: jest.fn(),
          relatedTarget: wrapper.vm.$refs.clearButton.$el,
        });
      });

      it('does NOT emit `focusout` event', () => {
        expect(wrapper.emitted('focusout')).toBe(undefined);
      });
    });
  });

  describe('v-model', () => {
    beforeEach(() => {
      createComponent({ value: 'somevalue' }, mount);
    });

    it('syncs value prop to input value', async () => {
      wrapper.setProps({ value: newValue });
      await nextTick();

      expect(findInput().element.value).toEqual(newValue);
    });

    it(`emits ${modelEvent} event if input value changes`, () => {
      findInput().setValue(newValue);

      expect(wrapper.emitted('input')).toEqual([[newValue]]);
    });
  });

  // Regression test for https://gitlab.com/gitlab-org/gitlab-ui/-/issues/937 [CLOSED]
  describe('double input event bug', () => {
    let listener;

    beforeEach(() => {
      listener = jest.fn();
      createComponent({ listeners: { input: listener } }, mount);
      findInput().setValue(newValue);
    });

    it('only calls the listener once', () => {
      expect(listener.mock.calls).toEqual([[newValue]]);
    });
  });

  describe('debounce', () => {
    describe.each([10, 100, 1000])('given a debounce of %dms', (debounce) => {
      beforeEach(() => {
        jest.useFakeTimers();

        createComponent({ debounce }, mount);

        const input = findInput();
        input.element.value = newValue;
        input.trigger('input');
      });

      it(`emits a ${modelEvent} after the debounce delay`, () => {
        // Just before debounce completes
        jest.advanceTimersByTime(debounce - 1);
        expect(wrapper.emitted(modelEvent)).toBe(undefined);
        // Exactly when debounce completes
        jest.advanceTimersByTime(1);

        expect(wrapper.emitted(modelEvent)).toEqual([[newValue]]);
      });
    });
  });

  describe('lazy', () => {
    beforeEach(() => {
      createComponent({ lazy: true }, mount);

      const input = findInput();
      input.element.value = newValue;
      input.trigger('input');
    });

    it.each(['change', 'blur'])(`emits ${modelEvent} event after input's %s event`, (event) => {
      expect(wrapper.emitted(modelEvent)).toBe(undefined);

      findInput().trigger(event);

      expect(wrapper.emitted(modelEvent)).toEqual([[newValue]]);
    });
  });

  describe('when `isLoading` prop is provided', () => {
    beforeEach(() => {
      createComponent({ isLoading: true });
    });

    it('renders loading icon', () => {
      expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(true);
    });
  });

  describe('regular expression button active', () => {
    const regexButtonHandlerSpy = jest.fn();
    beforeEach(() => {
      createComponent({
        regexButtonIsVisible: true,
        regexButtonState: true,
        regexButtonHandler: regexButtonHandlerSpy,
      });
    });

    it('renders regular expression button', () => {
      expect(findRegulareExpressionToggle().exists()).toBe(true);
    });

    describe('when clicked', () => {
      beforeEach(() => {
        findRegulareExpressionToggle().vm.$emit('click');
      });

      it('triggers correct action', () => {
        expect(regexButtonHandlerSpy).toHaveBeenCalled();
      });
    });
  });

  describe.each([true, false])('regular expression button with state %s', (regexButtonState) => {
    beforeEach(() => {
      createComponent({ regexButtonIsVisible: true, regexButtonState });
    });

    it('sets aria-pressed to match the state', () => {
      expect(findRegulareExpressionToggle().attributes('aria-pressed')).toBe(
        String(regexButtonState),
      );
    });
  });
});
