import { shallowMount } from '@vue/test-utils';
import Vue, { nextTick } from 'vue';
// eslint-disable-next-line no-restricted-imports
import Vuex from 'vuex';

import { isInViewport } from '~/lib/utils/common_utils';
import waitForPromises from 'helpers/wait_for_promises';
import DropdownButton from '~/sidebar/components/labels/labels_select_vue/dropdown_button.vue';
import DropdownContents from '~/sidebar/components/labels/labels_select_vue/dropdown_contents.vue';
import DropdownTitle from '~/sidebar/components/labels/labels_select_vue/dropdown_title.vue';
import DropdownValue from '~/sidebar/components/labels/labels_select_vue/dropdown_value.vue';
import DropdownValueCollapsed from '~/sidebar/components/labels/labels_select_vue/dropdown_value_collapsed.vue';
import LabelsSelectRoot from '~/sidebar/components/labels/labels_select_vue/labels_select_root.vue';
import labelsSelectModule from '~/sidebar/components/labels/labels_select_vue/store';
import {
  VARIANT_EMBEDDED,
  VARIANT_SIDEBAR,
  VARIANT_STANDALONE,
} from '~/sidebar/components/labels/labels_select_widget/constants';

import { mockConfig } from './mock_data';

jest.mock('~/lib/utils/common_utils', () => ({
  isInViewport: jest.fn().mockReturnValue(true),
}));

Vue.use(Vuex);

