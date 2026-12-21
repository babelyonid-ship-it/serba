import { GlModal } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import ResetConfirmationModal from '~/integrations/edit/components/reset_confirmation_modal.vue';

describe('ResetConfirmationModal', () => {
  let wrapper;

  const createComponent = ({ propsData = {} } = {}) => {
    wrapper = shallowMount(ResetConfirmationModal, { propsData });
  };

  const findGlModal = () => wrapper.findComponent(GlModal);

  describe('by default', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders GlModal with the copy about inheriting projects', () => {
      expect(findGlModal().attributes('title')).toBe('Reset integration?');
      expect(findGlModal().text()).toContain(
        'Resetting this integration will clear the settings and deactivate this integration.',
      );
      expect(findGlModal().text()).toContain(
        'All projects inheriting these settings will also be reset.',
      );
      expect(findGlModal().text()).toContain(
        'Projects using custom settings will not be affected.',
      );
    });

    describe('when `primary` event is emitted on GlModal', () => {
      beforeEach(() => {
        findGlModal().vm.$emit('primary');
      });

      it('emits `reset` event', () => {
        expect(wrapper.emitted('reset')).toHaveLength(1);
      });
    });
  });

  describe('when the integration is not propagated', () => {
    beforeEach(() => {
      createComponent({ propsData: { propagatable: false } });
    });

    it('renders GlModal without the copy about projects', () => {
      expect(findGlModal().text()).toBe(
        'Resetting this integration will clear the settings and deactivate this integration.',
      );
    });
  });
});
