import { shallowMount } from '@vue/test-utils';
import CodeBlock from '~/vue_shared/components/code_block.vue';

describe('Code Block', () => {
  let wrapper;

  const code = 'test-code';

  const createComponent = (propsData, slots = {}) => {
    wrapper = shallowMount(CodeBlock, {
      slots,
      propsData,
    });
  };

  it('overwrites the default slot', () => {
    createComponent({}, { default: 'DEFAULT SLOT' });

    expect(wrapper.element).toMatchInlineSnapshot(`
<pre
  class="!gl-rounded-base code code-block code-syntax-highlight-theme"
>
  DEFAULT SLOT
</pre>
`);
  });

  it('renders with empty code prop', () => {
    createComponent({});

    expect(wrapper.element).toMatchInlineSnapshot(`
<pre
  class="!gl-rounded-base code code-block code-syntax-highlight-theme"
>
  <code
    class="gl-block"
  />
</pre>
`);
  });

  describe('when the code prop is provided', () => {
    beforeEach(() => {
      createComponent({ code });
    });

    it('renders code prop', () => {
      expect(wrapper.element).toMatchInlineSnapshot(`
<pre
  class="!gl-rounded-base code code-block code-syntax-highlight-theme"
>
  <code
    class="gl-block"
  >
    test-code
  </code>
</pre>
`);
    });
  });

  describe('when the maxHeight prop is provided', () => {
    beforeEach(() => {
      createComponent({ code, maxHeight: '200px' });
    });

    it('sets maxHeight properly', () => {
      expect(wrapper.element).toMatchInlineSnapshot(`
<pre
  class="!gl-rounded-base code code-block code-syntax-highlight-theme"
  style="max-height: 200px; overflow-y: auto;"
>
  <code
    class="gl-block"
  >
    test-code
  </code>
</pre>
`);
    });
  });
});
