import { mount } from '@vue/test-utils';
import { defineComponent, Fragment, h } from 'vue';
import VirtualList from 'vue-virtual-scroll-list';
import { useFakeRequestAnimationFrame } from 'helpers/fake_request_animation_frame';

const ITEM_SIZE = 20;
const VISIBLE_COUNT = 5;
const TOTAL_ITEMS = 100;

// eslint-disable-next-line vue/one-component-per-file
const ItemComponent = defineComponent({
  props: {
    index: { type: Number, required: true },
  },
  render() {
    return h('div', { class: 'item', style: { height: `${ITEM_SIZE}px` } }, `item${this.index}`);
  },
});

function createItems(count) {
  return Array.from({ length: count }, (_, i) => i);
}

function createWrapper(
  propsData = {},
  items = createItems(TOTAL_ITEMS),
  { asFragment = false } = {},
) {
  // eslint-disable-next-line vue/one-component-per-file
  const WrapperComponent = defineComponent({
    components: { VirtualList },
    props: {
      items: { type: Array, required: false, default: () => items },
      virtualListProps: { type: Object, required: false, default: () => ({}) },
    },
    render() {
      return h(
        VirtualList,
        {
          size: ITEM_SIZE,
          remain: VISIBLE_COUNT,
          ...this.virtualListProps,
        },
        {
          default: () => {
            const children = this.items.map((i) => h(ItemComponent, { key: i, index: i }));
            return asFragment ? [h(Fragment, children)] : children;
          },
        },
      );
    },
  });

  return mount(WrapperComponent, {
    propsData: {
      virtualListProps: propsData,
    },
  });
}

