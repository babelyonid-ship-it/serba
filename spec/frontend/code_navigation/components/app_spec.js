import { shallowMount } from '@vue/test-utils';
import Vue from 'vue';
// eslint-disable-next-line no-restricted-imports
import Vuex from 'vuex';

import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import App from '~/code_navigation/components/app.vue';
import Popover from '~/code_navigation/components/popover.vue';
import createState from '~/code_navigation/store/state';

const setInitialData = jest.fn();
const fetchData = jest.fn();
const showDefinition = jest.fn();
let wrapper;

Vue.use(Vuex);

function factory(initialState = {}, props = {}) {
  const store = new Vuex.Store({
    state: {
      ...createState(),
      ...initialState,
      definitionPathPrefix: 'https://test.com/blob/main',
    },
    actions: {
      setInitialData,
      fetchData,
      showDefinition,
    },
  });

  wrapper = shallowMount(App, { store, propsData: { ...props } });
}

describe('Code navigation app component', () => {
  it('sets initial data on mount if the correct props are passed', () => {
    const codeNavigationPath = 'code/nav/path.js';
    const path = 'blob/path.js';
    const definitionPathPrefix = 'path/prefix';
    const wrapTextNodes = true;

    factory(
      {},
      { codeNavigationPath, blobPath: path, pathPrefix: definitionPathPrefix, wrapTextNodes },
    );

    expect(setInitialData).toHaveBeenCalledWith(expect.anything(), {
      blobs: [{ codeNavigationPath, path }],
      definitionPathPrefix,
      wrapTextNodes,
    });
  });

  it('fetches data on mount', () => {
    factory();

    expect(fetchData).toHaveBeenCalled();
  });

  describe('when no definition set', () => {
    beforeEach(() => {
      factory();
    });

    it('hides popover', () => {
      expect(wrapper.findComponent(Popover).exists()).toBe(false);
    });
  });

  describe('when definition set', () => {
    beforeEach(() => {
      factory({
        currentDefinition: { hover: 'console' },
        currentDefinitionPosition: { lineIndex: 0, charIndex: 0 },
        currentBlobPath: 'index.js',
      });
    });

    it('renders popover', () => {
      expect(wrapper.findComponent(Popover).exists()).toBe(true);
    });
  });

  describe('when clicking blob viewer', () => {
    beforeEach(() => {
      setHTMLFixture('<div class="blob-viewer"></div>');
      factory();
      document.querySelector('.blob-viewer').click();
    });

    afterEach(() => {
      resetHTMLFixture();
    });

    it('calls showDefinition', () => {
      expect(showDefinition).toHaveBeenCalled();
    });
  });
});
