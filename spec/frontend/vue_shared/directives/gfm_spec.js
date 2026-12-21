import { shallowMount } from '@vue/test-utils';
import { gfm } from '~/vue_shared/directives/gfm';
import { renderGFM } from '~/behaviors/markdown/render_gfm';

jest.mock('~/behaviors/markdown/render_gfm');

describe('gfm directive', () => {
  let wrapper;

  const defaultTemplate = '<div v-gfm="markdown"></div>';
  const defaultMarkdown = '**Hello** _world_';

  const createComponent = ({ template = defaultTemplate, markdown = defaultMarkdown } = {}) => {
    const component = {
      directives: {
        gfm,
      },
      props: ['markdown', 'extra'],
      template,
    };

    wrapper = shallowMount(component, { propsData: { markdown } });
  };

  afterEach(() => {
    jest.clearAllMocks();
  });

  it('renders GFM', () => {
    createComponent();
    expect(renderGFM).toHaveBeenCalledWith(wrapper.element);
    expect(wrapper.text()).toBe('**Hello** _world_');
  });

  it('should sanitize the markdown content', () => {
    const markdown = '**Bold text**<script>alert(1)</script>';
    createComponent({ markdown });

    expect(wrapper.element.querySelector('script')).toBeNull();
  });

  it('should remove any existing children', () => {
    createComponent({
      template: '<div v-gfm="markdown">foo <i>bar</i></div>',
    });

    expect(wrapper.element.textContent).not.toContain('foo');
    expect(wrapper.element.textContent).not.toContain('bar');
  });

  describe('value updates', () => {
    describe('when value has not changed', () => {
      beforeEach(async () => {
        createComponent({ template: '<div v-gfm="markdown" :data-extra="extra"></div>' });

        await wrapper.setProps({ extra: 'changed' });
      });

      it('should not re-render', () => {
        expect(renderGFM).toHaveBeenCalledTimes(1);
      });
    });

    describe('when value changes', () => {
      beforeEach(async () => {
        createComponent({ markdown: 'Initial' });

        await wrapper.setProps({ markdown: 'Updated' });
      });

      it('should re-render', () => {
        expect(renderGFM).toHaveBeenCalledTimes(2);
        expect(wrapper.text()).toBe('Updated');
      });
    });
  });
});
