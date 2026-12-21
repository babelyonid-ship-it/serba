import { GlAlert, GlModal, GlSprintf } from '@gitlab/ui';
import { RENDER_ALL_SLOTS_TEMPLATE, stubComponent } from 'helpers/stub_component';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SigningKeyDeleteModal from 'ee/packages_and_registries/artifact_registry/repositories/signing_keys/signing_key_delete_modal.vue';
import { mockRpmSigningKey } from '../../mock_data';

describe('ArtifactRegistrySigningKeyDeleteModal', () => {
  let wrapper;

  const findModal = () => wrapper.findComponent(GlModal);
  const findQuestion = () => wrapper.findByTestId('signing-key-delete-question');
  const findErrors = () => wrapper.findComponent(GlAlert);

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(SigningKeyDeleteModal, {
      propsData: { visible: true, signingKey: mockRpmSigningKey(), ...props },
      stubs: {
        GlModal: stubComponent(GlModal, { template: RENDER_ALL_SLOTS_TEMPLATE }),
        GlSprintf,
      },
    });
  };

  const hide = () => {
    const event = { preventDefault: jest.fn() };
    findModal().vm.$emit('hide', event);

    return event;
  };

  it('is a medium modal that an overlay click does not close', () => {
    createComponent();

    expect(findModal().props()).toMatchObject({
      visible: true,
      title: 'Delete signing key?',
      size: 'md',
    });
    expect(findModal().attributes()).toHaveProperty('no-close-on-backdrop');
  });

  it('offers Cancel and a danger Delete signing key action', () => {
    createComponent();

    expect(findModal().props('actionCancel')).toEqual({ text: 'Cancel' });
    expect(findModal().props('actionPrimary')).toEqual({
      text: 'Delete signing key',
      attributes: { variant: 'danger', loading: false },
    });
  });

  it('asks to delete the key by name', () => {
    createComponent();

    expect(findQuestion().text()).toBe(
      'Are you sure you want to delete the signing key release-key? This action cannot be undone.',
    );
    expect(findQuestion().find('strong').text()).toBe('release-key');
  });

  it('renders no alert without errors', () => {
    createComponent();

    expect(findErrors().exists()).toBe(false);
  });

  it('shows one error as plain text in a danger alert that cannot be dismissed', () => {
    createComponent({ errors: ['Signing key is in use.'] });

    expect(findErrors().props()).toMatchObject({ variant: 'danger', dismissible: false });
    expect(findErrors().text()).toBe('Signing key is in use.');
    expect(findErrors().find('li').exists()).toBe(false);
    expect(findQuestion().exists()).toBe(true);
  });

  it('lists several errors', () => {
    createComponent({ errors: ['Signing key is in use.', 'Try again later.'] });

    expect(
      findErrors()
        .findAll('li')
        .wrappers.map((li) => li.text()),
    ).toEqual(['Signing key is in use.', 'Try again later.']);
  });

  it('returns focus to the control that opened it', () => {
    const returnFocus = '#signing-key-actions-1-0';
    createComponent({ returnFocus });

    expect(findModal().vm.$attrs['return-focus']).toBe(returnFocus);
  });

  it('does not ask to delete on its own', () => {
    createComponent();

    expect(wrapper.emitted('confirm')).toBeUndefined();
  });

  describe('when confirmed', () => {
    const event = { preventDefault: jest.fn() };

    beforeEach(() => {
      createComponent();
      findModal().vm.$emit('primary', event);
    });

    it('asks to delete and stays open for the result', () => {
      expect(wrapper.emitted('confirm')).toEqual([[]]);
      expect(event.preventDefault).toHaveBeenCalled();
    });
  });

  it('reports a close and the end of its closing', () => {
    createComponent();

    findModal().vm.$emit('change', false);
    findModal().vm.$emit('hidden');

    expect(wrapper.emitted('change')).toEqual([[false]]);
    expect(wrapper.emitted('hidden')).toEqual([[]]);
  });

  describe('while the delete is in flight', () => {
    beforeEach(() => {
      createComponent({ loading: true });
    });

    it('shows the action as loading', () => {
      expect(findModal().props('actionPrimary').attributes.loading).toBe(true);
    });

    it('stays open', () => {
      expect(hide().preventDefault).toHaveBeenCalled();
    });
  });

  describe('when no delete is in flight', () => {
    beforeEach(() => {
      createComponent();
    });

    it('can close', () => {
      expect(hide().preventDefault).not.toHaveBeenCalled();
    });
  });
});
