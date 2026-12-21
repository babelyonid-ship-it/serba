import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { getFirstComponentChild } from '~/lib/utils/vue3compat/get_first_component_child';
import { unmountVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import { initWebIdeLink } from '~/pages/projects/shared/web_ide_link/init_web_ide_link';

jest.mock('ee_else_ce/vue_shared/components/web_ide_link.vue', () => ({
  name: 'WebIdeButton',
  props: {
    isBlob: { type: Boolean, required: false, default: false },
    webIdeUrl: { type: String, required: false, default: '' },
    projectPath: { type: String, required: false, default: '' },
    gitRef: { type: String, required: false, default: '' },
  },
  render(h) {
    return h('div');
  },
}));

Vue.use(VueApollo);

describe('initWebIdeLink', () => {
  const createEl = (options) => {
    const el = document.createElement('div');
    el.dataset.options = JSON.stringify({ project_path: 'group/project', ...options });
    el.dataset.defaultBranch = 'main';
    document.body.appendChild(el);
    return el;
  };

  let app;

  const findButtonProps = () => getFirstComponentChild(app).$props;

  afterEach(() => {
    unmountVueApp(app);
    app = null;
    document.body.innerHTML = '';
  });

  it('returns null without an element', () => {
    expect(initWebIdeLink({ el: null })).toBe(null);
  });

  it('links a tree page to the Web IDE at the ref', () => {
    app = initWebIdeLink({ el: createEl({ ref: 'feature', is_blob: false }) });

    expect(findButtonProps()).toMatchObject({
      isBlob: false,
      webIdeUrl: '/-/ide/project/group/project/edit/feature/-/',
      projectPath: 'group/project',
      gitRef: 'feature',
    });
  });

  it('falls back to the default branch without a ref', () => {
    app = initWebIdeLink({ el: createEl({ is_blob: false }) });

    expect(findButtonProps().webIdeUrl).toBe('/-/ide/project/group/project/edit/main/-/');
  });

  it('keeps the blob URL from the dataset on a blob page', () => {
    app = initWebIdeLink({
      el: createEl({ ref: 'main', is_blob: true, web_ide_url: '/-/ide/project/blob' }),
    });

    expect(findButtonProps().webIdeUrl).toBe('/-/ide/project/blob');
  });
});
