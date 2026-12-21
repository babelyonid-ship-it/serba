import { shallowMount } from '@vue/test-utils';
import { GlAnimatedChevronLgRightDownIcon, GlCollapse } from '@gitlab/ui';
import DrawerAccordion from 'ee/compliance_dashboard/components/shared/drawer_accordion.vue';

describe('DrawerAccordion', () => {
  let wrapper;
  const mockItems = [
    { id: 1, title: 'Item 1' },
    { id: 2, title: 'Item 2' },
  ];
  const toggleItem = (index) =>
    wrapper.findAllComponents(GlAnimatedChevronLgRightDownIcon).at(index).trigger('click');
  const findCollapses = () => wrapper.findAllComponents(GlCollapse);

  const createComponent = (props = {}) => {
    wrapper = shallowMount(DrawerAccordion, {
      propsData: {
        items: mockItems,
        ...props,
      },
      scopedSlots: {
        header: '<span class="test-header">{{ props.item.title }}</span>',
        default: '<div class="test-content">Content for {{ props.item.title }}</div>',
      },
    });
  };

  beforeEach(() => {
    createComponent();
  });

  it('renders header slot for each item', () => {
    const itemElements = wrapper.findAll('.test-header');
    expect(itemElements.at(0).html()).toContain('Item 1');
    expect(itemElements.at(1).html()).toContain('Item 2');
  });

  it('renders GlCollapse for each item', () => {
    expect(findCollapses()).toHaveLength(mockItems.length);
  });

  it('all items are collapsed by default', () => {
    expect(findCollapses().wrappers.every((c) => c.props('visible') === false)).toBe(true);
  });

  describe('when clicked', () => {
    beforeEach(async () => {
      await toggleItem(0);
    });

    it('toggles item visibility', () => {
      expect(findCollapses().at(0).props('visible')).toBe(true);
    });
  });

  describe('when another item is clicked', () => {
    beforeEach(async () => {
      const items = wrapper.findAll('.gl-flex.gl-cursor-pointer');
      await items.at(0).trigger('click');
      await items.at(1).trigger('click');
    });

    it('does not close previously opened item', () => {
      expect(findCollapses().at(0).props('visible')).toBe(true);
      expect(findCollapses().at(1).props('visible')).toBe(true);
    });
  });

  describe('when clicked twice', () => {
    beforeEach(async () => {
      await toggleItem(0);
      await toggleItem(0);
    });

    it('toggles off an item', () => {
      expect(findCollapses().at(0).props('visible')).toBe(false);
    });
  });

  describe('when items are empty', () => {
    beforeEach(() => {
      createComponent({ items: [] });
    });

    it('renders empty component', () => {
      expect(wrapper.text()).toBe('');
      expect(findCollapses()).toHaveLength(0);
    });
  });
});
