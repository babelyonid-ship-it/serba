import Vue, { nextTick } from 'vue';
import { createTestingPinia } from '@pinia/testing';
import { PiniaVuePlugin } from 'pinia';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import AccessorUtilities from '~/lib/utils/accessor';
import FileTreeBrowser, {
  TREE_WIDTH,
  FILE_TREE_BROWSER_STORAGE_KEY,
} from '~/repository/file_tree_browser/file_tree_browser.vue';
import FileBrowserHeight from '~/diffs/components/file_browser_height.vue';
import PanelResizer from '~/vue_shared/components/panel_resizer.vue';
import { useLocalStorageSpy } from 'helpers/local_storage_helper';
import { useFileTreeBrowserVisibility } from '~/repository/stores/file_tree_browser_visibility';
import { useMainContainer } from '~/pinia/global_stores/main_container';

Vue.use(PiniaVuePlugin);
jest.mock('~/pinia/global_stores/main_container', () => ({ useMainContainer: jest.fn() }));

describe('FileTreeBrowser', () => {
  let wrapper;
  let pinia;
  let fileTreeBrowserStore;
  let mockMainContainerStore;

  useLocalStorageSpy();

  const findFileBrowserHeight = () => wrapper.findComponent(FileBrowserHeight);
  const findPanelResizer = () => wrapper.findComponent(PanelResizer);
  const findOverlay = () => wrapper.findByTestId('overlay');
  const findTreeList = () => wrapper.findComponent('tree-list-stub');
  const findTransition = () => wrapper.findComponent('[name="file-tree-browser-slide"]');

  afterEach(() => {
    localStorage.clear();
  });

  const createComponent = (routeName = 'blobPathDecoded') => {
    wrapper = shallowMountExtended(FileTreeBrowser, {
      propsData: {
        projectPath: 'group/project',
        currentRef: 'main',
        refType: 'branch',
      },
      mocks: {
        $route: {
          name: routeName,
        },
      },
      global: { plugins: [pinia] },
    });
  };

  describe('when not on project overview page', () => {
    beforeEach(() => {
      mockMainContainerStore = { isWide: true };
      useMainContainer.mockReturnValue(mockMainContainerStore);
      pinia = createTestingPinia({ stubActions: false });
      fileTreeBrowserStore = useFileTreeBrowserVisibility(pinia);
      fileTreeBrowserStore.setFileTreeBrowserIsExpanded(true);
      createComponent();
    });

    it('renders the file browser height component', () => {
      expect(findFileBrowserHeight().exists()).toBe(true);
      expect(findFileBrowserHeight().attributes('style')).toBe(`--tree-width: ${TREE_WIDTH}px;`);
    });

    describe('file tree browser overlay', () => {
      it('does not show the overlay if peek is not on', () => {
        expect(findOverlay().exists()).toBe(false);
      });

      describe('when peek is on', () => {
        beforeEach(() => {
          fileTreeBrowserStore.setFileTreeBrowserIsPeekOn(true);

          createComponent();
        });

        it('renders the overlay', () => {
          expect(findOverlay().exists()).toBe(true);

          expect(findOverlay().isVisible()).toBe(true);
        });
      });

      describe('when overlay is clicked', () => {
        beforeEach(() => {
          pinia = createTestingPinia({ stubActions: false });

          fileTreeBrowserStore = useFileTreeBrowserVisibility(pinia);

          fileTreeBrowserStore.setFileTreeBrowserIsPeekOn(true);

          createComponent();

          findOverlay().trigger('click');
        });

        it('closes the file tree browser', () => {
          expect(fileTreeBrowserStore.fileTreeBrowserIsPeekOn).toBe(false);
        });
      });
    });

    describe('FileBrowserHeight v-show visibility', () => {
      describe.each`
        isExpanded | isPeekOn | shouldBeVisible
        ${false}   | ${false} | ${false}
        ${true}    | ${false} | ${true}
        ${false}   | ${true}  | ${true}
      `(
        'with expanded=$isExpanded and peekOn=$isPeekOn',
        ({ isExpanded, isPeekOn, shouldBeVisible }) => {
          beforeEach(() => {
            fileTreeBrowserStore.setFileTreeBrowserIsExpanded(isExpanded);
            fileTreeBrowserStore.setFileTreeBrowserIsPeekOn(isPeekOn);

            createComponent();
          });

          it(`file tree browser visibility is ${shouldBeVisible}`, () => {
            expect(findFileBrowserHeight().isVisible()).toBe(shouldBeVisible);
          });
        },
      );
    });

    describe('visibilityClasses', () => {
      describe.each`
        isExpanded | isPeekOn | expectedClasses
        ${false}   | ${false} | ${''}
        ${true}    | ${false} | ${'file-tree-browser-expanded'}
        ${false}   | ${true}  | ${'file-tree-browser-peek'}
      `(
        'with expanded=$isExpanded and peekOn=$isPeekOn',
        ({ isExpanded, isPeekOn, expectedClasses }) => {
          beforeEach(() => {
            fileTreeBrowserStore.setFileTreeBrowserIsExpanded(isExpanded);
            fileTreeBrowserStore.setFileTreeBrowserIsPeekOn(isPeekOn);

            createComponent();
          });

          it('returns correct classes', () => {
            const hasClassName = Object.keys(wrapper.vm.visibilityClasses).some((key) =>
              key.includes(expectedClasses),
            );

            expect(hasClassName).toBe(true);
          });
        },
      );
    });

    describe('Escape keydown', () => {
      describe('when Escape key is pressed in peek mode', () => {
        beforeEach(() => {
          pinia = createTestingPinia({ stubActions: false });

          fileTreeBrowserStore = useFileTreeBrowserVisibility(pinia);

          fileTreeBrowserStore.setFileTreeBrowserIsPeekOn(true);

          createComponent();

          const event = new KeyboardEvent('keydown', { key: 'Escape' });

          document.dispatchEvent(event);
        });

        it('closes the file tree browser', () => {
          expect(fileTreeBrowserStore.fileTreeBrowserIsPeekOn).toBe(false);
        });
      });

      describe('when Escape key is pressed in expanded mode', () => {
        beforeEach(() => {
          pinia = createTestingPinia({ stubActions: false });

          fileTreeBrowserStore = useFileTreeBrowserVisibility(pinia);

          fileTreeBrowserStore.setFileTreeBrowserIsExpanded(true);

          fileTreeBrowserStore.setFileTreeBrowserIsPeekOn(false);

          createComponent();

          const event = new KeyboardEvent('keydown', { key: 'Escape' });

          document.dispatchEvent(event);
        });

        it('does not close the file tree browser', () => {
          expect(fileTreeBrowserStore.fileTreeBrowserIsExpanded).toBe(true);
        });
      });
    });

    describe('PanelResizer component', () => {
      it('renders the panel resizer component', () => {
        expect(findPanelResizer().exists()).toBe(true);
      });

      describe('when panel resizer emits update:size', () => {
        let newWidth;

        beforeEach(async () => {
          newWidth = 400;

          await findPanelResizer().vm.$emit('update:size', newWidth);
        });

        it('updates tree width', () => {
          expect(findFileBrowserHeight().attributes('style')).toBe(`--tree-width: ${newWidth}px;`);
        });
      });

      describe('when panel resizer emits resize-end', () => {
        let newWidth;

        beforeEach(async () => {
          newWidth = 400;

          await findPanelResizer().vm.$emit('resize-end', newWidth);
        });

        it('saves tree width preference', () => {
          expect(localStorage.setItem).toHaveBeenCalledWith(
            FILE_TREE_BROWSER_STORAGE_KEY,
            newWidth,
          );

          expect(findFileBrowserHeight().attributes('style')).toBe(`--tree-width: ${newWidth}px;`);
        });
      });
    });

    describe('localStorage handling', () => {
      it('restores tree width from localStorage on component creation', () => {
        const storedWidth = 350;
        localStorage.setItem(FILE_TREE_BROWSER_STORAGE_KEY, storedWidth.toString());

        createComponent();

        expect(localStorage.getItem).toHaveBeenCalledWith(FILE_TREE_BROWSER_STORAGE_KEY);
        expect(findFileBrowserHeight().attributes('style')).toBe(`--tree-width: ${storedWidth}px;`);
      });

      describe('when localStorage is empty', () => {
        beforeEach(() => {
          createComponent();
        });

        it('uses default width', () => {
          expect(findFileBrowserHeight().attributes('style')).toBe(
            `--tree-width: ${TREE_WIDTH}px;`,
          );
        });
      });

      describe('when localStorage is unavailable', () => {
        it('does not read localStorage and uses the default width', () => {
          jest.spyOn(AccessorUtilities, 'canUseLocalStorage').mockReturnValue(false);
          localStorage.getItem.mockClear();

          createComponent();

          expect(localStorage.getItem).not.toHaveBeenCalledWith(FILE_TREE_BROWSER_STORAGE_KEY);
          expect(findFileBrowserHeight().attributes('style')).toBe(
            `--tree-width: ${TREE_WIDTH}px;`,
          );
        });

        describe('when the panel is resized', () => {
          beforeEach(async () => {
            jest.spyOn(AccessorUtilities, 'canUseLocalStorage').mockReturnValue(false);

            createComponent();

            localStorage.setItem.mockClear();

            await findPanelResizer().vm.$emit('resize-end', 400);
          });

          it('does not write to localStorage', () => {
            expect(localStorage.setItem).not.toHaveBeenCalled();

            expect(findFileBrowserHeight().attributes('style')).toBe(`--tree-width: 400px;`);
          });
        });
      });
    });

    describe('isAnimating prop', () => {
      it('passes isAnimating=false to TreeList by default', () => {
        expect(findTreeList().props('isAnimating')).toBe(false);
      });

      it('passes isAnimating based on transition events', async () => {
        findTransition().vm.$emit('before-leave');
        await nextTick();

        expect(findTreeList().props('isAnimating')).toBe(true);

        findTransition().vm.$emit('after-leave');
        await nextTick();

        expect(findTreeList().props('isAnimating')).toBe(false);
      });
    });

    describe('enableStickyHeight prop', () => {
      it.each`
        isCompact | expectedEnableStickyHeight | description
        ${false}  | ${true}                    | ${'passes enableStickyHeight as true when isCompact is false'}
        ${true}   | ${false}                   | ${'passes enableStickyHeight as false when isCompact is true'}
      `('$description', ({ isCompact, expectedEnableStickyHeight }) => {
        mockMainContainerStore.isCompact = isCompact;
        pinia = createTestingPinia({ stubActions: false });
        fileTreeBrowserStore = useFileTreeBrowserVisibility(pinia);
        createComponent();

        expect(findFileBrowserHeight().props('enableStickyHeight')).toBe(
          expectedEnableStickyHeight,
        );
      });
    });
  });
});
