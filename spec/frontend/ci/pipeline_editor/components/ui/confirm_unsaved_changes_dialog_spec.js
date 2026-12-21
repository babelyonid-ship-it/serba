import { shallowMount } from '@vue/test-utils';
import ConfirmDialog from '~/vue_shared/components/confirm_unsaved_changes_dialog.vue';

describe('pipeline_editor/components/ui/confirm_unsaved_changes_dialog', () => {
  let beforeUnloadEvent;
  let setDialogContent;

  const createComponent = (propsData = {}) => {
    shallowMount(ConfirmDialog, {
      propsData,
    });
  };

  beforeEach(() => {
    beforeUnloadEvent = new Event('beforeunload');
    jest.spyOn(beforeUnloadEvent, 'preventDefault');
    setDialogContent = jest.spyOn(beforeUnloadEvent, 'returnValue', 'set');
  });

  afterEach(() => {
    beforeUnloadEvent.preventDefault.mockRestore();
    setDialogContent.mockRestore();
  });

  describe('when there are unsaved changes', () => {
    beforeEach(() => {
      createComponent({ hasUnsavedChanges: true });
      window.dispatchEvent(beforeUnloadEvent);
    });

    it('shows confirmation dialog', () => {
      expect(beforeUnloadEvent.preventDefault).toHaveBeenCalled();
      expect(setDialogContent).toHaveBeenCalledWith('');
    });
  });

  describe('when there are no unsaved changes', () => {
    beforeEach(() => {
      createComponent({ hasUnsavedChanges: false });
      window.dispatchEvent(beforeUnloadEvent);
    });

    it('does not show confirmation dialog', () => {
      expect(beforeUnloadEvent.preventDefault).not.toHaveBeenCalled();
      expect(setDialogContent).not.toHaveBeenCalled();
    });
  });
});
