import { nextTick } from 'vue';
import { GlDisclosureDropdownItem } from '@gitlab/ui';
import PermalinkDropdownItem from '~/repository/components/header_area/permalink_dropdown_item.vue';
import { keysFor, PROJECT_FILES_COPY_FILE_PERMALINK } from '~/behaviors/shortcuts/keybindings';
import { keyboardShortcutsDisabled } from '~/behaviors/shortcuts/shortcuts_disabled';
import { Mousetrap } from '~/lib/mousetrap';
import { hashState, updateHash } from '~/blob/state';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';

jest.mock('~/behaviors/shortcuts/shortcuts_disabled');
jest.mock('~/blob/state');

const relativePermalinkPath =
  'flightjs/Flight/-/blob/46ca9ebd5a43ec240ee8d64e2bb829169dff744e/bower.json';

describe('PermalinkDropdownItem', () => {
  let wrapper;

  const mockToastShow = jest.fn();

  const createComponent = ({ props = {}, query = {} } = {}) => {
    wrapper = shallowMountExtended(PermalinkDropdownItem, {
      propsData: {
        permalinkPath: relativePermalinkPath,
        source: 'blob',
        ...props,
      },
      mocks: {
        $toast: {
          show: mockToastShow,
        },
        $route: {
          query,
        },
      },
    });
  };

  const findPermalinkLinkDropdown = () => wrapper.findComponent(GlDisclosureDropdownItem);
  const { bindInternalEventDocument } = useMockInternalEventsTracking();

  beforeEach(() => {
    hashState.currentHash = null;
    createComponent();
  });

  it('renders correctly', () => {
    expect(findPermalinkLinkDropdown().exists()).toBe(true);
  });

  describe('hash change handling', () => {
    describe('when hash changes', () => {
      beforeEach(() => {
        window.location.hash = 'L42';
        createComponent();
        window.dispatchEvent(new Event('hashchange'));
      });

      it('calls updateHash', () => {
        expect(updateHash).toHaveBeenCalledWith('#L42');
      });
    });

    it('handles empty hash correctly', () => {
      window.location.hash = '';
      createComponent();
      window.dispatchEvent(new Event('hashchange'));

      expect(updateHash).toHaveBeenCalledWith('');
    });
  });

  describe('updatedPermalinkPath', () => {
    it('returns absolutePermalinkPath without a line number', () => {
      expect(findPermalinkLinkDropdown().attributes('data-clipboard-text')).toBe(
        'http://test.host/flightjs/Flight/-/blob/46ca9ebd5a43ec240ee8d64e2bb829169dff744e/bower.json',
      );
    });

    describe.each(['#L10', '#L5-10', '#something-wonderful'])('when the hash is %s', (hash) => {
      beforeEach(() => {
        hashState.currentHash = hash;
        createComponent();
      });

      it('returns updated path with the hash', () => {
        expect(findPermalinkLinkDropdown().attributes('data-clipboard-text')).toBe(
          `http://test.host/flightjs/Flight/-/blob/46ca9ebd5a43ec240ee8d64e2bb829169dff744e/bower.json${hash}`,
        );
      });
    });

    describe('when blame query param is present', () => {
      beforeEach(() => {
        hashState.currentHash = '#L10';
        createComponent({ query: { blame: '1' } });
      });

      it('includes blame=1 in permalink', () => {
        expect(findPermalinkLinkDropdown().attributes('data-clipboard-text')).toBe(
          `http://test.host/flightjs/Flight/-/blob/46ca9ebd5a43ec240ee8d64e2bb829169dff744e/bower.json?blame=1#L10`,
        );
      });
    });

    describe('when blame query param is absent', () => {
      beforeEach(() => {
        hashState.currentHash = '#L10';
        createComponent({ query: {} });
      });

      it('does not include blame in permalink', () => {
        expect(findPermalinkLinkDropdown().attributes('data-clipboard-text')).toBe(
          `http://test.host/flightjs/Flight/-/blob/46ca9ebd5a43ec240ee8d64e2bb829169dff744e/bower.json#L10`,
        );
      });
    });
  });

  describe('handles onCopyPermalink correctly', () => {
    describe('when dropdown item is clicked', () => {
      beforeEach(async () => {
        findPermalinkLinkDropdown().vm.$emit('action');
        await nextTick();
      });

      it('shows toast', () => {
        expect(mockToastShow).toHaveBeenCalledWith('Permalink copied to clipboard.');
      });
    });

    describe('when shortcut is used', () => {
      let clickSpy;
      let triggerSpy;

      beforeEach(async () => {
        clickSpy = jest.spyOn(findPermalinkLinkDropdown().element, 'click');

        const mousetrapInstance = wrapper.vm.mousetrap;

        triggerSpy = jest.spyOn(mousetrapInstance, 'trigger');
        mousetrapInstance.trigger('y');

        await nextTick();
      });

      it('triggers copy permalink', () => {
        expect(triggerSpy).toHaveBeenCalledWith('y');
        expect(clickSpy).toHaveBeenCalled();
        expect(mockToastShow).toHaveBeenCalledWith('Permalink copied to clipboard.');
      });
    });

    describe.each(['blob', 'repository'])('with %s source', (source) => {
      let trackEventSpy;

      beforeEach(() => {
        createComponent({ props: { source } });
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));
      });

      describe('when the dropdown item is clicked', () => {
        beforeEach(() => {
          findPermalinkLinkDropdown().vm.$emit('action');
        });

        it('emits a tracking event', () => {
          expect(trackEventSpy).toHaveBeenCalledWith(
            'click_permalink_button_in_overflow_menu',
            { label: 'click', property: source },
            undefined,
          );
        });
      });

      describe('when the shortcut is used', () => {
        let clickSpy;
        let triggerSpy;

        beforeEach(async () => {
          clickSpy = jest.spyOn(findPermalinkLinkDropdown().element, 'click');

          const mousetrapInstance = wrapper.vm.mousetrap;
          triggerSpy = jest.spyOn(mousetrapInstance, 'trigger');
          mousetrapInstance.trigger('y');

          await nextTick();
        });

        it('emits a tracking event', () => {
          expect(triggerSpy).toHaveBeenCalledWith('y');
          expect(clickSpy).toHaveBeenCalled();
          expect(trackEventSpy).toHaveBeenCalledWith(
            'click_permalink_button_in_overflow_menu',
            { label: 'shortcut', property: source },
            undefined,
          );
        });
      });
    });
  });

  describe('lifecycle hooks', () => {
    it('binds and unbinds Mousetrap shortcuts', () => {
      const bindSpy = jest.spyOn(Mousetrap.prototype, 'bind');
      const unbindSpy = jest.spyOn(Mousetrap.prototype, 'unbind');

      createComponent();
      expect(bindSpy).toHaveBeenCalledWith(
        keysFor(PROJECT_FILES_COPY_FILE_PERMALINK),
        expect.any(Function),
      );

      wrapper.destroy();
      expect(unbindSpy).toHaveBeenCalledWith(keysFor(PROJECT_FILES_COPY_FILE_PERMALINK));
    });

    it('add and remove event listener for hashChange event', () => {
      const addEventListenerSpy = jest.spyOn(window, 'addEventListener');
      const removeEventListenerSpy = jest.spyOn(window, 'removeEventListener');

      createComponent();
      expect(addEventListenerSpy).toHaveBeenCalledWith('hashchange', expect.any(Function));

      wrapper.destroy();
      expect(removeEventListenerSpy).toHaveBeenCalledWith('hashchange', expect.any(Function));
    });
  });

  describe('when shortcuts are not disabled', () => {
    beforeEach(() => {
      keyboardShortcutsDisabled.mockReturnValue(false);
      createComponent();
    });

    it('displays the shortcut key', () => {
      expect(wrapper.find('kbd').exists()).toBe(true);
      expect(wrapper.find('kbd').text()).toBe(keysFor(PROJECT_FILES_COPY_FILE_PERMALINK)[0]);
    });
  });

  describe('when shortcuts are disabled', () => {
    beforeEach(() => {
      keyboardShortcutsDisabled.mockReturnValue(true);
      createComponent();
    });

    it('does not display the shortcut key', () => {
      expect(wrapper.find('kbd').exists()).toBe(false);
    });
  });
});
