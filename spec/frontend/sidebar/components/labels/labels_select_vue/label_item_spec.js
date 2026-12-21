import { GlLink } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';

import LabelItem from '~/sidebar/components/labels/labels_select_vue/label_item.vue';
import { mockRegularLabel } from './mock_data';

const mockLabel = { ...mockRegularLabel, set: true };

const createComponent = ({
  label = mockLabel,
  isLabelSet = mockLabel.set,
  highlight = true,
} = {}) =>
  shallowMount(LabelItem, {
    propsData: {
      label,
      isLabelSet,
      highlight,
    },
  });

describe('LabelItem', () => {
  let wrapper;

  beforeEach(() => {
    wrapper = createComponent();
  });

  describe('template', () => {
    it('renders gl-link component', () => {
      expect(wrapper.findComponent(GlLink).exists()).toBe(true);
    });

    describe('when `highlight` prop is true', () => {
      let wrapperTemp;

      beforeEach(() => {
        wrapperTemp = createComponent({
          highlight: true,
        });
      });

      it('renders component root with class `is-focused`', () => {
        expect(wrapperTemp.classes()).toContain('is-focused');

        wrapperTemp.destroy();
      });
    });

    describe.each`
      isLabelSet | isLabelIndeterminate | testId                  | iconName
      ${true}    | ${false}             | ${'checked-icon'}       | ${'check'}
      ${false}   | ${true}              | ${'indeterminate-icon'} | ${'dash'}
    `(
      'when `isLabelSet` prop is $isLabelSet and `isLabelIndeterminate` is $isLabelIndeterminate',
      ({ isLabelSet, isLabelIndeterminate, testId, iconName }) => {
        let wrapperTemp;

        beforeEach(() => {
          wrapperTemp = createComponent({
            isLabelSet,
            isLabelIndeterminate,
          });
        });

        it('renders visible gl-icon component', () => {
          const iconEl = wrapperTemp.findComponent(`[data-testid="${testId}"]`);

          expect(iconEl.isVisible()).toBe(true);
          expect(iconEl.props('name')).toBe(iconName);

          wrapperTemp.destroy();
        });
      },
    );

    describe('when `isLabelSet` prop is false', () => {
      let wrapperTemp;
      let placeholderEl;

      beforeEach(() => {
        wrapperTemp = createComponent({
          isLabelSet: false,
        });
        placeholderEl = wrapperTemp.find('[data-testid="no-icon"]');
      });

      it('renders visible span element as placeholder instead of gl-icon', () => {
        expect(placeholderEl.isVisible()).toBe(true);

        wrapperTemp.destroy();
      });
    });

    it('renders label color element', () => {
      const colorEl = wrapper.find('[data-testid="label-color-box"]');

      expect(colorEl.exists()).toBe(true);
      expect(colorEl.attributes('style')).toBe('background-color: rgb(186, 218, 85);');
    });

    it('renders label title', () => {
      expect(wrapper.text()).toContain(mockLabel.title);
    });
  });
});
