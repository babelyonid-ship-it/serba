import Vue, { nextTick } from 'vue';
import { shallowMount } from '@vue/test-utils';
import { GlButton, GlTooltip } from '@gitlab/ui';
import { createTestingPinia } from '@pinia/testing';
import { PiniaVuePlugin } from 'pinia';
import FileTreeBrowserToggle from '~/repository/file_tree_browser/components/file_tree_browser_toggle.vue';
import { useFileTreeBrowserVisibility } from '~/repository/stores/file_tree_browser_visibility';
import { keyboardShortcutsDisabled } from '~/behaviors/shortcuts/shortcuts_disabled';
import Shortcut from '~/behaviors/shortcuts/shortcut.vue';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import {
  EVENT_COLLAPSE_FILE_TREE_BROWSER_ON_REPOSITORY_PAGE,
  EVENT_EXPAND_FILE_TREE_BROWSER_ON_REPOSITORY_PAGE,
} from '~/repository/constants';

jest.mock('~/behaviors/shortcuts/shortcuts_disabled');

Vue.use(PiniaVuePlugin);

describe('FileTreeBrowserToggle', () => {
  let wrapper;
  let pinia;
  let fileTreeBrowserStore;

  const findToggleButton = () => wrapper.findComponent(GlButton);
  const findTooltip = () => wrapper.findComponent(GlTooltip);
  const findShortcut = () => wrapper.findComponent(Shortcut);

  const { bindInternalEventDocument } = useMockInternalEventsTracking();

  const createComponent = (propsData = {}) => {
    wrapper = shallowMount(FileTreeBrowserToggle, {
      global: { plugins: [pinia] },
      propsData,
      stubs: {
        GlTooltip,
      },
    });
  };

  beforeEach(() => {
    pinia = createTestingPinia({ stubActions: false });
    fileTreeBrowserStore = useFileTreeBrowserVisibility();
  });

  describe('rendering', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders a button with file-tree icon', () => {
      const button = findToggleButton();

      expect(button.props('icon')).toBe('file-tree');
    });
  });

  describe('button text and aria-label', () => {
    describe('when file tree is hidden', () => {
      beforeEach(() => {
        fileTreeBrowserStore.setFileTreeBrowserIsExpanded(false);

        createComponent();
      });

      it('shows "Show file tree browser"', () => {
        expect(findToggleButton().attributes('aria-label')).toBe('Show file tree browser');
      });
    });

    describe('when file tree is visible', () => {
      beforeEach(() => {
        fileTreeBrowserStore.setFileTreeBrowserIsExpanded(true);

        createComponent();
      });

      it('shows "Hide file tree browser"', () => {
        expect(findToggleButton().attributes('aria-label')).toBe('Hide file tree browser');
      });
    });
  });

  describe('toggle functionality', () => {
    beforeEach(() => {
      createComponent();
    });

    describe('when button is clicked', () => {
      let mockToggle;

      beforeEach(async () => {
        mockToggle = jest.fn();

        useFileTreeBrowserVisibility().handleFileTreeBrowserToggleClick = mockToggle;

        await findToggleButton().vm.$emit('click');
      });

      it('calls toggle method', () => {
        expect(mockToggle).toHaveBeenCalled();
      });
    });

    it('triggers a tracking event on button click', async () => {
      const { trackEventSpy } = bindInternalEventDocument(wrapper.element);
      fileTreeBrowserStore.setFileTreeBrowserIsExpanded(false);

      createComponent();
      await findToggleButton().vm.$emit('click');

      expect(trackEventSpy).toHaveBeenCalledWith(
        EVENT_EXPAND_FILE_TREE_BROWSER_ON_REPOSITORY_PAGE,
        { label: 'click' },
        undefined,
      );

      await findToggleButton().vm.$emit('click');
      expect(trackEventSpy).toHaveBeenCalledWith(
        EVENT_COLLAPSE_FILE_TREE_BROWSER_ON_REPOSITORY_PAGE,
        { label: 'click' },
        undefined,
      );
    });
  });

  describe('focus restoration', () => {
    describe('watcher for shouldRestoreFocusToToggle', () => {
      describe('when flag becomes true', () => {
        let restoreFocusSpy;

        beforeEach(async () => {
          createComponent();

          restoreFocusSpy = jest.spyOn(wrapper.vm, 'restoreToggleFocus');

          fileTreeBrowserStore.shouldRestoreFocusToToggle = true;

          await nextTick();

          await nextTick();
        });

        it('calls restoreToggleFocus', () => {
          expect(restoreFocusSpy).toHaveBeenCalled();
        });
      });

      describe('when flag is false', () => {
        let restoreFocusSpy;

        beforeEach(async () => {
          createComponent();

          restoreFocusSpy = jest.spyOn(wrapper.vm, 'restoreToggleFocus');

          fileTreeBrowserStore.shouldRestoreFocusToToggle = false;

          await nextTick();
        });

        it('does not call restoreFocus', () => {
          expect(restoreFocusSpy).not.toHaveBeenCalled();
        });
      });

      describe('when flag changes from true to false', () => {
        let restoreFocusSpy;

        beforeEach(async () => {
          fileTreeBrowserStore.shouldRestoreFocusToToggle = true;

          createComponent();

          await nextTick();

          restoreFocusSpy = jest.spyOn(wrapper.vm, 'restoreToggleFocus');

          fileTreeBrowserStore.shouldRestoreFocusToToggle = false;

          await nextTick();
        });

        it('does not call restoreFocus', () => {
          expect(restoreFocusSpy).not.toHaveBeenCalled();
        });
      });
    });

    describe('mounted hook', () => {
      it('calls restoreToggleFocus if flag is true', async () => {
        fileTreeBrowserStore.shouldRestoreFocusToToggle = true;

        const restoreFocusSpy = jest.spyOn(FileTreeBrowserToggle.methods, 'restoreToggleFocus');

        createComponent();
        await nextTick();

        expect(restoreFocusSpy).toHaveBeenCalled();
      });

      it('does not call restoreFocus if shouldRestoreFocusToToggle is false', () => {
        fileTreeBrowserStore.shouldRestoreFocusToToggle = false;

        const restoreFocusSpy = jest.spyOn(FileTreeBrowserToggle.methods, 'restoreToggleFocus');

        createComponent();

        expect(restoreFocusSpy).not.toHaveBeenCalled();
      });
    });

    describe('restoreToggleFocus method', () => {
      it('focuses the toggle button', async () => {
        createComponent();
        await nextTick();

        // ✅ GitLab Pattern: Mock the focus method on the ref
        const mockFocus = jest.fn();
        wrapper.vm.$refs.toggle.$el.focus = mockFocus;

        wrapper.vm.restoreToggleFocus();
        await nextTick();

        expect(mockFocus).toHaveBeenCalled();
      });

      it('clears the restore focus flag', async () => {
        createComponent();
        await nextTick();

        const clearFlagSpy = jest.spyOn(wrapper.vm, 'clearRestoreFocusFlag');

        wrapper.vm.restoreToggleFocus();
        await nextTick();

        expect(clearFlagSpy).toHaveBeenCalled();
      });
    });
  });

  describe('tooltip', () => {
    describe('when browser is expanded', () => {
      beforeEach(() => {
        keyboardShortcutsDisabled.mockReturnValue(false);

        fileTreeBrowserStore.setFileTreeBrowserIsExpanded(true);

        createComponent();
      });

      it('displays "Hide file tree browser" tooltip', () => {
        expect(findTooltip().text()).toContain('Hide file tree browser');
      });
    });

    describe('when browser is collapsed', () => {
      beforeEach(() => {
        keyboardShortcutsDisabled.mockReturnValue(false);

        fileTreeBrowserStore.setFileTreeBrowserIsExpanded(false);

        createComponent();
      });

      it('displays "Show file tree browser" tooltip', () => {
        expect(findTooltip().text()).toContain('Show file tree browser');
      });
    });

    describe('when shortcuts are enabled', () => {
      beforeEach(() => {
        keyboardShortcutsDisabled.mockReturnValue(false);

        createComponent();
      });

      it('renders shortcut', () => {
        expect(findShortcut().exists()).toBe(true);
      });
    });

    describe('when shortcuts are disabled', () => {
      beforeEach(() => {
        keyboardShortcutsDisabled.mockReturnValue(true);

        createComponent();
      });

      it('does not render shortcut', () => {
        expect(findTooltip().exists()).toBe(true);

        expect(findShortcut().exists()).toBe(false);
      });
    });

    describe('when isAnimating is true', () => {
      beforeEach(() => {
        createComponent({ isAnimating: true });
      });

      it('does not render tooltip', () => {
        expect(findTooltip().exists()).toBe(false);
      });
    });

    it('does not render tooltip after restoreToggleFocus is called', async () => {
      createComponent();
      expect(findTooltip().exists()).toBe(true);

      const mockFocus = jest.fn();
      wrapper.vm.$refs.toggle.$el.focus = mockFocus;

      wrapper.vm.restoreToggleFocus();
      await nextTick();

      expect(mockFocus).toHaveBeenCalled();
      expect(findTooltip().exists()).toBe(false);
    });
  });
});
