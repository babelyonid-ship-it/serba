import { shallowMount } from '@vue/test-utils';
import { GlModal } from '@gitlab/ui';
import CreateWorkItemCancelConfirmationModal from '~/work_items/components/create_work_item_cancel_confirmation_modal.vue';
import { WORK_ITEM_TYPE_NAME_EPIC, WORK_ITEM_TYPE_NAME_ISSUE } from '~/work_items/constants';

describe('CreateWorkItemCancelConfirmationModal', () => {
  let wrapper;

  const findComponent = () => wrapper.findComponent(CreateWorkItemCancelConfirmationModal);
  const findModal = () => wrapper.findComponent(GlModal);
  const findContinueEditingButton = () =>
    wrapper.findComponent('[data-testid="create-work-item-continue-editing"]');
  const findDiscardButton = () => wrapper.findComponent('[data-testid="create-work-item-discard"]');

  const createComponent = (props = {}) => {
    wrapper = shallowMount(CreateWorkItemCancelConfirmationModal, {
      propsData: {
        isVisible: true,
        workItemType: WORK_ITEM_TYPE_NAME_ISSUE,
        ...props,
      },
      stubs: {
        GlModal,
      },
    });
  };

  describe('default', () => {
    it('component is rendered', () => {
      createComponent();

      expect(findComponent().exists()).toBe(true);
    });

    describe('when visible prop is true', () => {
      beforeEach(() => {
        createComponent();
      });

      it('shows the modal', () => {
        expect(findModal().props('visible')).toBe(true);
      });
    });

    describe('when visible prop is false', () => {
      beforeEach(() => {
        createComponent({ isVisible: false });
      });

      it('hides the modal', () => {
        expect(findModal().props('visible')).toBe(false);
      });
    });
  });

  describe('modal content', () => {
    it('displays the correct content in the modal body', () => {
      createComponent({ workItemType: WORK_ITEM_TYPE_NAME_EPIC });

      expect(wrapper.text()).toContain('Are you sure you want to cancel creating this epic?');
    });

    it('displays the action buttons', () => {
      createComponent();

      expect(findContinueEditingButton().text()).toBe('Continue editing');
      expect(findDiscardButton().text()).toBe('Discard changes');
    });
  });

  describe('modal events', () => {
    describe('when "Continue editing" button is clicked', () => {
      beforeEach(() => {
        createComponent();

        findContinueEditingButton().vm.$emit('click');
      });

      it('emits proper event', () => {
        expect(wrapper.emitted('continue-editing')).toHaveLength(1);
      });
    });

    describe('when "Discard changes" button is clicked', () => {
      beforeEach(async () => {
        createComponent();

        await findDiscardButton().vm.$emit('click');
      });

      it('emits proper event', () => {
        expect(wrapper.emitted('discard-draft')).toHaveLength(1);
      });
    });
  });
});
