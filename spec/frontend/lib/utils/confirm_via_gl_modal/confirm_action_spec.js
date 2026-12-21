import { nextTick } from 'vue';
import { shallowMount } from '@vue/test-utils';
import waitForPromises from 'helpers/wait_for_promises';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import { createConfirmAction } from '~/lib/utils/confirm_via_gl_modal/confirm_action';
import ConfirmModal from '~/lib/utils/confirm_via_gl_modal/confirm_modal.vue';

const { bindInternalEventDocument } = useMockInternalEventsTracking();

describe('confirmAction', () => {
  let wrapper;
  let confirActionPromise;
  let modal;

  const confirmAction = createConfirmAction({
    mountFn: (Component) => {
      wrapper = shallowMount(Component);

      return wrapper;
    },
    destroyFn: (instance) => {
      instance.destroy();
    },
  });

  const findConfirmModal = () => wrapper.findComponent(ConfirmModal);
  // It's not clear why Wrapper#props() isn't working for ConfirmModal
  // under VTU@2. We need to inspect its $attrs instead.
  const getConfirmModalProps = () => modal.vm.$attrs;

  const renderRootComponent = async (message, opts) => {
    confirActionPromise = confirmAction(message, opts);
    // Wait for the async ConfirmModal component to resolve and render.
    await waitForPromises();
    await nextTick();
    modal = findConfirmModal();
  };

  it('creates a ConfirmModal with message as slot', async () => {
    const message = 'Bonjour le monde!';
    await renderRootComponent(message);

    expect(modal.text()).toContain(message);
  });

  it('creates a ConfirmModal with props', async () => {
    const options = {
      primaryBtnText: 'primaryBtnText',
      primaryBtnVariant: 'info',
      secondaryBtnText: 'secondaryBtnText',
      secondaryBtnVariant: 'success',
      cancelBtnText: 'cancelBtnText',
      cancelBtnVariant: 'danger',
      modalHtmlMessage: '<strong>Hello</strong>',
      title: 'title',
      hideCancel: true,
      size: 'md',
    };
    await renderRootComponent('', options);
    expect(getConfirmModalProps()).toEqual(
      expect.objectContaining({
        primaryText: options.primaryBtnText,
        primaryVariant: options.primaryBtnVariant,
        secondaryText: options.secondaryBtnText,
        secondaryVariant: options.secondaryBtnVariant,
        cancelText: options.cancelBtnText,
        cancelVariant: options.cancelBtnVariant,
        modalHtmlMessage: options.modalHtmlMessage,
        title: options.title,
        hideCancel: options.hideCancel,
        size: options.size,
      }),
    );
  });

  describe('when the modal emits `closed`', () => {
    beforeEach(async () => {
      await renderRootComponent('');

      modal.vm.$emit('closed');
    });

    it('resolves the promise with false', async () => {
      await expect(confirActionPromise).resolves.toBe(false);
    });
  });

  describe('when the modal emits `confirmed` before `closed`', () => {
    beforeEach(async () => {
      await renderRootComponent('');

      modal.vm.$emit('confirmed');
      modal.vm.$emit('closed');
    });

    it('resolves the promise with true', async () => {
      await expect(confirActionPromise).resolves.toBe(true);
    });
  });

  describe('when the modal emits `confirmed` and an event name is provided', () => {
    let trackEventSpy;

    beforeEach(async () => {
      const trackingEvent = {
        name: 'unprotect_branch',
        label: 'repository_settings',
      };
      await renderRootComponent('', { trackingEvent });
      ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));

      modal.vm.$emit('confirmed');
    });

    it('emits a tracking event', () => {
      expect(trackEventSpy).toHaveBeenCalledWith('unprotect_branch', {
        label: 'repository_settings',
      });
    });
  });
});
