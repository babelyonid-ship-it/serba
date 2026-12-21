import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlDisclosureDropdown } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { isLoggedIn } from '~/lib/utils/common_utils';
import { createAlert } from '~/alert';
import * as urlUtility from '~/lib/utils/url_utility';
import { SIMPLE_BLOB_VIEWER, RICH_BLOB_VIEWER, BLAME_VIEWER } from '~/blob/components/constants';
import projectInfoQuery from 'ee_else_ce/repository/queries/project_info.query.graphql';
import BlobOverflowMenu from '~/repository/components/header_area/blob_overflow_menu.vue';
import BlobDefaultActionsGroup from '~/repository/components/header_area/blob_default_actions_group.vue';
import BlobRepositoryActionsGroup from '~/repository/components/header_area/blob_repository_actions_group.vue';
import BlobButtonGroup from '~/repository/components/header_area/blob_button_group.vue';
import BlobDeleteFileGroup from '~/repository/components/header_area/blob_delete_file_group.vue';
import createRouter from '~/repository/router';
import { projectMock, blobControlsDataMock, refMock } from 'ee_else_ce_jest/repository/mock_data';

Vue.use(VueApollo);
jest.mock('~/alert');
jest.mock('~/lib/utils/common_utils', () => ({
  isLoggedIn: jest.fn().mockReturnValue(true),
}));

