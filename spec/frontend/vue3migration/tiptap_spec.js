import Vue, { nextTick } from 'vue';
import { VueRenderer } from '@tiptap/vue-2';

/*
 * This test verifies that Tiptap's VueRenderer.updateProps works correctly
 * with our Vue 3 compat patch that allows prop mutation when
 * __GITLAB_VUE3_MIGRATION_MUTABLE_PROPS__ is set.
 *
 * Tiptap's VueRenderer directly mutates $props to update node view components,
 * which normally fails in Vue 3's dev mode because props are readonly.
 * Our patch in vue.cjs.js skips shallowReadonly when the magic prop is set.
 *
 * In Vue 2, props are mutable by default, so this test passes in both modes.
 */
describe('Tiptap Vue compatibility', () => {
  let container;
  let warnSpy;

  beforeEach(() => {
    container = document.createElement('div');
    document.body.appendChild(container);

    warnSpy = jest.spyOn(console, 'warn').mockImplementation(() => {});
  });

  afterEach(() => {
    container?.remove();
    warnSpy?.mockRestore();
  });

  describe('VueRenderer.updateProps', () => {
    describe('when __GITLAB_VUE3_MIGRATION_MUTABLE_PROPS__ is set', () => {
      let watcherCalls;
      let renderer;

      beforeEach(async () => {
        watcherCalls = [];

        const TestComponent = Vue.extend({
          props: { selected: { type: Boolean, required: false } },
          watch: {
            selected: {
              immediate: true,
              handler(val) {
                watcherCalls.push(val);
              },
            },
          },
          render(h) {
            return h('div', String(this.selected));
          },
        });

        const props = { selected: false };
        Object.defineProperty(props, '__GITLAB_VUE3_MIGRATION_MUTABLE_PROPS__', {
          value: true,
          enumerable: true,
          configurable: true,
        });

        renderer = new VueRenderer(TestComponent, {
          propsData: props,
        });

        container.appendChild(renderer.element);
        await nextTick();
      });

      it('mutates props without readonly warnings', async () => {
        expect(watcherCalls).toContain(false);

        warnSpy.mockClear();

        renderer.updateProps({ selected: true });
        await nextTick();

        expect(watcherCalls).toContain(true);

        const readonlyWarnings = warnSpy.mock.calls.filter((call) =>
          call[0]?.includes?.('target is readonly'),
        );
        expect(readonlyWarnings).toHaveLength(0);

        renderer.destroy();
      });
    });
  });
});
