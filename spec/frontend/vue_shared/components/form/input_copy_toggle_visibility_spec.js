import { nextTick } from 'vue';
import { GlFormInputGroup } from '@gitlab/ui';

import InputCopyToggleVisibility from '~/vue_shared/components/input_copy_toggle_visibility/input_copy_toggle_visibility.vue';
import SimpleCopyButton from '~/vue_shared/components/simple_copy_button.vue';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { copyToClipboard } from '~/lib/utils/copy_to_clipboard';

jest.mock('~/lib/utils/copy_to_clipboard');

describe('InputCopyToggleVisibility', () => {
  let wrapper;

  const valueProp = 'hR8x1fuJbzwu5uFKLf9e';

  const createComponent = ({ props, ...options } = {}) => {
    wrapper = mountExtended(InputCopyToggleVisibility, {
      propsData: props,
      ...options,
    });
  };

  const findFormInputGroup = () => wrapper.findComponent(GlFormInputGroup);
  const findFormInput = () => findFormInputGroup().findComponent('input');
  const findRevealButton = () =>
    wrapper.findByRole('button', {
      name: 'Click to reveal',
    });
  const findHideButton = () =>
    wrapper.findByRole('button', {
      name: 'Click to hide',
    });
  const findCopyButton = () => wrapper.findComponent(SimpleCopyButton);
  const triggerCopyShortcut = () => {
    // Mousetrap reads `which`. `mod+c` is `ctrl+c` outside of macOS, and 67 is `c`
    findFormInput().element.dispatchEvent(
      new KeyboardEvent('keydown', { ctrlKey: true, which: 67 }),
    );
  };

  function expectInputToBeMasked() {
    expect(findFormInput().classes()).toContain('input-copy-show-disc');
  }

  function expectInputToBeRevealed() {
    expect(findFormInput().classes()).not.toContain('input-copy-show-disc');
    expect(findFormInput().element.value).toBe(valueProp);
  }

  describe('when `value` prop is passed', () => {
    beforeEach(() => {
      createComponent({
        props: {
          value: valueProp,
        },
      });
    });

    it('hides the value with a password input', () => {
      expectInputToBeMasked();
    });

    it('does not set clipboard before copying', () => {
      expect(copyToClipboard).not.toHaveBeenCalled();
    });

    describe('when copying token via keyboard shortcut', () => {
      beforeEach(() => {
        triggerCopyShortcut();
      });

      it('sets clipboard', () => {
        expect(copyToClipboard).toHaveBeenCalledTimes(1);
      });
    });

    describe('copy button', () => {
      it('renders button with correct props passed', () => {
        expect(findCopyButton().props()).toMatchObject({
          text: valueProp,
          title: 'Copy',
        });
      });
    });
  });

  describe('when the value is revealed', () => {
    beforeEach(() => {
      createComponent({
        props: {
          value: valueProp,
          initialVisibility: true,
        },
      });
    });

    describe('when copying via keyboard shortcut', () => {
      beforeEach(() => {
        triggerCopyShortcut();
      });

      it('does not set clipboard', () => {
        expect(copyToClipboard).not.toHaveBeenCalled();
      });
    });
  });

  describe('with a readonly input', () => {
    describe('visibility toggle button', () => {
      beforeEach(() => {
        createComponent({
          props: {
            value: valueProp,
            readonly: true,
          },
          directives: {
            GlTooltip: createMockDirective('gl-tooltip'),
          },
        });
      });

      it('renders a reveal button', () => {
        const revealButton = findRevealButton();

        expect(revealButton.exists()).toBe(true);

        const tooltip = getBinding(revealButton.element, 'gl-tooltip');

        expect(tooltip.value).toBe('Click to reveal');
      });

      describe('when clicked', () => {
        let event;

        beforeEach(async () => {
          event = { stopPropagation: jest.fn() };
          await findRevealButton().trigger('click', event);
        });

        it('displays value', () => {
          expectInputToBeRevealed();
        });

        it('renders a hide button', () => {
          const hideButton = findHideButton();

          expect(hideButton.exists()).toBe(true);

          const tooltip = getBinding(hideButton.element, 'gl-tooltip');

          expect(tooltip.value).toBe('Click to hide');
        });

        it('emits `visibility-change` event', () => {
          expect(wrapper.emitted('visibility-change')[0]).toEqual([true]);
        });

        it('stops propagation on click event', () => {
          // in case the input is located in a dropdown or modal
          expect(event.stopPropagation).toHaveBeenCalledTimes(1);
        });
      });
    });

    describe('when `initialVisibility` prop is `true`', () => {
      const label = 'My label';
      beforeEach(() => {
        createComponent({
          props: {
            value: valueProp,
            initialVisibility: true,
            readonly: true,
            label,
            'label-for': 'my-input',
            formInputGroupProps: {
              id: 'my-input',
            },
          },
        });
      });

      it('displays value', () => {
        expectInputToBeRevealed();
      });

      describe('when input is clicked', () => {
        let mockSelect;

        beforeEach(async () => {
          mockSelect = jest.fn();
          findFormInput().element.select = mockSelect;
          await findFormInput().trigger('click');
        });

        it('selects input value', () => {
          expect(mockSelect).toHaveBeenCalled();
        });
      });

      describe('when label is clicked', () => {
        let mockSelect;

        beforeEach(async () => {
          mockSelect = jest.fn();
          findFormInput().element.select = mockSelect;
          await wrapper.find('label').trigger('click');
        });

        it('selects input value', () => {
          expect(mockSelect).toHaveBeenCalled();
        });
      });
    });
  });

  describe('with an editable input', () => {
    describe('and no `value` prop is passed', () => {
      beforeEach(() => {
        createComponent({
          props: {
            value: '',
            readonly: false,
          },
        });
      });

      it('displays value', () => {
        expect(findRevealButton().exists()).toBe(false);
        expect(findHideButton().exists()).toBe(true);

        const input = findFormInput();
        input.element.value = valueProp;
        input.trigger('input');

        expectInputToBeRevealed();
      });
    });

    describe('and `value` prop is passed', () => {
      describe('tooltip', () => {
        beforeEach(() => {
          createComponent({
            props: {
              value: valueProp,
              readonly: false,
            },
            directives: {
              GlTooltip: createMockDirective('gl-tooltip'),
            },
          });
        });

        it('renders a reveal button', () => {
          const revealButton = findRevealButton();

          expect(revealButton.exists()).toBe(true);

          const tooltip = getBinding(revealButton.element, 'gl-tooltip');

          expect(tooltip.value).toBe('Click to reveal');
        });

        it('renders a hide button once revealed', async () => {
          const revealButton = findRevealButton();
          await revealButton.trigger('click');
          await nextTick();

          const hideButton = findHideButton();
          expect(hideButton.exists()).toBe(true);

          const tooltip = getBinding(hideButton.element, 'gl-tooltip');

          expect(tooltip.value).toBe('Click to hide');
        });
      });

      describe('no tooltip', () => {
        beforeEach(() => {
          createComponent({
            props: {
              value: valueProp,
              readonly: false,
            },
          });
        });

        it('does not emit `input` event before editing', () => {
          expect(wrapper.emitted('input')).toBeUndefined();
        });

        describe('when editing', () => {
          const newVal = 'ding!';

          beforeEach(() => {
            const input = findFormInput();
            input.element.value = newVal;
            input.trigger('input');
          });

          it('emits `input` event', () => {
            expect(wrapper.emitted()).toHaveProperty('input');
            expect(wrapper.emitted('input')).toHaveLength(1);
            expect(wrapper.emitted('input')[0][0]).toBe(newVal);
          });
        });

        it('copies updated value to clipboard after editing', async () => {
          triggerCopyShortcut();

          expect(copyToClipboard).toHaveBeenLastCalledWith(valueProp);

          const updatedValue = 'wow amazing';
          wrapper.setProps({ value: updatedValue });
          await nextTick();

          triggerCopyShortcut();

          expect(copyToClipboard).toHaveBeenLastCalledWith(updatedValue);
        });

        it('masks the value', () => {
          expectInputToBeMasked();
        });

        describe('when input is clicked', () => {
          const selectionStart = 2;
          const selectionEnd = 4;
          let input;

          beforeEach(async () => {
            input = findFormInput();

            input.element.setSelectionRange(selectionStart, selectionEnd);
            await input.trigger('click');
          });

          it('shows the actual value', () => {
            expect(input.element.value).toBe(valueProp);
          });

          it('ensures the selection start/end are in the correct position once the actual value has been revealed', () => {
            expect(input.element.selectionStart).toBe(selectionStart);
            expect(input.element.selectionEnd).toBe(selectionEnd);
          });
        });
      });
    });

    describe('and the input is invalid', () => {
      beforeEach(() => {
        createComponent({
          props: {
            value: '',
            readonly: false,
            formInputGroupProps: { state: false },
          },
          attrs: {
            'invalid-feedback': 'Oh no, something is invalid',
          },
        });
      });

      it('should add class to force validation message visibility', () => {
        expect(wrapper.classes('input-copy-toggle-visibility-is-invalid')).toBe(true);
      });
    });
  });

  describe('when `showToggleVisibilityButton` is `false`', () => {
    beforeEach(() => {
      createComponent({
        props: {
          value: valueProp,
          showToggleVisibilityButton: false,
        },
      });
    });

    it('does not render visibility toggle button', () => {
      expect(findRevealButton().exists()).toBe(false);
      expect(findHideButton().exists()).toBe(false);
    });

    it('displays value', () => {
      expectInputToBeRevealed();
    });
  });

  describe('when `showCopyButton` is `false`', () => {
    beforeEach(() => {
      createComponent({
        props: {
          showCopyButton: false,
        },
      });
    });

    it('does not render copy button', () => {
      expect(findCopyButton().exists()).toBe(false);
    });
  });

  describe('without `size`', () => {
    beforeEach(() => {
      createComponent();
    });

    it('passes no `size` prop', () => {
      expect(findFormInput().props('width')).toBe(null);
    });
  });

  describe('with `size`', () => {
    beforeEach(() => {
      createComponent({ props: { size: 'md' } });
    });

    it('passes `size` prop to the input', () => {
      expect(findFormInput().props('width')).toBe('md');
    });
  });

  it('passes `formInputGroupProps` prop only to the input', () => {
    createComponent({
      props: {
        formInputGroupProps: {
          name: 'Foo bar',
          'data-testid': 'Foo bar',
          class: 'Foo bar',
          id: 'Foo bar',
        },
      },
    });

    expect(findFormInput().attributes()).toMatchObject({
      name: 'Foo bar',
      'data-testid': 'Foo bar',
      class: expect.stringContaining('Foo bar'),
      id: 'Foo bar',
    });

    const attributesInputGroup = findFormInputGroup().attributes();
    expect(attributesInputGroup.name).toBeUndefined();
    expect(attributesInputGroup['data-testid']).toBeUndefined();
    expect(attributesInputGroup.class).not.toContain('Foo bar');
    expect(attributesInputGroup.id).toBeUndefined();
  });

  it('passes `copyButtonTitle` prop to `ClipboardButton`', () => {
    createComponent({
      props: {
        copyButtonTitle: 'Copy token',
      },
    });

    expect(findCopyButton().props('title')).toBe('Copy token');
  });

  it('renders slots in `gl-form-group`', () => {
    const description = 'Mock input description';
    createComponent({
      slots: {
        description,
      },
    });

    expect(wrapper.findByText(description).exists()).toBe(true);
  });
});
