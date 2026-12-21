import { shallowMount } from '@vue/test-utils';
import { GlButton, GlAnimatedChevronLgDownUpIcon } from '@gitlab/ui';
import ExpandCollapseButton from '~/vue_shared/components/expand_collapse_button/expand_collapse_button.vue';

describe('ExpandCollapseButton', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = shallowMount(ExpandCollapseButton, {
      propsData: {
        isCollapsed: true,
        accessibleLabel: 'Address review comments',
        ...props,
      },
      stubs: {
        GlButton,
      },
    });
  };

  beforeEach(() => {
    createComponent();
  });

  const findExpandCollapseButton = () => wrapper.findComponent(ExpandCollapseButton);
  const findButton = () => wrapper.findComponent(GlButton);
  const findChevron = () => wrapper.findComponent(GlAnimatedChevronLgDownUpIcon);

  it('does not HTML-escape the accessible label', () => {
    createComponent({ accessibleLabel: "Merge branch 'feat-python-server'" });
    expect(findExpandCollapseButton().attributes('aria-label')).toBe(
      "Merge branch 'feat-python-server'",
    );
  });

  describe('when isCollapsed is true', () => {
    beforeEach(() => {
      createComponent({ isCollapsed: true });
    });

    it('labels the button with the accessible label only and sets aria-expanded to false', () => {
      expect(findExpandCollapseButton().attributes('aria-label')).toBe('Address review comments');
      expect(findExpandCollapseButton().attributes('aria-expanded')).toBe('false');
    });

    describe('when expand button is clicked', () => {
      beforeEach(async () => {
        await findExpandCollapseButton().vm.$emit('click');
      });

      it('emits click event', () => {
        expect(wrapper.emitted()).toEqual({ click: [[]] });
      });
    });
  });

  describe('when isCollapsed is false', () => {
    beforeEach(() => {
      createComponent({ isCollapsed: false });
    });

    it('keeps the same label and sets aria-expanded to true', () => {
      expect(findExpandCollapseButton().attributes('aria-label')).toBe('Address review comments');
      expect(findExpandCollapseButton().attributes('aria-expanded')).toBe('true');
    });

    describe('when collapse button is clicked', () => {
      beforeEach(async () => {
        await findExpandCollapseButton().vm.$emit('click');
      });

      it('emits click event', () => {
        expect(wrapper.emitted()).toEqual({ click: [[]] });
      });
    });
  });

  describe('loading', () => {
    it('is not loading and shows the chevron by default', () => {
      expect(findButton().props('loading')).toBe(false);
      expect(findChevron().exists()).toBe(true);
    });

    describe('when loading', () => {
      beforeEach(() => {
        createComponent({ loading: true });
      });

      it('shows a loading spinner instead of the chevron', () => {
        expect(findButton().props('loading')).toBe(true);
        expect(findChevron().exists()).toBe(false);
      });
    });
  });
});
