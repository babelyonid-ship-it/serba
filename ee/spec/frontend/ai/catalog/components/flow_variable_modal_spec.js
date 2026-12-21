import { nextTick } from 'vue';
import {
  GlAlert,
  GlFormGroup,
  GlFormPasswordInput,
  GlFormRadioGroup,
  GlFormTextarea,
  GlModal,
} from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import FlowVariableModal from 'ee/ai/catalog/components/flow_variable_modal.vue';

const CANNOT_MASK_MESSAGE =
  'Unable to create masked variable because the value must have at least 8 characters and no spaces. To save it, select Visible.';

describe('FlowVariableModal', () => {
  let wrapper;

  const variable = {
    id: 'gid://gitlab/Ai::Catalog::ItemConsumerVariable/1',
    key: 'API_ORG',
    masked: false,
    value: 'gitlab-analytics',
  };

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(FlowVariableModal, {
      propsData: { visible: false, existingKeys: ['TAKEN'], ...props },
    });
  };

  const findModal = () => wrapper.findComponent(GlModal);
  const findFormGroup = (label) =>
    wrapper.findAllComponents(GlFormGroup).wrappers.find((group) => group.props('label') === label);
  const findKeyInput = () => wrapper.findComponentByTestId('variable-key-input');
  const findValueInput = () => wrapper.findComponentByTestId('variable-value-input');
  const findVisibility = () => wrapper.findComponent(GlFormRadioGroup);
  const findServerErrors = () => wrapper.findComponent(GlAlert);
  const findKeyError = () => findFormGroup('Key').props('invalidFeedback');
  const findValueError = () => findFormGroup('Value').props('invalidFeedback');

  const show = async () => {
    await wrapper.setProps({ visible: true });
  };
  const submit = async () => {
    findModal().vm.$emit('primary', { preventDefault: jest.fn() });
    await nextTick();
  };
  const hide = () => {
    const event = { preventDefault: jest.fn() };
    findModal().vm.$emit('hide', event);
    return event;
  };
  const fill = async ({ key, value, masked } = {}) => {
    if (key !== undefined) findKeyInput().vm.$emit('input', key);
    if (masked !== undefined) {
      findVisibility().vm.$emit('input', masked ? 'masked' : 'visible');
      await nextTick();
    }
    if (value !== undefined) findValueInput().vm.$emit('input', value);
    await nextTick();
  };

  describe('while saving', () => {
    beforeEach(async () => {
      createComponent({ loading: true });
      await show();
    });

    it('disables Cancel', () => {
      expect(findModal().props('actionCancel').attributes.disabled).toBe(true);
    });

    it('disables the fields, so edits made during the save are not lost', () => {
      expect(findKeyInput().props('disabled')).toBe(true);
      expect(findValueInput().props('disabled')).toBe(true);
      expect(findVisibility().props('disabled')).toBe(true);
    });

    describe('when hidden', () => {
      let event;

      beforeEach(() => {
        event = hide();
      });

      it('stays open, so an error from the save is shown', () => {
        expect(event.preventDefault).toHaveBeenCalled();
      });
    });
  });

  describe('when hidden while not saving', () => {
    let event;

    beforeEach(async () => {
      createComponent();
      await show();
      event = hide();
    });

    it('can be closed', () => {
      expect(event.preventDefault).not.toHaveBeenCalled();
    });
  });

  describe('adding', () => {
    beforeEach(async () => {
      createComponent();
      await show();
    });

    it('stops the browser from filling the value with a saved password', () => {
      expect(findValueInput().attributes('autocomplete')).toBe('new-password');
    });

    it('selects Masked by default', () => {
      expect(findVisibility().props('checked')).toBe('masked');
      expect(wrapper.findComponent(GlFormPasswordInput).exists()).toBe(true);
    });

    it('explains that run variables override the same key', () => {
      expect(findFormGroup('Key').props('description')).toBe(
        'A variable that GitLab sets for the run overrides a variable with the same key.',
      );
    });

    describe.each`
      key                | message
      ${''}              | ${'Enter a key.'}
      ${'1BAD-KEY'}      | ${"A variable key can only contain letters, numbers, and '_', and can't start with a number."}
      ${'TAKEN'}         | ${'This flow already has a variable named TAKEN.'}
      ${'A'.repeat(256)} | ${'Key must be 255 characters or fewer.'}
    `('with the key "$key"', ({ key, message }) => {
      beforeEach(async () => {
        await fill({ key, value: 'secret-value-1' });
        await submit();
      });

      it('shows the key error', () => {
        expect(findKeyError()).toBe(message);
      });

      it('does not submit', () => {
        expect(wrapper.emitted('submit')).toBeUndefined();
      });
    });

    describe('with an empty value', () => {
      beforeEach(async () => {
        await fill({ key: 'NEW' });
        await submit();
      });

      it('shows the value error', () => {
        expect(findValueError()).toBe('Enter a value.');
      });

      it('does not submit', () => {
        expect(wrapper.emitted('submit')).toBeUndefined();
      });
    });

    describe('when Visible is selected with a value of only spaces', () => {
      beforeEach(async () => {
        await fill({ key: 'NEW', masked: false, value: '   ' });
        await submit();
      });

      it('shows the value error', () => {
        expect(findValueError()).toBe('Enter a value.');
      });

      it('does not submit', () => {
        expect(wrapper.emitted('submit')).toBeUndefined();
      });
    });

    describe.each(['abc 123', 'my secret value!', 'abc!123', '🟦🟦🟦🟦'])(
      'with the unmaskable value %p',
      (value) => {
        beforeEach(async () => {
          await fill({ key: 'NEW', value });
          await submit();
        });

        it('explains why it cannot be masked', () => {
          expect(findValueError()).toBe(CANNOT_MASK_MESSAGE);
        });
      },
    );

    describe.each`
      description                                      | value
      ${'characters outside the Base64 alphabet'}      | ${'abc!1234#'}
      ${'non-ASCII whitespace, as the backend allows'} | ${'abc\u00a0defgh'}
    `('with a masked value that has $description', ({ value }) => {
      beforeEach(async () => {
        await fill({ key: 'NEW', value });
        await submit();
      });

      it('submits it masked', () => {
        expect(wrapper.emitted('submit')).toEqual([[{ key: 'NEW', value, masked: true }]]);
      });
    });

    describe('with 4,000 emoji, counted as one character each like the backend', () => {
      const value = '🟦'.repeat(4000);

      beforeEach(async () => {
        await fill({ key: 'NEW', masked: false, value });
        await submit();
      });

      it('submits it', () => {
        expect(wrapper.emitted('submit')).toEqual([[{ key: 'NEW', value, masked: false }]]);
      });
    });

    describe.each`
      description                                    | value
      ${'6,000 emoji'}                               | ${'🟦'.repeat(6000)}
      ${"3,000 '<', which the backend JSON-escapes"} | ${'<'.repeat(3000)}
    `('with $description, over the 16 KB JSON size limit', ({ value }) => {
      beforeEach(async () => {
        await fill({ key: 'NEW', masked: false, value });
        await submit();
      });

      it('shows the size error', () => {
        expect(findValueError()).toBe('Value must be 16 KB or smaller.');
      });

      it('does not submit', () => {
        expect(wrapper.emitted('submit')).toBeUndefined();
      });
    });

    describe('when Visible is selected with a multiline value', () => {
      beforeEach(async () => {
        await fill({ key: 'NEW', masked: false, value: 'line one\nline two' });
        await submit();
      });

      it('uses a textarea', () => {
        expect(wrapper.findComponent(GlFormTextarea).exists()).toBe(true);
      });

      it('keeps the line breaks', () => {
        expect(wrapper.emitted('submit')).toEqual([
          [{ key: 'NEW', value: 'line one\nline two', masked: false }],
        ]);
      });
    });

    describe('when not masked', () => {
      beforeEach(async () => {
        await fill({ key: 'NEW', masked: false, value: 'abc' });
        await submit();
      });

      it('accepts a short value', () => {
        expect(wrapper.emitted('submit')).toEqual([[{ key: 'NEW', value: 'abc', masked: false }]]);
      });
    });

    describe('with a valid variable', () => {
      beforeEach(async () => {
        await fill({ key: ' NEW ', value: 'secret-value-1' });
        await submit();
      });

      it('submits it with the key trimmed', () => {
        expect(wrapper.emitted('submit')).toEqual([
          [{ key: 'NEW', value: 'secret-value-1', masked: true }],
        ]);
      });
    });
  });

  describe('editing', () => {
    beforeEach(async () => {
      createComponent({ variable });
      await show();
    });

    it('shows the key read-only', () => {
      expect(findKeyInput().props()).toMatchObject({ value: 'API_ORG', readonly: true });
    });

    describe('when left blank', () => {
      beforeEach(async () => {
        await submit();
      });

      it('keeps the current value', () => {
        expect(wrapper.emitted('submit')).toEqual([[{ id: variable.id, masked: false }]]);
      });
    });

    describe('when masking the current value', () => {
      beforeEach(async () => {
        await fill({ masked: true });
        await submit();
      });

      it('does not ask for the value again', () => {
        expect(wrapper.emitted('submit')).toEqual([[{ id: variable.id, masked: true }]]);
      });
    });

    describe('with a new value', () => {
      beforeEach(async () => {
        await fill({ value: 'new-value' });
        await submit();
      });

      it('sends the new value', () => {
        expect(wrapper.emitted('submit')).toEqual([
          [{ id: variable.id, value: 'new-value', masked: false }],
        ]);
      });
    });
  });

  describe('editing a visible variable whose value cannot be masked', () => {
    beforeEach(async () => {
      createComponent({ variable: { ...variable, value: 'short' } });
      await show();
      await fill({ masked: true });
      await submit();
    });

    it('refuses to mask it', () => {
      expect(findValueError()).toBe(CANNOT_MASK_MESSAGE);
      expect(wrapper.emitted('submit')).toBeUndefined();
    });
  });

  describe('editing a masked variable', () => {
    beforeEach(async () => {
      createComponent({ variable: { ...variable, masked: true } });
      await show();
    });

    describe('when making it visible without a value', () => {
      beforeEach(async () => {
        await fill({ masked: false });
        await submit();
      });

      it('asks for the value again', () => {
        expect(findValueError()).toBe('Enter the value again to make it visible.');
        expect(wrapper.emitted('submit')).toBeUndefined();
      });
    });

    describe('when making it visible with a new value', () => {
      beforeEach(async () => {
        await fill({ masked: false, value: 'plain value' });
        await submit();
      });

      it('sends the new value with visibility', () => {
        expect(wrapper.emitted('submit')).toEqual([
          [{ id: variable.id, value: 'plain value', masked: false }],
        ]);
      });
    });
  });

  describe('with errors from the server', () => {
    beforeEach(async () => {
      createComponent({ serverErrors: ['Variables key is reserved'] });
      await show();
    });

    it('shows them in the alert', () => {
      expect(findServerErrors().text()).toBe('Variables key is reserved');
    });
  });

  describe('with key errors from the server', () => {
    const reserved = 'Key is reserved by GitLab. Use a different name';

    beforeEach(async () => {
      createComponent();
      await show();
      await wrapper.setProps({ keyServerErrors: [reserved] });
    });

    it('shows them under the key, not in the alert', () => {
      expect(findKeyError()).toBe(reserved);
      expect(findKeyInput().props('state')).toBe(false);
      expect(findServerErrors().exists()).toBe(false);
    });

    describe('when the key changes', () => {
      beforeEach(async () => {
        await fill({ key: 'OTHER' });
      });

      it('hides them', () => {
        expect(findKeyError()).toBeNull();
        expect(findKeyInput().props('state')).toBe(true);
      });
    });

    describe('when the next submit fails validation', () => {
      beforeEach(async () => {
        await fill({ key: 'TAKEN', value: 'secret-value-1' });
        await submit();
      });

      it('shows the form error instead', () => {
        expect(findKeyError()).toBe('This flow already has a variable named TAKEN.');
      });
    });
  });

  describe('with errors from the server in the alert', () => {
    beforeEach(async () => {
      createComponent();
      await show();
      await wrapper.setProps({ serverErrors: ['Key is reserved by GitLab'] });
    });

    describe.each`
      field           | change
      ${'key'}        | ${{ key: 'OTHER' }}
      ${'value'}      | ${{ value: 'other-value-1' }}
      ${'visibility'} | ${{ masked: false }}
    `('when the $field changes', ({ change }) => {
      beforeEach(async () => {
        await fill(change);
      });

      it('hides them', () => {
        expect(findServerErrors().exists()).toBe(false);
      });
    });

    describe('when the next submit fails validation', () => {
      beforeEach(async () => {
        await fill({ key: 'TAKEN', value: 'secret-value-1' });
        await submit();
      });

      it('keeps them hidden and shows the form error', () => {
        expect(findServerErrors().exists()).toBe(false);
        expect(findKeyError()).toBe('This flow already has a variable named TAKEN.');
      });
    });

    describe('when the next submit returns new errors', () => {
      beforeEach(async () => {
        await fill({ key: 'SENTRY_ORG', value: 'secret-value-1' });
        await submit();
        await wrapper.setProps({ serverErrors: ['Key is already used'] });
      });

      it('shows the new errors', () => {
        expect(findServerErrors().text()).toBe('Key is already used');
      });
    });
  });
});
