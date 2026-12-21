import { mount } from '@vue/test-utils';
import Sortable from 'sortablejs';
import { nextTick } from 'vue';

import DraggableCompat from '~/lib/utils/vue3compat/draggable_compat.vue';

describe('DraggableCompat', () => {
  let wrapper;

  const items = [
    { id: 'item-1', title: 'One' },
    { id: 'item-2', title: 'Two' },
  ];

  const createComponent = ({ template, data = {} }) => {
    wrapper = mount({
      components: { DraggableCompat },
      data() {
        return { items, showLeadingNode: false, showHeaderNode: false, ...data };
      },
      template,
    });
  };

  const findRenderedTexts = () => wrapper.findAll('li').wrappers.map((item) => item.text());
  const findListTexts = (selector) =>
    wrapper.findAll(`${selector} li`).wrappers.map((item) => item.text());
  const findItemElement = (title) =>
    wrapper.findAll('li').wrappers.find((item) => item.text() === title).element;
  // sortablejs is mocked in Jest, so read the callbacks vuedraggable gave it.
  const findSortableOptions = (listElement) =>
    Sortable.mock.calls.find(([rootElement]) => rootElement === listElement)[1];

  describe('when the v-for is the only node in the slot', () => {
    beforeEach(() => {
      createComponent({
        template: `
        <draggable-compat :value="items" item-key="id" tag="ul">
          <li v-for="item in items" :key="item.id">{{ item.title }}</li>
        </draggable-compat>`,
      });
    });

    it('renders an item per element', () => {
      expect(findRenderedTexts()).toEqual(['One', 'Two']);
    });
  });

  describe('when other nodes precede the v-for', () => {
    beforeEach(() => {
      createComponent({
        template: `
        <draggable-compat :value="items" item-key="id" tag="ul">
          <li v-if="showLeadingNode" key="leading">Leading</li>
          <li v-for="item in items" :key="item.id">{{ item.title }}</li>
        </draggable-compat>`,
      });
    });

    it('renders an item per element', () => {
      expect(findRenderedTexts()).toEqual(['One', 'Two']);
    });
  });

  it('renders items from every v-for in the slot', () => {
    createComponent({
      template: `
        <draggable-compat :value="items" item-key="id" tag="ul">
          <li v-for="item in items.slice(0, 1)" :key="item.id">{{ item.title }}</li>
          <li v-for="item in items.slice(1)" :key="item.id">{{ item.title }}</li>
        </draggable-compat>`,
    });

    expect(findRenderedTexts()).toEqual(['One', 'Two']);
  });

  it('resolves items through a function itemKey', () => {
    createComponent({
      template: `
        <draggable-compat :value="items" :item-key="(item) => item.id" tag="ul">
          <li v-if="showLeadingNode" key="leading">Leading</li>
          <li v-for="item in items" :key="item.id">{{ item.title }}</li>
        </draggable-compat>`,
    });

    expect(findRenderedTexts()).toEqual(['One', 'Two']);
  });

  describe('header and footer slots', () => {
    const templateWithHeaderAndFooter = `
      <draggable-compat :value="items" item-key="id" tag="ul">
        <template #header>
          <li v-if="showHeaderNode">Header</li>
        </template>
        <li v-for="item in items" :key="item.id">{{ item.title }}</li>
        <template #footer>
          <li v-for="n in footerNodeCount" :key="'footer-' + n">Footer {{ n }}</li>
          <li v-if="!items.length">Empty</li>
          <li>Last</li>
        </template>
      </draggable-compat>`;

    it('renders them around the items, in the order they were written', () => {
      createComponent({
        template: templateWithHeaderAndFooter,
        data: { showHeaderNode: true, footerNodeCount: 2 },
      });

      expect(findRenderedTexts()).toEqual(['Header', 'One', 'Two', 'Footer 1', 'Footer 2', 'Last']);
    });

    describe('when there are no items at all', () => {
      beforeEach(() => {
        createComponent({
          template: templateWithHeaderAndFooter,
          data: { items: [], footerNodeCount: 0 },
        });
      });

      it('renders the footer content', () => {
        expect(findRenderedTexts()).toEqual(['Empty', 'Last']);
      });
    });
  });

  // Sortable calls these callbacks after it has moved the dragged node in the DOM.
  describe('when an item is dragged to another position in its list', () => {
    const threeItems = [...items, { id: 'item-3', title: 'Three' }];

    beforeEach(async () => {
      createComponent({
        template: `
          <draggable-compat :value="items" item-key="id" tag="ul" @input="items = $event">
            <li v-for="item in items" :key="item.id">{{ item.title }}</li>
          </draggable-compat>`,
        data: { items: threeItems },
      });

      const listElement = wrapper.find('ul').element;
      const item = findItemElement('One');
      const { onStart, onUpdate } = findSortableOptions(listElement);

      onStart({ item });
      listElement.appendChild(item);
      onUpdate({ item, from: listElement, oldIndex: 0, newIndex: 2 });
      await nextTick();
    });

    it('emits the reordered list', () => {
      expect(wrapper.findComponent(DraggableCompat).emitted('input')).toEqual([
        [[threeItems[1], threeItems[2], threeItems[0]]],
      ]);
    });

    it('renders the items in the new order', () => {
      expect(findRenderedTexts()).toEqual(['Two', 'Three', 'One']);
    });

    it('emits the move as a change', () => {
      expect(wrapper.findComponent(DraggableCompat).emitted('change')).toEqual([
        [{ moved: { element: threeItems[0], oldIndex: 0, newIndex: 2 } }],
      ]);
    });
  });

  describe('when an item is dragged to another list', () => {
    const otherItems = [
      { id: 'item-3', title: 'Three' },
      { id: 'item-4', title: 'Four' },
    ];

    const findSource = () => wrapper.findAllComponents(DraggableCompat).at(0);
    const findTarget = () => wrapper.findAllComponents(DraggableCompat).at(1);

    beforeEach(async () => {
      createComponent({
        template: `
          <div>
            <draggable-compat :value="items" item-key="id" tag="ul" class="source" group="items" @input="items = $event">
              <li v-for="item in items" :key="item.id">{{ item.title }}</li>
            </draggable-compat>
            <draggable-compat :value="otherItems" item-key="id" tag="ul" class="target" group="items" @input="otherItems = $event">
              <li v-for="item in otherItems" :key="item.id">{{ item.title }}</li>
            </draggable-compat>
          </div>`,
        data: { otherItems },
      });

      const sourceElement = wrapper.find('.source').element;
      const targetElement = wrapper.find('.target').element;
      const item = findItemElement('One');

      findSortableOptions(sourceElement).onStart({ item });
      targetElement.insertBefore(item, targetElement.children[1]);
      findSortableOptions(targetElement).onAdd({ item, newIndex: 1 });
      findSortableOptions(sourceElement).onRemove({ item, oldIndex: 0 });
      await nextTick();
    });

    it('moves the item from one list to the other', () => {
      expect(findListTexts('.source')).toEqual(['Two']);
      expect(findListTexts('.target')).toEqual(['Three', 'One', 'Four']);
    });

    it('emits the removal from the source list as a change', () => {
      expect(findSource().emitted('change')).toEqual([
        [{ removed: { element: items[0], oldIndex: 0 } }],
      ]);
    });

    it('emits the addition to the target list as a change', () => {
      expect(findTarget().emitted('change')).toEqual([
        [{ added: { element: items[0], newIndex: 1 } }],
      ]);
    });
  });
});
