import { GlLabel } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import Vue from 'vue';
// eslint-disable-next-line no-restricted-imports
import Vuex from 'vuex';

import DropdownValue from '~/sidebar/components/labels/labels_select_vue/dropdown_value.vue';

import labelsSelectModule from '~/sidebar/components/labels/labels_select_vue/store';

import { mockConfig, mockLabels, mockRegularLabel, mockScopedLabel } from './mock_data';

Vue.use(Vuex);

describe('DropdownValue', () => {
  let wrapper;

  const findAllLabels = () => wrapper.findAllComponents(GlLabel);
  const findLabel = (index) => findAllLabels().at(index).props('title');

  const createComponent = (initialState = {}, slots = {}) => {
    const store = new Vuex.Store(labelsSelectModule());

    store.dispatch('setInitialState', { ...mockConfig, ...initialState });

    wrapper = shallowMount(DropdownValue, {
      store,
      slots,
    });
  };

  describe('methods', () => {
    describe('labelFilterUrl', () => {
      it('returns a label filter URL based on provided label param', () => {
        createComponent();

        expect(wrapper.vm.labelFilterUrl(mockRegularLabel)).toBe(
          '/gitlab-org/my-project/issues?label_name[]=Foo%20Label',
        );
      });
    });

    describe('scopedLabel', () => {
      beforeEach(() => {
        createComponent();
      });

      describe('when provided label param is a scoped label', () => {
        it('returns `true`', () => {
          expect(wrapper.vm.scopedLabel(mockScopedLabel)).toBe(true);
        });
      });

      describe('when provided label param is a regular label', () => {
        it('returns `false`', () => {
          expect(wrapper.vm.scopedLabel(mockRegularLabel)).toBe(false);
        });
      });
    });
  });

  describe('template', () => {
    describe('when `selectedLabels` is not empty', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders class `has-labels` on component container element', () => {
        expect(wrapper.attributes('class')).toContain('has-labels');
      });

      it('renders labels', () => {
        expect(findAllLabels()).toHaveLength(2);
      });
    });

    describe('when `selectedLabels` is empty', () => {
      let noneEl;

      beforeEach(() => {
        createComponent(
          {
            selectedLabels: [],
          },
          {
            default: 'None',
          },
        );
        noneEl = wrapper.find('span.gl-text-subtle');
      });

      it('renders element containing `None`', () => {
        expect(noneEl.exists()).toBe(true);
        expect(noneEl.text()).toBe('None');
      });
    });

    it('orders scoped labels first', () => {
      createComponent({ selectedLabels: mockLabels });

      expect(findAllLabels()).toHaveLength(mockLabels.length);
      expect(findLabel(0)).toBe('Foo::Bar');
      expect(findLabel(1)).toBe('Boog');
      expect(findLabel(2)).toBe('Bug');
      expect(findLabel(3)).toBe('Foo Label');
    });
  });
});
