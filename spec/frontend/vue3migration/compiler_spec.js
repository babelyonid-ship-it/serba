import { mount } from '@vue/test-utils';

import SlotsWithSameName from './components/slots_with_same_name.vue';
import VOnceInsideVIf from './components/v_once_inside_v_if.vue';
import KeyInsideTemplate from './components/key_inside_template.vue';
import CommentsOnRootLevel from './components/comments_on_root_level.vue';
import SlotWithComment from './components/slot_with_comment.vue';
import DefaultSlotWithComment from './components/default_slot_with_comment.vue';
import DynamicComponent from './components/dynamic_component.vue';
import CustomElement from './components/custom_element.vue';

describe('Vue.js 3 compiler edge cases', () => {
  it('does not throw for the same slot used with whitespace preserve (issue #6063)', () => {
    expect(() => mount(SlotsWithSameName)).not.toThrow();
  });

  it('does not throw for v-once inside v-if (issue #7725)', () => {
    expect(() => mount(VOnceInsideVIf)).not.toThrow();
  });

  describe('when key is inside template', () => {
    let wrapper;

    beforeEach(() => {
      wrapper = mount(KeyInsideTemplate);
    });

    it('renders vue.js 2 component', () => {
      expect(wrapper.text()).toBe('12345');
    });
  });

  it('passes attributes to component with trailing comments on root level', () => {
    const wrapper = mount(CommentsOnRootLevel, { propsData: { 'data-testid': 'test' } });
    expect(wrapper.html()).toBe('<div data-testid="test"></div>');
  });

  it('treats empty slots with comments as empty', () => {
    const wrapper = mount(SlotWithComment);
    expect(wrapper.html()).toBe('<div>SimpleComponent</div>');
  });

  it('treats empty default slot with comments as empty', () => {
    const wrapper = mount(DefaultSlotWithComment);
    expect(wrapper.html()).toBe('<div>SimpleComponent</div>');
  });

  it('does not leak tag="component" attribute on dynamic components', () => {
    const wrapper = mount(DynamicComponent, { propsData: { as: 'button' } });
    const el = wrapper.find('[data-testid="dynamic"]');
    expect(el.element.tagName).toBe('BUTTON');
    expect(el.attributes('tag')).toBeUndefined();
  });

  it('renders a custom element as an element, not a component', () => {
    const wrapper = mount(CustomElement);

    expect(wrapper.find('gl-emoji').attributes('data-name')).toBe('thumbsup');
  });
});