describe('Blob Overflow Menu', () => {
  let router;
  let wrapper;
  let fakeApollo;

  const projectPath = '/some/project';

  const projectInfoQuerySuccessResolver = jest
    .fn()
    .mockResolvedValue({ data: { project: projectMock } });
  const projectInfoQueryErrorResolver = jest.fn().mockRejectedValue(new Error('Request failed'));

  const createComponent = async ({
    propsData = {},
    projectInfoResolver = projectInfoQuerySuccessResolver,
    provide = {},
  } = {}) => {
    fakeApollo = createMockApollo([[projectInfoQuery, projectInfoResolver]]);
    router = createRouter(projectPath, refMock);

    await router.push({
      name: 'blobPathDecoded',
      params: { path: '/some/file.js' },
    });

    wrapper = shallowMountExtended(BlobOverflowMenu, {
      router,
      apolloProvider: fakeApollo,
      provide: {
        blobInfo: blobControlsDataMock.repository.blobs.nodes[0],
        currentRef: refMock,
        rootRef: 'main',
        glLicensedFeatures: {
          fileLocks: false,
        },
        ...provide,
      },
      propsData: {
        projectPath,
        userPermissions: blobControlsDataMock.userPermissions,
        ...propsData,
      },
      stub: {
        GlDisclosureDropdown,
      },
    });
    await waitForPromises();
  };

  const findBlobActionsDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findBlobDefaultActionsGroup = () => wrapper.findComponent(BlobDefaultActionsGroup);
  const findBlobButtonGroup = () => wrapper.findComponent(BlobButtonGroup);
  const findBlobRepositoryActionsGroup = () => wrapper.findComponent(BlobRepositoryActionsGroup);
  const findBlobDeleteFileGroup = () => wrapper.findComponent(BlobDeleteFileGroup);

  beforeEach(async () => {
    createAlert.mockClear();
    await createComponent();
  });

  afterEach(() => {
    fakeApollo = null;
  });

  it('renders blob actions dropdown', () => {
    expect(findBlobActionsDropdown().exists()).toBe(true);
    expect(findBlobActionsDropdown().props('toggleText')).toBe('File actions');
  });

  it('queries project info with the file path', () => {
    expect(projectInfoQuerySuccessResolver).toHaveBeenCalledWith(
      expect.objectContaining({
        projectPath,
        path: blobControlsDataMock.repository.blobs.nodes[0].path,
      }),
    );
  });

  describe('when projectInfo query fails', () => {
    beforeEach(async () => {
      await createComponent({ projectInfoResolver: projectInfoQueryErrorResolver });
    });

    it('creates an alert with the correct message', () => {
      expect(createAlert).toHaveBeenCalledWith({
        message: 'An error occurred while fetching lock information, please try again.',
      });
    });
  });

  describe('when blob info has not loaded yet', () => {
    // blob_controls.vue provides `{}` while its query is loading or after it fails,
    // so the viewers are undefined here
    beforeEach(async () => {
      await createComponent({ provide: { blobInfo: {} } });
    });

    it('still renders the file actions menu', () => {
      expect(findBlobActionsDropdown().exists()).toBe(true);
    });
  });

  describe('when the projectInfo query returns no project', () => {
    beforeEach(async () => {
      await createComponent({
        projectInfoResolver: jest.fn().mockResolvedValue({ data: { project: null } }),
      });
    });

    it('still renders the file actions menu without an error alert', () => {
      expect(findBlobActionsDropdown().exists()).toBe(true);
      expect(createAlert).not.toHaveBeenCalled();
    });
  });

  describe('active viewer based on plain attribute and blob.richViewer', () => {
    const { richViewer } = blobControlsDataMock.repository.blobs.nodes[0];

    describe.each`
      plain  | richViewerValue | activeViewerType
      ${'0'} | ${richViewer}   | ${RICH_BLOB_VIEWER}
      ${'1'} | ${richViewer}   | ${SIMPLE_BLOB_VIEWER}
      ${'0'} | ${null}         | ${SIMPLE_BLOB_VIEWER}
      ${'1'} | ${null}         | ${SIMPLE_BLOB_VIEWER}
    `(
      'when plain is $plain and richViewer is $richViewerValue',
      ({ plain, richViewerValue, activeViewerType }) => {
        beforeEach(async () => {
          await createComponent({
            provide: {
              blobInfo: {
                ...blobControlsDataMock.repository.blobs.nodes[0],
                richViewer: richViewerValue,
              },
            },
          });

          await router.replace({ query: { plain } });
          await nextTick();
        });

        it('sets the expected activeViewerType', () => {
          expect(findBlobDefaultActionsGroup().props('activeViewerType')).toBe(activeViewerType);
        });
      },
    );
  });

  describe('active viewer when blame is on', () => {
    describe.each`
      query                         | activeViewerType
      ${{ plain: '0', blame: '1' }} | ${BLAME_VIEWER}
      ${{ blame: '1' }}             | ${BLAME_VIEWER}
      ${{ plain: '1', blame: '1' }} | ${BLAME_VIEWER}
    `('when the query is $query', ({ query, activeViewerType }) => {
      beforeEach(async () => {
        await createComponent();

        await router.replace({ query });
        await nextTick();
      });

      it('sets the expected activeViewerType', () => {
        expect(findBlobDefaultActionsGroup().props('activeViewerType')).toBe(activeViewerType);
      });
    });

    it('enables copy after blame is turned off and the rich viewer is not showing', async () => {
      await createComponent();

      await router.replace({ query: { plain: '0', blame: '1' } });
      await nextTick();
      expect(findBlobDefaultActionsGroup().props('activeViewerType')).toBe(BLAME_VIEWER);

      await router.replace({ query: { plain: '1' } });
      await nextTick();
      expect(findBlobDefaultActionsGroup().props('activeViewerType')).toBe(SIMPLE_BLOB_VIEWER);
    });
  });

  describe('when the URL has a line hash', () => {
    beforeEach(async () => {
      jest.spyOn(urlUtility, 'getLocationHash').mockReturnValue('L20');
      await createComponent();
    });

    afterEach(() => {
      urlUtility.getLocationHash.mockRestore();
    });

    it('uses the simple viewer, like the blob viewer does', () => {
      expect(findBlobDefaultActionsGroup().props('activeViewerType')).toBe(SIMPLE_BLOB_VIEWER);
    });

    describe('when the plain param is removed, for example with the browser Back button', () => {
      beforeEach(async () => {
        await router.replace({ query: { plain: '0' } });
        await router.replace({ query: {} });
      });

      it('uses the simple viewer', () => {
        expect(findBlobDefaultActionsGroup().props('activeViewerType')).toBe(SIMPLE_BLOB_VIEWER);
      });
    });
  });

  describe('Default blob actions', () => {
    it('renders BlobDefaultActionsGroup component', () => {
      expect(findBlobDefaultActionsGroup().exists()).toBe(true);
    });

    describe('events', () => {
      describe('when overrideCopy is true', () => {
        beforeEach(async () => {
          await createComponent({
            propsData: {
              overrideCopy: true,
            },
          });

          findBlobDefaultActionsGroup().vm.$emit('copy');
        });

        it('proxy copy event', () => {
          expect(wrapper.emitted('copy')).toHaveLength(1);
        });
      });

      describe('when overrideCopy is false', () => {
        beforeEach(async () => {
          await createComponent({
            propsData: {
              overrideCopy: false,
            },
          });

          findBlobDefaultActionsGroup().vm.$emit('copy');
        });

        it('does not proxy copy event', () => {
          expect(wrapper.emitted('copy')).toBeUndefined();
        });
      });

      it('proxy show-fork-suggestion event from BlobButtonGRoup', () => {
        findBlobButtonGroup().vm.$emit('show-fork-suggestion');
        expect(wrapper.emitted('show-fork-suggestion')).toHaveLength(1);
      });

      it('proxy show-fork-suggestion event from BlobDeleteFileGRoup', () => {
        findBlobDeleteFileGroup().vm.$emit('show-fork-suggestion');
        expect(wrapper.emitted('show-fork-suggestion')).toHaveLength(1);
      });
    });
  });

  describe('Blob Button Group', () => {
    it('renders component', () => {
      expect(findBlobButtonGroup().exists()).toBe(true);
    });

    describe('when blob is archived', () => {
      beforeEach(async () => {
        await createComponent({
          provide: {
            blobInfo: {
              ...blobControlsDataMock.repository.blobs.nodes[0],
              archived: true,
            },
          },
        });
      });

      it('does not render', () => {
        expect(findBlobButtonGroup().exists()).toBe(false);
      });
    });

    describe('when user is not logged in', () => {
      beforeEach(async () => {
        isLoggedIn.mockImplementationOnce(() => false);
        await createComponent();
      });

      it('does not render', () => {
        expect(findBlobButtonGroup().exists()).toBe(false);
      });
    });
  });

  describe('Blob Delete File Group', () => {
    it('renders for a non-archived blob and a logged-in user', () => {
      expect(findBlobDeleteFileGroup().exists()).toBe(true);
    });

    describe('when blob is archived', () => {
      beforeEach(async () => {
        await createComponent({
          provide: {
            blobInfo: {
              ...blobControlsDataMock.repository.blobs.nodes[0],
              archived: true,
            },
          },
        });
      });

      it('does not render', () => {
        expect(findBlobDeleteFileGroup().exists()).toBe(false);
      });
    });

    describe('when user is not logged in', () => {
      beforeEach(async () => {
        isLoggedIn.mockImplementationOnce(() => false);
        await createComponent();
      });

      it('does not render', () => {
        expect(findBlobDeleteFileGroup().exists()).toBe(false);
      });
    });
  });

  describe('Blob Repository Actions Group', () => {
    it('renders component', () => {
      expect(findBlobRepositoryActionsGroup().exists()).toBe(true);
    });

    it('passes isBinaryFileType to the component', async () => {
      await createComponent({ propsData: { isBinaryFileType: true } });

      expect(findBlobRepositoryActionsGroup().props('isBinaryFileType')).toBe(true);
    });
  });
});
