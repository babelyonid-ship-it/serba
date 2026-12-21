import { nextTick } from 'vue';
import { GlForm } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import TriageProfileForm from 'ee/security_configuration/components/scan_profiles/triage_profile_form.vue';

describe('TriageProfileForm', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(TriageProfileForm, {
      propsData: {
        submitText: 'Create profile',
        profileType: 'Automated Triage and Remediation',
        managedBy: 'Tanuki Tech',
        ...props,
      },
      stubs: { GlForm },
    });
  };

  const findName = () => wrapper.findComponentByTestId('triage-profile-name-input');
  const findDescription = () => wrapper.findComponentByTestId('triage-profile-description-input');
  const findSave = () => wrapper.findComponentByTestId('triage-profile-form-save');
  const findCancel = () => wrapper.findComponentByTestId('triage-profile-form-cancel');

  it('prefills the fields', () => {
    createComponent({ initialName: 'Copy', initialDescription: 'Desc' });

    expect(findName().attributes('value')).toBe('Copy');
    expect(findDescription().attributes('value')).toBe('Desc');
  });

  it('shows the read-only profile type and manager', () => {
    createComponent();

    expect(wrapper.findByTestId('triage-profile-form-type').text()).toBe(
      'Automated Triage and Remediation',
    );
    expect(wrapper.findByTestId('triage-profile-form-managed-by').text()).toBe('Tanuki Tech');
  });

  it('shows the submit text', () => {
    createComponent({ submitText: 'Duplicate profile' });

    expect(findSave().text()).toBe('Duplicate profile');
  });

  it('emits save with the entered values', async () => {
    createComponent({ initialName: 'Copy', initialDescription: 'Desc' });
    findName().vm.$emit('input', 'New name');
    findDescription().vm.$emit('input', 'New description');
    await wrapper.findComponent(GlForm).vm.$emit('submit', { preventDefault: jest.fn() });

    expect(wrapper.emitted('save')).toEqual([
      [{ name: 'New name', description: 'New description' }],
    ]);
  });

  describe('when the name is empty', () => {
    it.each`
      name    | description
      ${''}   | ${'Desc'}
      ${'  '} | ${''}
    `('disables the submit button for name "$name"', ({ name, description }) => {
      createComponent({ initialName: name, initialDescription: description });

      expect(findSave().props('disabled')).toBe(true);
    });

    it('does not emit save on submit', async () => {
      createComponent({ initialDescription: 'Desc' });
      await wrapper.findComponent(GlForm).vm.$emit('submit', { preventDefault: jest.fn() });

      expect(wrapper.emitted('save')).toBeUndefined();
    });

    it('enables the submit button once a name is entered', async () => {
      createComponent();
      findName().vm.$emit('input', 'New name');
      await nextTick();

      expect(findSave().props('disabled')).toBe(false);
    });
  });

  it('allows an empty description', async () => {
    createComponent({ initialName: 'Copy' });
    await wrapper.findComponent(GlForm).vm.$emit('submit', { preventDefault: jest.fn() });

    expect(wrapper.emitted('save')).toEqual([[{ name: 'Copy', description: '' }]]);
  });

  it('emits cancel', () => {
    createComponent();
    findCancel().vm.$emit('click');

    expect(wrapper.emitted('cancel')).toHaveLength(1);
  });

  it('disables cancel and shows loading while saving', () => {
    createComponent({ isSaving: true });

    expect(findCancel().props('disabled')).toBe(true);
    expect(findSave().props('loading')).toBe(true);
  });

  describe('with submit disabled', () => {
    it('disables save', () => {
      createComponent({ initialName: 'Copy', isSubmitDisabled: true });

      expect(findSave().props('disabled')).toBe(true);
    });
  });

  describe('tooltip on save', () => {
    const fieldsReason = 'Fix the highlighted fields.';
    const findSaveWrapper = () => wrapper.findByTestId('triage-profile-form-save-wrapper');

    describe('with submit disabled and a reason', () => {
      beforeEach(() => {
        createComponent({
          initialName: 'Copy',
          isSubmitDisabled: true,
          submitDisabledReason: fieldsReason,
        });
      });

      it('gives the reason', () => {
        expect(findSaveWrapper().attributes('title')).toBe(fieldsReason);
      });

      it('makes the wrapper focusable', () => {
        expect(findSaveWrapper().attributes('tabindex')).toBe('0');
      });
    });

    describe('with submit disabled and no reason', () => {
      beforeEach(() => {
        createComponent({ initialName: 'Copy', isSubmitDisabled: true });
      });

      it('gives none', () => {
        expect(findSaveWrapper().attributes('title')).toBe('');
      });

      it('does not make the wrapper focusable', () => {
        expect(findSaveWrapper().attributes('tabindex')).toBeUndefined();
      });
    });

    describe('with submit enabled', () => {
      beforeEach(() => {
        createComponent({ initialName: 'Copy', submitDisabledReason: fieldsReason });
      });

      it('gives none', () => {
        expect(findSaveWrapper().attributes('title')).toBe('');
      });

      it('does not make the wrapper focusable', () => {
        expect(findSaveWrapper().attributes('tabindex')).toBeUndefined();
      });
    });

    describe('with an empty name', () => {
      it('asks for a name', () => {
        createComponent();

        expect(findSaveWrapper().attributes('title')).toBe('Give the profile a name.');
      });

      it('makes the wrapper focusable', () => {
        createComponent();

        expect(findSaveWrapper().attributes('tabindex')).toBe('0');
      });

      it('asks for a name before the other reason', () => {
        createComponent({ isSubmitDisabled: true, submitDisabledReason: fieldsReason });

        expect(findSaveWrapper().attributes('title')).toBe('Give the profile a name.');
      });

      it('gives the other reason once a name is entered', async () => {
        createComponent({ isSubmitDisabled: true, submitDisabledReason: fieldsReason });
        findName().vm.$emit('input', 'New name');
        await nextTick();

        expect(findSaveWrapper().attributes('title')).toBe(fieldsReason);
      });

      it('gives no reason once a name is entered', async () => {
        createComponent();
        findName().vm.$emit('input', 'New name');
        await nextTick();

        expect(findSaveWrapper().attributes('title')).toBe('');
      });
    });
  });
});