describe('vue_virtual_scroll_list_vue3', () => {
  let wrapper;

  describe('rendering', () => {
    beforeEach(() => {
      wrapper = createWrapper();
    });

    it('renders root element with correct tag', () => {
      const root = wrapper.find('[style*="overflow-y"]');
      expect(root.exists()).toBe(true);
      expect(root.element.tagName.toLowerCase()).toBe('div');
    });

    it('renders wrapper element with role="group"', () => {
      const group = wrapper.find('[role="group"]');
      expect(group.exists()).toBe(true);
      expect(group.element.tagName.toLowerCase()).toBe('div');
    });

    it('sets root element height based on size * remain', () => {
      const root = wrapper.find('[style*="overflow-y"]');
      expect(root.element.style.height).toBe(`${ITEM_SIZE * VISIBLE_COUNT}px`);
    });

    it('renders only a subset of items (keeps = remain + remain)', () => {
      const items = wrapper.findAll('.item');
      const keeps = VISIBLE_COUNT + VISIBLE_COUNT;
      expect(items).toHaveLength(keeps);
    });

    it('renders item content correctly', () => {
      const items = wrapper.findAll('.item');
      expect(items.at(0).text()).toBe('item0');
      expect(items.at(1).text()).toBe('item1');
    });
  });

  describe('when the items arrive as one Fragment, as a compiled v-for does', () => {
    beforeEach(() => {
      wrapper = createWrapper({}, createItems(TOTAL_ITEMS), { asFragment: true });
    });

    it('renders only a subset of items', () => {
      expect(wrapper.findAll('.item')).toHaveLength(VISIBLE_COUNT * 2);
    });

    it('sets padding-bottom for the items it does not render', () => {
      const wrapperEl = wrapper.find('[role="group"]');

      expect(wrapperEl.element.style.paddingBottom).not.toBe('0px');
    });
  });

  describe('with fewer items than keeps', () => {
    const smallCount = 3;

    beforeEach(() => {
      wrapper = createWrapper({}, createItems(smallCount));
    });

    it('renders all items', () => {
      const items = wrapper.findAll('.item');
      expect(items).toHaveLength(smallCount);
    });

    it('sets no padding', () => {
      const group = wrapper.find('[role="group"]');
      expect(group.element.style.paddingTop).toBe('0px');
      expect(group.element.style.paddingBottom).toBe('0px');
    });
  });

  describe('when the number of items changes after the first render', () => {
    useFakeRequestAnimationFrame();

    const findItems = () => wrapper.findAll('.item');
    const setItems = (count) => wrapper.setProps({ items: createItems(count) });

    describe('when items are added twice', () => {
      beforeEach(async () => {
        wrapper = createWrapper({}, createItems(2));
        await setItems(4);
        await setItems(6);
      });

      it('renders all items', () => {
        expect(findItems()).toHaveLength(6);
      });
    });

    describe('when items are added after a scroll', () => {
      beforeEach(async () => {
        wrapper = createWrapper({}, createItems(2));
        await wrapper.find('[style*="overflow-y"]').trigger('scroll');
        await setItems(4);
      });

      it('renders all items', () => {
        expect(findItems()).toHaveLength(4);
      });
    });

    describe('when more items than keeps are added', () => {
      beforeEach(async () => {
        wrapper = createWrapper({}, createItems(2));
        await setItems(TOTAL_ITEMS);
      });

      it('renders only a subset of items', () => {
        expect(findItems()).toHaveLength(10);
      });
    });

    describe('when items are removed after a scroll to the end', () => {
      beforeEach(async () => {
        wrapper = createWrapper({}, createItems(50));
        const root = wrapper.find('[style*="overflow-y"]');
        root.element.scrollTop = 900;
        await root.trigger('scroll');
        await setItems(30);
      });

      it('renders the last items', () => {
        expect(findItems()).toHaveLength(10);
        expect(findItems().at(0).text()).toBe('item20');
      });
    });
  });

  describe('custom tags and classes', () => {
    it('uses custom rtag for root element', () => {
      wrapper = createWrapper({ rtag: 'section' });
      const root = wrapper.find('section[style*="overflow-y"]');
      expect(root.exists()).toBe(true);
    });

    it('uses custom wtag for wrapper element', () => {
      wrapper = createWrapper({ wtag: 'ul' });
      const group = wrapper.find('ul[role="group"]');
      expect(group.exists()).toBe(true);
    });

    it('applies wclass to wrapper element', () => {
      wrapper = createWrapper({ wclass: 'my-wrapper' });
      const group = wrapper.find('[role="group"]');
      expect(group.classes()).toContain('my-wrapper');
    });
  });

  describe('bench prop', () => {
    describe('when bench is provided', () => {
      const bench = 3;

      beforeEach(() => {
        wrapper = createWrapper({ bench });
      });

      it('renders remain + bench items', () => {
        const items = wrapper.findAll('.item');
        expect(items).toHaveLength(VISIBLE_COUNT + bench);
      });
    });
  });

  describe('padding', () => {
    describe('when items exceed keeps', () => {
      beforeEach(() => {
        wrapper = createWrapper();
      });

      it('sets padding-bottom on wrapper', () => {
        const group = wrapper.find('[role="group"]');
        expect(group.element.style.paddingTop).toBe('0px');
        const paddingBottom = parseInt(group.element.style.paddingBottom, 10);
        expect(paddingBottom).toBeGreaterThan(0);
      });
    });
  });

  describe('scrollelement', () => {
    describe('when scrollelement is provided', () => {
      beforeEach(() => {
        const el = document.createElement('div');
        wrapper = createWrapper({ scrollelement: el });
      });

      it('renders without root scroll container', () => {
        const root = wrapper.find('[style*="overflow-y"]');
        expect(root.exists()).toBe(false);

        const group = wrapper.find('[role="group"]');
        expect(group.exists()).toBe(true);
      });
    });
  });

  describe('empty list', () => {
    describe('when no items provided', () => {
      beforeEach(() => {
        wrapper = createWrapper({}, []);
      });

      it('renders empty wrapper', () => {
        const group = wrapper.find('[role="group"]');
        expect(group.exists()).toBe(true);
        expect(wrapper.findAll('.item')).toHaveLength(0);
      });
    });
  });

  describe('overflow-y style', () => {
    describe('when size >= remain', () => {
      beforeEach(() => {
        wrapper = createWrapper({ size: ITEM_SIZE, remain: VISIBLE_COUNT });
      });

      it('sets overflow-y to auto', () => {
        const root = wrapper.find('[style*="overflow-y"]');
        expect(root.element.style.overflowY).toBe('auto');
      });
    });

    describe('when size < remain', () => {
      beforeEach(() => {
        wrapper = createWrapper({ size: 1, remain: 10 });
      });

      it('sets overflow-y to initial', () => {
        const root = wrapper.find('[style*="overflow-y"]');
        expect(root.element.style.overflowY).toBe('initial');
      });
    });
  });
});
