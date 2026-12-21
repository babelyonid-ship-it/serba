import { shallowMount } from '@vue/test-utils';
import { GlModal } from '@gitlab/ui';
import { nextTick } from 'vue';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';
import setWindowLocation from 'helpers/set_window_location_helper';
import CommitSection from '~/ci/pipeline_editor/components/commit/commit_section.vue';
import PipelineEditorDrawer from '~/ci/pipeline_editor/components/drawer/pipeline_editor_drawer.vue';
import JobAssistantDrawer from '~/ci/pipeline_editor/components/job_assistant_drawer/job_assistant_drawer.vue';
import PipelineEditorFileNav from '~/ci/pipeline_editor/components/file_nav/pipeline_editor_file_nav.vue';
import PipelineEditorFileTree from '~/ci/pipeline_editor/components/file_tree/container.vue';
import PipelineEditorHeader from '~/ci/pipeline_editor/components/header/pipeline_editor_header.vue';
import PipelineEditorTabs from '~/ci/pipeline_editor/components/pipeline_editor_tabs.vue';
import {
  CREATE_TAB,
  EDITOR_APP_DRAWER_HELP,
  EDITOR_APP_DRAWER_JOB_ASSISTANT,
  EDITOR_APP_DRAWER_NONE,
  FILE_TREE_DISPLAY_KEY,
  VALIDATE_TAB,
  MERGED_TAB,
  TABS_INDEX,
  VISUALIZE_TAB,
} from '~/ci/pipeline_editor/constants';
import PipelineEditorHome from '~/ci/pipeline_editor/pipeline_editor_home.vue';

import { mockLintResponse, mockCiYml } from './mock_data';

jest.mock('~/lib/utils/common_utils');

