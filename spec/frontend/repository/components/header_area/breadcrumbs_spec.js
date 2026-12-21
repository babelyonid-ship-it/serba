import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlBreadcrumb } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import Breadcrumbs from '~/repository/components/header_area/breadcrumbs.vue';
import projectPathQuery from '~/repository/queries/project_path.query.graphql';
import projectShortPathQuery from '~/repository/queries/project_short_path.query.graphql';
import createApolloProvider from 'helpers/mock_apollo_helper';

const defaultMockRoute = {
  name: 'blobPath',
};

const TEST_PROJECT_PATH = 'test-project/path';
const TEST_PROJECT_SHORT_PATH = 'path';

Vue.use(VueApollo);

describe('Repository breadcrumbs component', () => {
  let wrapper;

  const factory = ({ currentPath, mockRoute = {}, mountOptions = {} } = {}) => {
    const apolloProvider = createApolloProvider();

    apolloProvider.clients.defaultClient.cache.writeQuery({
      query: projectPathQuery,
      data: {
        projectPath: TEST_PROJECT_PATH,
      },
    });
    apolloProvider.clients.defaultClient.cache.writeQuery({
      query: projectShortPathQuery,
      data: { projectShortPath: TEST_PROJECT_SHORT_PATH },
    });

    wrapper = shallowMount(Breadcrumbs, {
      apolloProvider,
      propsData: {
        currentPath,
      },
      mocks: {
        $route: {
          defaultMockRoute,
          ...mockRoute,
        },
      },
      ...mountOptions,
    });
  };

  const findGLBreadcrumb = () => wrapper.findComponent(GlBreadcrumb);

  beforeEach(() => {
    factory({
      currentPath: '/',
    });
  });

  it('renders the `gl-breadcrumb` component', () => {
    expect(findGLBreadcrumb().exists()).toBe(true);
    expect(findGLBreadcrumb().props()).toMatchObject({
      items: [
        {
          path: '/',
          text: TEST_PROJECT_SHORT_PATH,
          to: '/-/tree',
        },
      ],
    });
  });

  describe.each`
    path                        | linkCount
    ${'/'}                      | ${1}
    ${'app'}                    | ${2}
    ${'app/assets'}             | ${3}
    ${'app/assets/javascripts'} | ${4}
  `('with path $path', ({ path, linkCount }) => {
    beforeEach(() => {
      factory({
        currentPath: path,
      });
    });

    it('renders the expected number of links', () => {
      expect(findGLBreadcrumb().props('items')).toHaveLength(linkCount);
    });
  });

  describe.each`
    currentPath           | expectedPath | routeName
    ${'foo'}              | ${'foo'}     | ${'treePath'}
    ${'foo/bar'}          | ${'foo/bar'} | ${'treePath'}
    ${'foo/bar/index.js'} | ${'foo/bar'} | ${'blobPath'}
  `(
    'when path is $currentPath and routeName is $routeName',
    ({ currentPath, expectedPath, routeName }) => {
      beforeEach(() => {
        factory({
          currentPath,
          mockRoute: {
            name: routeName,
          },
        });
      });

      it('sets data-current-path', () => {
        expect(findGLBreadcrumb().attributes('data-current-path')).toBe(expectedPath);
      });
    },
  );

  it('renders data-current-path inside the `.js-repo-breadcrumbs` element used by the find-file shortcut', () => {
    factory({
      currentPath: 'foo/bar/index.js',
      mockRoute: { name: 'blobPath' },
      mountOptions: { attrs: { class: 'js-repo-breadcrumbs' } },
    });

    expect(
      wrapper.element.querySelector('.js-repo-breadcrumbs [data-current-path]').dataset.currentPath,
    ).toBe('foo/bar');
  });

  describe('copy-to-clipboard icon button', () => {
    describe.each`
      currentPath        | expected
      ${''}              | ${false}
      ${'/path/to/file'} | ${true}
    `('when currentPath is "$currentPath"', ({ currentPath, expected }) => {
      beforeEach(() => {
        factory({
          currentPath,
        });
      });

      it('renders the button only for a non-empty path, copying the current path', () => {
        expect(findGLBreadcrumb().props('showClipboardButton')).toBe(expected);
        if (expected) {
          expect(findGLBreadcrumb().props('pathToCopy')).toBe(currentPath);
          expect(findGLBreadcrumb().props('clipboardTooltipText')).toBe('Copy file path');
        }
      });
    });
  });
});
