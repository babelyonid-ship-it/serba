import initMrWidget from '~/vue_merge_request_widget';
import { getFirstComponentChild } from '~/lib/utils/vue3compat/get_first_component_child';
import { unmountVueApp } from '~/lib/utils/vue3compat/init_vue_app';

const mockCheckStatus = jest.fn();

jest.mock('any_else_ce/vue_merge_request_widget/mr_widget_options.vue', () => ({
  name: 'MRWidgetOptions',
  inject: ['commitPathTemplate'],
  methods: {
    checkStatus(...args) {
      mockCheckStatus(this, ...args);
    },
  },
  render(h) {
    return h('div');
  },
}));

describe('initMrWidget', () => {
  let app;

  beforeEach(() => {
    window.gl = { mrWidgetData: { commit_path_template: '/commit/$COMMIT_SHA' } };
  });

  afterEach(() => {
    unmountVueApp(app);
    app = null;
    window.gl = {};
    document.body.innerHTML = '';
  });

  describe('with a mount element', () => {
    beforeEach(() => {
      document.body.innerHTML = '<div id="js-vue-mr-widget"></div>';
      app = initMrWidget();
    });

    it('provides the widget data to the widget', () => {
      expect(getFirstComponentChild(app).commitPathTemplate).toBe('/commit/$COMMIT_SHA');
    });

    it('exposes checkStatus of the widget instance', () => {
      window.gl.mrWidget.checkStatus();

      expect(mockCheckStatus).toHaveBeenCalledWith(getFirstComponentChild(app));
    });

    it('does not mount a second widget', () => {
      expect(initMrWidget()).toBe(null);
    });
  });

  describe('without a mount element', () => {
    it('returns null and exposes no widget', () => {
      expect(initMrWidget()).toBe(null);
      expect(window.gl.mrWidget).toBeUndefined();
    });
  });
});