describe('LabelsSelectRoot', () => {
  let wrapper;
  let store;

  const createComponent = (config = mockConfig, slots = {}) => {
    wrapper = shallowMount(LabelsSelectRoot, {
      slots,
      store,
      propsData: config,
      stubs: {
        'dropdown-contents': DropdownContents,
      },
    });
  };

  beforeEach(() => {
    store = new Vuex.Store(labelsSelectModule());
  });

  describe('methods', () => {
    describe('handleVuexActionDispatch', () => {
      const touchedLabels = [
        {
          id: 2,
          touched: true,
        },
      ];

      describe('when params `action.type` is `toggleDropdownContents` and state has `showDropdownButton` & `showDropdownContents` props `false`', () => {
        beforeEach(() => {
          createComponent();
          wrapper.vm.handleVuexActionDispatch(
            { type: 'toggleDropdownContents' },
            {
              showDropdownButton: false,
              showDropdownContents: false,
              labels: [{ id: 1 }, { id: 2, touched: true }],
            },
          );
        });

        it('calls `handleDropdownClose`', () => {
          expect(wrapper.emitted('update-selected-labels')).toHaveLength(1);
          expect(wrapper.emitted('update-selected-labels')[0]).toEqual([touchedLabels]);
        });
      });

      describe('when dropdown variant is `embedded`', () => {
        beforeEach(() => {
          createComponent({
            ...mockConfig,
            variant: 'embedded',
          });
          wrapper.vm.handleVuexActionDispatch(
            { type: 'toggleDropdownContents' },
            {
              showDropdownButton: false,
              showDropdownContents: false,
              labels: [{ id: 1 }, { id: 2, set: true }],
            },
          );
        });

        it('calls `handleDropdownClose` with state.labels filtered using `set` prop', () => {
          expect(wrapper.emitted('update-selected-labels')).toHaveLength(1);
          expect(wrapper.emitted('update-selected-labels')[0]).toEqual([
            [
              {
                id: 2,
                set: true,
              },
            ],
          ]);
        });
      });
    });

    describe('handleCollapsedValueClick', () => {
      it('emits `toggle-collapse` event on component', () => {
        createComponent();
        wrapper.vm.handleCollapsedValueClick();
        expect(wrapper.emitted('toggle-collapse')).toHaveLength(1);
      });
    });
  });

  describe('template', () => {
    it('renders component with classes `labels-select-wrapper !gl-relative`', () => {
      createComponent();
      expect(wrapper.attributes('class')).toContain('labels-select-wrapper !gl-relative');
    });

    describe.each`
      variant         | cssClass
      ${'standalone'} | ${'is-standalone'}
      ${'embedded'}   | ${'is-embedded'}
    `('when `state.variant` is "$variant"', ({ variant, cssClass }) => {
      beforeEach(async () => {
        createComponent({
          ...mockConfig,
          variant,
        });

        await nextTick();
      });

      it('renders component root element with the variant CSS class', () => {
        expect(wrapper.classes()).toContain(cssClass);
      });
    });

    describe('when `allowLabelCreate` prop is `true`', () => {
      beforeEach(async () => {
        createComponent();
        await nextTick();
      });

      it('renders `dropdown-value-collapsed` component', () => {
        expect(wrapper.findComponent(DropdownValueCollapsed).exists()).toBe(true);
      });
    });

    it('renders `dropdown-title` component', async () => {
      createComponent();
      await nextTick();
      expect(wrapper.findComponent(DropdownTitle).exists()).toBe(true);
    });

    it('renders `dropdown-value` component', async () => {
      createComponent(mockConfig, {
        default: 'None',
      });
      await nextTick();

      const valueComp = wrapper.findComponent(DropdownValue);

      expect(valueComp.exists()).toBe(true);
      expect(valueComp.text()).toBe('None');
    });

    describe('when `showDropdownButton` prop is `true`', () => {
      beforeEach(async () => {
        createComponent();
        wrapper.vm.$store.dispatch('toggleDropdownButton');
        await nextTick();
      });

      it('renders `dropdown-button` component', () => {
        expect(wrapper.findComponent(DropdownButton).exists()).toBe(true);
      });
    });

    describe('when `showDropdownButton` & `showDropdownContents` prop is `true`', () => {
      beforeEach(async () => {
        createComponent();
        wrapper.vm.$store.dispatch('toggleDropdownContents');
        await nextTick();
      });

      it('renders `dropdown-contents` component', () => {
        expect(wrapper.findComponent(DropdownContents).exists()).toBe(true);
      });
    });

    describe('sets content direction based on viewport', () => {
      describe.each(Object.values([VARIANT_EMBEDDED, VARIANT_SIDEBAR, VARIANT_STANDALONE]))(
        'when labels variant is "%s"',
        ({ variant }) => {
          beforeEach(() => {
            createComponent({ ...mockConfig, variant });
            wrapper.vm.$store.dispatch('toggleDropdownContents');
          });

          describe('when out of viewport', () => {
            beforeEach(async () => {
              isInViewport.mockImplementation(() => false);
              wrapper.vm.setContentIsOnViewport(wrapper.vm.$store.state);
              await waitForPromises();
            });

            it('set direction', () => {
              expect(wrapper.findComponent(DropdownContents).props('renderOnTop')).toBe(true);
            });
          });

          describe('when inside of viewport', () => {
            beforeEach(async () => {
              isInViewport.mockImplementation(() => true);
              wrapper.vm.setContentIsOnViewport(wrapper.vm.$store.state);
              await waitForPromises();
            });

            it('does not set direction', () => {
              expect(wrapper.findComponent(DropdownContents).props('renderOnTop')).toBe(false);
            });
          });
        },
      );
    });
  });

  describe('when isEditing prop is changing to true', () => {
    beforeEach(async () => {
      createComponent();
      jest.spyOn(store, 'dispatch').mockResolvedValue();
      await wrapper.setProps({ isEditing: true });
    });

    it('calls toggleDropdownContents action', () => {
      expect(store.dispatch).toHaveBeenCalledWith('toggleDropdownContents');
    });
  });

  describe('when isEditing prop is changing to false', () => {
    beforeEach(async () => {
      createComponent();
      jest.spyOn(store, 'dispatch').mockResolvedValue();
      await wrapper.setProps({ isEditing: false });
    });

    it('does not call toggleDropdownContents action', () => {
      expect(store.dispatch).not.toHaveBeenCalled();
    });
  });

  it('calls updateLabelsSetState after selected labels were updated', async () => {
    createComponent();

    jest.spyOn(store, 'dispatch').mockResolvedValue();
    await wrapper.setProps({ selectedLabels: [] });
    jest.advanceTimersByTime(100);

    expect(store.dispatch).toHaveBeenCalledWith('updateLabelsSetState');
  });
});