describe('Pipeline editor home wrapper', () => {
  let wrapper;

  const createComponent = ({ glFeatures = {}, stubs = {} } = {}) => {
    wrapper = extendedWrapper(
      shallowMount(PipelineEditorHome, {
        propsData: {
          ciConfigData: mockLintResponse,
          ciFileContent: mockCiYml,
          isNewCiConfigFile: false,
        },
        provide: {
          aiChatAvailable: false,
          projectFullPath: '',
          totalBranches: 19,
          identityVerificationRequired: false,
          identityVerificationPath: '',
          glFeatures: {
            ...glFeatures,
          },
        },
        stubs,
      }),
    );
  };

  const findCommitSection = () => wrapper.findComponent(CommitSection);
  const findFileNav = () => wrapper.findComponent(PipelineEditorFileNav);
  const findModal = () => wrapper.findComponent(GlModal);
  const findPipelineEditorDrawer = () => wrapper.findComponent(PipelineEditorDrawer);
  const findJobAssistantDrawer = () => wrapper.findComponent(JobAssistantDrawer);
  const findPipelineEditorFileTree = () => wrapper.findComponent(PipelineEditorFileTree);
  const findPipelineEditorHeader = () => wrapper.findComponent(PipelineEditorHeader);
  const findPipelineEditorTabs = () => wrapper.findComponent(PipelineEditorTabs);
  const findPipelineEditorFileNav = () => wrapper.findComponent(PipelineEditorFileNav);

  const clickHelpBtn = async () => {
    await findPipelineEditorDrawer().vm.$emit('switch-drawer', EDITOR_APP_DRAWER_HELP);
  };
  const clickJobAssistantBtn = async () => {
    await findJobAssistantDrawer().vm.$emit('switch-drawer', EDITOR_APP_DRAWER_JOB_ASSISTANT);
  };
  const closeDrawer = async (finder) => {
    await finder().vm.$emit('switch-drawer', EDITOR_APP_DRAWER_NONE);
  };

  afterEach(() => {
    localStorage.clear();
  });

  describe('initial render', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows the file nav', () => {
      expect(findFileNav().exists()).toBe(true);
    });

    it('shows the pipeline editor header', () => {
      expect(findPipelineEditorHeader().exists()).toBe(true);
    });

    it('shows the pipeline editor tabs', () => {
      expect(findPipelineEditorTabs().exists()).toBe(true);
    });

    it('shows the commit section by default', () => {
      expect(findCommitSection().exists()).toBe(true);
    });
  });

  describe('modal when switching branch', () => {
    describe('when `showSwitchBranchModal` value is false', () => {
      beforeEach(() => {
        createComponent();
      });

      it('is not visible', () => {
        expect(findModal().exists()).toBe(false);
      });
    });
    describe('when `showSwitchBranchModal` value is true', () => {
      beforeEach(async () => {
        createComponent();
        await findFileNav().vm.$emit('select-branch');
      });

      it('is visible', () => {
        expect(findModal().exists()).toBe(true);
      });

      it('passes `shouldLoadNewBranch` as false to the branch switcher', () => {
        expect(findFileNav().props('shouldLoadNewBranch')).toBe(false);
      });

      describe('when primary is selected', () => {
        beforeEach(async () => {
          await findModal().vm.$emit('primary');
        });

        it('passes down `shouldLoadNewBranch` to the branch switcher', () => {
          expect(findFileNav().props('shouldLoadNewBranch')).toBe(true);
        });
      });

      describe('when secondary action is selected', () => {
        beforeEach(async () => {
          await findModal().vm.$emit('secondary');
        });

        it('closes the modal', () => {
          expect(findModal().exists()).toBe(false);
        });
      });
    });
  });

  describe('commit form toggle', () => {
    beforeEach(() => {
      createComponent();
    });

    describe.each`
      tab              | shouldShow
      ${MERGED_TAB}    | ${false}
      ${VISUALIZE_TAB} | ${false}
      ${VALIDATE_TAB}  | ${false}
      ${CREATE_TAB}    | ${true}
    `('when the active tab is $tab', ({ tab, shouldShow }) => {
      beforeEach(async () => {
        await findPipelineEditorTabs().vm.$emit('set-current-tab', tab);
      });

      it(`${shouldShow ? 'shows' : 'hides'} the commit form`, () => {
        expect(findCommitSection().isVisible()).toBe(shouldShow);
      });
    });

    it('shows the commit form on the create tab', () => {
      expect(findCommitSection().isVisible()).toBe(true);
    });

    describe('when the merged tab is selected', () => {
      beforeEach(async () => {
        await findPipelineEditorTabs().vm.$emit('set-current-tab', MERGED_TAB);
      });

      it('hides the commit form', () => {
        expect(findCommitSection().isVisible()).toBe(false);
      });

      describe('when coming back to the create tab', () => {
        beforeEach(async () => {
          await findPipelineEditorTabs().vm.$emit('set-current-tab', CREATE_TAB);
        });

        it('shows the commit form again', () => {
          expect(findCommitSection().isVisible()).toBe(true);
        });
      });
    });

    describe('rendering with tab params', () => {
      describe.each`
        tab              | shouldShow
        ${MERGED_TAB}    | ${false}
        ${VISUALIZE_TAB} | ${false}
        ${VALIDATE_TAB}  | ${false}
        ${CREATE_TAB}    | ${true}
      `('when the tab query param is $tab', ({ tab, shouldShow }) => {
        beforeEach(async () => {
          setWindowLocation(`https://gitlab.test/ci/editor/?tab=${TABS_INDEX[tab]}`);
          await createComponent({ stubs: { PipelineEditorTabs } });
        });

        it(`${shouldShow ? 'shows' : 'hides'} the commit form`, () => {
          expect(findCommitSection().isVisible()).toBe(shouldShow);
        });
      });
    });
  });

  describe('help drawer', () => {
    beforeEach(() => {
      createComponent();
    });

    it('hides the drawer by default', () => {
      expect(findPipelineEditorDrawer().props('isVisible')).toBe(false);
    });

    it('toggles the drawer on button click', async () => {
      expect(findPipelineEditorDrawer().props('isVisible')).toBe(false);

      await clickHelpBtn();
      expect(findPipelineEditorDrawer().props('isVisible')).toBe(true);

      await closeDrawer(findPipelineEditorDrawer);
      expect(findPipelineEditorDrawer().props('isVisible')).toBe(false);
    });
  });

  describe('job assistant drawer', () => {
    beforeEach(() => {
      createComponent({
        glFeatures: {
          ciJobAssistantDrawer: true,
        },
      });
    });

    it('hides the job assistant drawer by default', () => {
      expect(findJobAssistantDrawer().props('isVisible')).toBe(false);
    });

    it('toggles the job assistant drawer on button click', async () => {
      expect(findJobAssistantDrawer().props('isVisible')).toBe(false);

      await clickJobAssistantBtn();
      expect(findJobAssistantDrawer().props('isVisible')).toBe(true);

      await closeDrawer(findJobAssistantDrawer);
      expect(findJobAssistantDrawer().props('isVisible')).toBe(false);
    });

    describe('when opened last', () => {
      beforeEach(async () => {
        await clickHelpBtn();
        await clickJobAssistantBtn();
      });

      it('covers helper drawer', () => {
        const jobAssistantIndex = Number(findJobAssistantDrawer().props().zIndex);
        const pipelineEditorDrawerIndex = Number(findPipelineEditorDrawer().props().zIndex);

        expect(jobAssistantIndex).toBeGreaterThan(pipelineEditorDrawerIndex);
      });
    });

    describe('when opened first', () => {
      beforeEach(async () => {
        await clickJobAssistantBtn();
        await clickHelpBtn();
      });

      it('is covered by helper drawer', () => {
        const jobAssistantIndex = Number(findJobAssistantDrawer().props().zIndex);
        const pipelineEditorDrawerIndex = Number(findPipelineEditorDrawer().props().zIndex);

        expect(jobAssistantIndex).toBeLessThan(pipelineEditorDrawerIndex);
      });
    });
  });

  describe('file tree', () => {
    const toggleFileTree = async () => {
      findPipelineEditorFileNav().vm.$emit('toggle-file-tree');
      await nextTick();
    };

    describe('file navigation', () => {
      beforeEach(() => {
        createComponent({});
      });

      it('toggles the drawer on `toggle-file-tree` event', async () => {
        await toggleFileTree();

        expect(findPipelineEditorFileTree().exists()).toBe(true);

        await toggleFileTree();

        expect(findPipelineEditorFileTree().exists()).toBe(false);
      });

      it('sets the display state in local storage', async () => {
        await toggleFileTree();

        expect(localStorage.getItem(FILE_TREE_DISPLAY_KEY)).toBe('true');

        await toggleFileTree();

        expect(localStorage.getItem(FILE_TREE_DISPLAY_KEY)).toBe('false');
      });
    });

    describe('when file tree display state is saved in local storage', () => {
      beforeEach(() => {
        localStorage.setItem(FILE_TREE_DISPLAY_KEY, 'true');
        createComponent();
      });

      it('shows the file tree by default', () => {
        expect(findPipelineEditorFileTree().exists()).toBe(true);
      });
    });

    describe('when file tree display state is not saved in local storage', () => {
      beforeEach(() => {
        createComponent();
      });

      it('hides the file tree by default', () => {
        expect(findPipelineEditorFileTree().exists()).toBe(false);
      });
    });
  });
});
