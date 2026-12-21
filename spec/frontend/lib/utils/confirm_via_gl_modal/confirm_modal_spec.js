import { GlModal } from '@gitlab/ui';
import { mount } from '@vue/test-utils';
import ConfirmModal from '~/lib/utils/confirm_via_gl_modal/confirm_modal.vue';

describe('Confirm Modal', () => {
  let wrapper;
  let modal;
  const SECONDARY_TEXT = 'secondaryText';
  const SECONDARY_VARIANT = 'danger';

  const createComponent = ({
    primaryText,
    primaryVariant,
    secondaryText,
    secondaryVariant,
    title,
    size,
    hideCancel = false,
  } = {}) => {
    wrapper = mount(ConfirmModal, {
      propsData: {
        primaryText,
        primaryVariant,
        secondaryText,
        secondaryVariant,
        hideCancel,
        title,
        size,
      },
    });
  };

  const findGlModal = () => wrapper.findComponent(GlModal);

  describe('Modal events', () => {
    beforeEach(() => {
      createComponent();
      modal = findGlModal();
    });

    it('should emit `confirmed` event on `primary` modal event', () => {
      findGlModal().vm.$emit('primary');
      expect(wrapper.emitted('confirmed')).toHaveLength(1);
    });

    it('should emit closed` event on `hidden` modal event', () => {
      modal.vm.$emit('hidden');
      expect(wrapper.emitted('closed')).toHaveLength(1);
    });
  });

  describe('Custom properties', () => {
    describe('when custom primary text and variant are provided', () => {
      const primaryText = "Let's do it!";
      const primaryVariant = 'danger';

      beforeEach(() => {
        createComponent({ primaryText, primaryVariant });
      });

      it('should pass correct custom primary text & button variant to the modal', () => {
        const customProps = findGlModal().props('actionPrimary');
        expect(customProps.text).toBe(primaryText);
        expect(customProps.attributes.variant).toBe(primaryVariant);
      });
    });

    describe('when no custom primary text and variant are provided', () => {
      beforeEach(() => {
        createComponent();
      });

      it('should pass default primary text & button variant to the modal', () => {
        const customProps = findGlModal().props('actionPrimary');
        expect(customProps.text).toBe('OK');
        expect(customProps.attributes.variant).toBe('confirm');
      });
    });

    describe('when `hideCancel` is set', () => {
      beforeEach(() => {
        createComponent({ hideCancel: true });
      });

      it('should hide the cancel button', () => {
        const props = findGlModal().props();

        expect(props.actionCancel).toBeNull();
      });
    });

    describe('when secondary Text is not set', () => {
      beforeEach(() => {
        createComponent();
      });

      it('should not show secondary Button', () => {
        const props = findGlModal().props();
        expect(props.actionSecondary).toBeNull();
      });
    });

    describe('when secondaryText is set', () => {
      beforeEach(() => {
        createComponent({ secondaryText: SECONDARY_TEXT, secondaryVariant: SECONDARY_VARIANT });
      });

      it('should show secondary Button', () => {
        const actionSecondary = findGlModal().props('actionSecondary');
        expect(actionSecondary.text).toEqual(SECONDARY_TEXT);
        expect(actionSecondary.attributes.variant).toEqual(SECONDARY_VARIANT);
      });
    });

    describe('when the `title` prop is set', () => {
      const title = 'Modal title';

      beforeEach(() => {
        createComponent({ title });
      });

      it('should set the modal title', () => {
        expect(findGlModal().props().title).toBe(title);
      });
    });

    describe('when no `size` prop is set', () => {
      beforeEach(() => {
        createComponent();
      });

      it('should set modal size to `sm` by default', () => {
        expect(findGlModal().props('size')).toBe('sm');
      });
    });

    describe('when `size` prop is set', () => {
      beforeEach(() => {
        createComponent({ size: 'md' });
      });

      it('should set modal size', () => {
        expect(findGlModal().props('size')).toBe('md');
      });
    });
  });
});
