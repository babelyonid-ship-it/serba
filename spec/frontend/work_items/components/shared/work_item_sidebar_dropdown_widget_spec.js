import { GlCollapsibleListbox } from '@gitlab/ui';
import { nextTick } from 'vue';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { groupIterationsResponse } from 'jest/work_items/mock_data';
import { keyboardShortcutsDisabled } from '~/behaviors/shortcuts/shortcuts_disabled';
import { keysFor } from '~/behaviors/shortcuts/keybindings';
import WorkItemSidebarDropdownWidget from '~/work_items/components/shared/work_item_sidebar_dropdown_widget.vue';
import WorkItemSidebarWidget from '~/work_items/components/shared/work_item_sidebar_widget.vue';

jest.mock('~/behaviors/shortcuts/shortcuts_disabled');
jest.mock('~/behaviors/shortcuts/keybindings');
jest.mock('~/lib/mousetrap');

describe('WorkItemSidebarDropdownWidget component', () => {
  let wrapper;

  const findEditButton = () => wrapper.findComponentByTestId('edit-button');
  const findApplyButton = () => wrapper.findByTestId('apply-button');
  const findCollapsibleListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findWorkItemSidebarWidget = () => wrapper.findComponent(WorkItemSidebarWidget);

  const createComponent = ({
    itemValue = null,
    canUpdate = true,
    isEditing = false,
    updateInProgress = false,
    showFooter = false,
    slots = {},
    multiSelect = false,
    clearSearchOnItemSelect = false,
    listItems = [],
    shortcut = undefined,
    noResetButton = false,
  } = {}) => {
    wrapper = mountExtended(WorkItemSidebarDropdownWidget, {
      propsData: {
        dropdownLabel: 'Iteration',
        dropdownName: 'iteration',
        listItems,
        itemValue,
        canUpdate,
        updateInProgress,
        headerText: 'Select iteration',
        showFooter,
        multiSelect,
        clearSearchOnItemSelect,
        shortcut,
        noResetButton,
      },
      slots,
    });

    if (isEditing) {
      findEditButton().vm.$emit('click');
    }
  };

  describe('edit button', () => {
    it('is shown if user can edit', () => {
      createComponent({ canUpdate: true });

      expect(findEditButton().exists()).toBe(true);
    });

    it('triggers edit mode on click', async () => {
      createComponent();

      findEditButton().vm.$emit('click');
      await nextTick();

      expect(findCollapsibleListbox().exists()).toBe(true);
    });

    it('is replaced by Apply button while editing', async () => {
      createComponent();

      findEditButton().vm.$emit('click');
      await nextTick();

      expect(findEditButton().exists()).toBe(false);
      expect(findApplyButton().exists()).toBe(true);
    });
  });

  describe('loading icon', () => {
    it('shows loading icon while update is in progress', async () => {
      createComponent({ updateInProgress: true });
      await nextTick();

      expect(findWorkItemSidebarWidget().props('isUpdating')).toBe(true);
    });
  });

  describe('value', () => {
    describe('when no item value is set', () => {
      beforeEach(() => {
        createComponent({ itemValue: null });
      });

      it('shows None', () => {
        expect(wrapper.text()).toContain('None');
      });
    });
  });

  describe('when props `noResetButton` is true', () => {
    beforeEach(async () => {
      createComponent({ noResetButton: true });
      await nextTick();
    });

    it('does not render `Clear` button', () => {
      expect(findWorkItemSidebarWidget().props('resetButtonLabel')).toBeUndefined();
    });
  });

  describe('Dropdown', () => {
    it('is not shown while not editing', () => {
      createComponent();

      expect(findCollapsibleListbox().exists()).toBe(false);
    });

    it('renders the collapsible listbox with required props', async () => {
      createComponent({ isEditing: true });
      await nextTick();

      expect(findCollapsibleListbox().props()).toMatchObject({
        items: [],
        headerText: 'Select iteration',
        category: 'primary',
        loading: false,
        isCheckCentered: true,
        searchable: true,
        searching: false,
        noResultsText: 'No matching results',
        searchPlaceholder: 'Search',
        resetButtonLabel: 'Clear',
      });
    });

    describe('when enabled', () => {
      let FOOTER_SLOT_HTML;

      beforeEach(async () => {
        FOOTER_SLOT_HTML = 'Test message';
        createComponent({ isEditing: true, showFooter: true, slots: { footer: FOOTER_SLOT_HTML } });
        await nextTick();
      });

      it('renders the footer', () => {
        expect(wrapper.text()).toContain(FOOTER_SLOT_HTML);
      });
    });

    it('supports multiselect', async () => {
      createComponent({ isEditing: true, multiSelect: true });
      await nextTick();

      expect(findCollapsibleListbox().props('multiple')).toBe(true);
    });

    describe('when `clearSearchOnItemSelect` is true and an item is selected', () => {
      beforeEach(async () => {
        const listItems = groupIterationsResponse.data.namespace.attributes.nodes.map((item) => ({
          value: item.id,
          ...item,
        }));
        createComponent({
          isEditing: true,
          clearSearchOnItemSelect: true,
          listItems,
          multiSelect: true,
        });
        await nextTick();
        findCollapsibleListbox().vm.$emit('select', listItems[0].id);
        await nextTick();
      });

      it('clears search on item select', () => {
        expect(wrapper.emitted('search-started')).toEqual([[''], ['']]);
      });
    });

    it('clears search input field after an item is selected', async () => {
      const listItems = groupIterationsResponse.data.namespace.attributes.nodes.map((item) => ({
        value: item.id,
        ...item,
      }));
      createComponent({
        isEditing: true,
        clearSearchOnItemSelect: true,
        listItems,
        multiSelect: true,
      });
      await nextTick();

      const searchInput = wrapper.find('input[type="search"]');
      await searchInput.setValue('iteration');

      expect(searchInput.element.value).toBe('iteration');

      findCollapsibleListbox().vm.$emit('select', [listItems[0].id]);
      await nextTick();

      expect(searchInput.element.value).toBe('');
    });

    describe('when no value is selected', () => {
      beforeEach(async () => {
        createComponent({ isEditing: true });
        await nextTick();
      });

      it('displays default dropdown label', () => {
        expect(findCollapsibleListbox().props('toggleText')).toBe('No iteration');
      });
    });
  });

  describe('watcher', () => {
    describe('when createdLabelId prop is updated', () => {
      it('emits `update-value` event on listbox hide', async () => {
        createComponent({ isEditing: true, multiSelect: true });
        await nextTick();

        findCollapsibleListbox().vm.$emit('hidden');
        await nextTick();

        expect(wrapper.emitted('update-value')).toBeUndefined();

        findEditButton().vm.$emit('click');
        await wrapper.setProps({ createdLabelId: 'gid://gitlab/Label/33' });
        findCollapsibleListbox().vm.$emit('hidden');

        expect(wrapper.emitted('update-value')).toBeDefined();
      });
    });
  });

  describe('shortcut tooltip', () => {
    const shortcut = {
      description: 'Edit dropdown',
    };

    beforeEach(() => {
      keyboardShortcutsDisabled.mockReturnValue(false);
      keysFor.mockReturnValue(['e']);
    });

    afterEach(() => {
      jest.clearAllMocks();
    });

    describe('when shortcut is provided', () => {
      let expectedTooltip;

      beforeEach(() => {
        createComponent({ canUpdate: true, shortcut });
        expectedTooltip = 'Edit dropdown <kbd class="flat gl-ml-1" aria-hidden="true">e</kbd>';
      });

      it('shows tooltip with key', () => {
        expect(findEditButton().attributes('title')).toContain(expectedTooltip);
      });
    });

    describe('when shortcut is not provided', () => {
      beforeEach(() => {
        createComponent({ canUpdate: true });
      });

      it('does not show tooltip', () => {
        expect(findEditButton().attributes('title')).toBeUndefined();
      });
    });

    describe('when shortcuts are disabled', () => {
      beforeEach(() => {
        keyboardShortcutsDisabled.mockReturnValue(true);
        createComponent({ canUpdate: true, shortcut });
      });

      it('does not show tooltip', () => {
        expect(findEditButton().attributes('title')).toBeUndefined();
      });
    });
  });
});
