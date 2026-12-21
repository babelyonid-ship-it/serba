import Vue, { nextTick } from 'vue';
import { GlForm, GlModal, GlCollapsibleListbox } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import VueApollo from 'vue-apollo';
import MockAdapter from 'axios-mock-adapter';
import { HTTP_STATUS_OK, HTTP_STATUS_UNPROCESSABLE_ENTITY } from '@gitlab/frontend-utils';
import { findTargetBranch as findTargetBranchMock } from 'ee_else_ce/merge_requests/utils/branch_finder';
import axios from '~/lib/utils/axios_utils';
import createMockApollo from 'helpers/mock_apollo_helper';
import { useConfigurePathHelpers } from 'helpers/configure_path_helpers';
import waitForPromises from 'helpers/wait_for_promises';
import SimpleCopyButton from '~/vue_shared/components/simple_copy_button.vue';
import { DEFAULT_DEBOUNCE_AND_THROTTLE_MS } from '~/lib/utils/constants';
import WorkItemCreateBranchMergeRequestModal from '~/work_items/components/work_item_development/work_item_create_branch_merge_request_modal.vue';
import getProjectRootRef from '~/work_items/graphql/get_project_root_ref.query.graphql';
import { createAlert } from '~/alert';
import { visitUrl } from '~/lib/utils/url_utility';
import ProjectFormGroup from '~/confidential_merge_request/components/project_form_group.vue';
import confidentialMergeRequestState from '~/confidential_merge_request/state';
import RefSelector from '~/vue_shared/components/ref/components/ref_selector.vue';

jest.mock('~/alert');
jest.mock('ee_else_ce/merge_requests/utils/branch_finder', () => ({
  findTargetBranch: jest.fn(),
}));
jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

jest.mock('~/confidential_merge_request/state', () => ({
  selectedProject: {
    pathWithNamespace: 'fullPath-fork-new',
  },
}));

describe('CreateBranchMergeRequestModal', () => {
  Vue.use(VueApollo);

  let wrapper;
  let mock;
  let mockApollo;

  const showToast = jest.fn();

  const projectRefHandler = jest.fn().mockResolvedValue({
    data: {
      project: {
        id: 'gid://gitlab/Project/2',
        repository: {
          rootRef: 'master',
          __typename: 'Repository',
        },
        __typename: 'Project',
      },
    },
  });

  const createWrapper = ({
    workItemIid = '1',
    showBranchFlow = true,
    showModal = true,
    workItemType = 'Issue',
    workItemFullPath = 'fullPath',
    groupPath = 'groupPath',
    projectId = 'gid://gitlab/Project/2',
    isConfidentialWorkItem = false,
    suggestedBranchName = 'suggested_branch_name#with_hash',
  } = {}) => {
    mockApollo = createMockApollo([[getProjectRootRef, projectRefHandler]]);

    wrapper = shallowMount(WorkItemCreateBranchMergeRequestModal, {
      apolloProvider: mockApollo,
      propsData: {
        workItemIid,
        workItemType,
        showBranchFlow,
        showModal,
        workItemFullPath,
        projectId,
        isConfidentialWorkItem,
        suggestedBranchName,
      },
      provide: {
        groupPath,
      },
      mocks: {
        $toast: {
          show: showToast,
        },
      },
      stubs: {
        RefSelector,
      },
    });
  };

  const findForm = () => wrapper.findComponent(GlForm);
  const findGlModal = () => wrapper.findComponent(GlModal);
  const firePrimaryEvent = () => findGlModal().vm.$emit('primary', { preventDefault: jest.fn() });
  const findPrimaryButton = () => findGlModal().props('actionPrimary');
  const findPrivateForksSelector = () => wrapper.findComponent(ProjectFormGroup);
  const findRefSelector = () => wrapper.findComponent(RefSelector);
  const findRefSelectorListBox = () =>
    wrapper.findComponent(RefSelector).findComponent(GlCollapsibleListbox);
  const findTargetBranch = () => wrapper.findComponent('[data-testid="target-name"]');
  const findCopyToClipboardButton = () => wrapper.findComponent(SimpleCopyButton);

  describe('when hosted at the root', () => {
    beforeEach(() => {
      mock = new MockAdapter(axios);
      mock
        .onGet('/fullPath/refs?search=suggested_branch_name%23with_hash')
        .reply(HTTP_STATUS_OK, { Branches: [] });
      return createWrapper();
    });

    afterEach(() => {
      mock.restore();
    });

    describe('on initialise', () => {
      beforeEach(() => {
        const branchesMock = [{ name: 'branch1' }, { name: 'branch2' }];
        const tagsMock = [{ name: 'tag1' }, { name: 'tag2' }];
        gon.api_version = 'v4';
        mock = new MockAdapter(axios);

        mock
          .onGet(`/api/v4/projects/2/repository/branches`)
          .reply(HTTP_STATUS_OK, branchesMock, { 'x-total': 1 });
        mock
          .onGet(`/api/v4/projects/2/repository/tags`)
          .reply(HTTP_STATUS_OK, tagsMock, { 'x-total': 1 });
      });

      it('shows the form', () => {
        expect(findForm().exists()).toBe(true);
      });

      describe('when the branch exists', () => {
        beforeEach(async () => {
          mock
            .onGet('/fullPath/refs?search=suggested_branch_name%23with_hash')
            .reply(HTTP_STATUS_OK, { Branches: ['suggested_branch_name#with_hash'] });
          createWrapper();
          await waitForPromises();
        });

        it('marks the suggested branch name as taken', () => {
          expect(findTargetBranch().props('value')).toBe('suggested_branch_name#with_hash');
          expect(findPrimaryButton().attributes.disabled).toBe(true);
        });
      });

      describe('when the suggestion arrives after the modal opens', () => {
        beforeEach(async () => {
          createWrapper({ suggestedBranchName: '' });
          await waitForPromises();
          await wrapper.setProps({ suggestedBranchName: 'suggested_branch_name#with_hash' });
        });

        it('fills the branch name', () => {
          expect(findTargetBranch().props('value')).toBe('suggested_branch_name#with_hash');
        });
      });

      describe('when a new suggestion arrives', () => {
        beforeEach(async () => {
          createWrapper();
          await waitForPromises();
          findTargetBranch().vm.$emit('input', 'my-branch');
          await wrapper.setProps({ suggestedBranchName: 'new_suggestion' });
        });

        it('keeps a typed branch name', () => {
          expect(findTargetBranch().props('value')).toBe('my-branch');
        });
      });

      it('ref selector dropdown only shows branches for create merge request flow', async () => {
        createWrapper({ showBranchFlow: false });

        await waitForPromises();
        const dropdownItems = findRefSelectorListBox().props('items');

        expect(dropdownItems.find((item) => item.text === 'Branches').options).toHaveLength(2);
        expect(dropdownItems.find((item) => item.text === 'Tags')).toBeUndefined();
      });

      it('ref selector dropdown shows tags and branches for create branch flow', async () => {
        createWrapper({ showBranchFlow: true });

        await waitForPromises();
        const dropdownItems = findRefSelectorListBox().props('items');

        expect(dropdownItems.find((item) => item.text === 'Branches').options).toHaveLength(2);
        expect(dropdownItems.find((item) => item.text === 'Tags').options).toHaveLength(2);
      });
    });

    describe('Branch name validation', () => {
      const refsPath = (search) => `/fullPath/refs?search=${search}`;
      const isSubmitLoading = () => findPrimaryButton().attributes.loading;
      const isSubmitDisabled = () => findPrimaryButton().attributes.disabled;
      const runDebounce = () => jest.advanceTimersByTime(DEFAULT_DEBOUNCE_AND_THROTTLE_MS);

      beforeEach(async () => {
        // The debounce mock is synchronous by default, which hides the window this
        // describe is about; make it behave like the real debounce instead.
        global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = DEFAULT_DEBOUNCE_AND_THROTTLE_MS;
        createWrapper();
        await waitForPromises();
        mock.resetHistory();
      });

      afterEach(() => {
        global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = undefined;
      });

      it('shows the submit button as loading from the first keystroke, before the debounced check runs', async () => {
        mock.onGet(refsPath('new-branch')).reply(HTTP_STATUS_OK, { Branches: [] });

        findTargetBranch().vm.$emit('input', 'new-branch');
        await nextTick();

        expect(isSubmitLoading()).toBe(true);
      });

      it('releases the submit button once the check has finished', async () => {
        mock.onGet(refsPath('new-branch')).reply(HTTP_STATUS_OK, { Branches: [] });

        findTargetBranch().vm.$emit('input', 'new-branch');
        runDebounce();
        await waitForPromises();

        expect(isSubmitLoading()).toBe(false);
        expect(isSubmitDisabled()).toBe(false);
      });

      describe('when a superseded check resolves while a newer one is in flight', () => {
        beforeEach(async () => {
          let resolveFirstCheck;
          mock.onGet(refsPath('new')).reply(
            () =>
              new Promise((resolve) => {
                resolveFirstCheck = () => resolve([HTTP_STATUS_OK, { Branches: [] }]);
              }),
          );
          mock.onGet(refsPath('new-branch')).reply(() => new Promise(() => {}));
          findTargetBranch().vm.$emit('input', 'new');
          runDebounce();
          await waitForPromises();
          findTargetBranch().vm.$emit('input', 'new-branch');
          runDebounce();
          await waitForPromises();
          resolveFirstCheck();
          await waitForPromises();
        });

        it('keeps the submit button loading', () => {
          expect(isSubmitLoading()).toBe(true);
        });
      });

      describe('when a superseded check resolves before the newer one starts', () => {
        beforeEach(async () => {
          let resolveFirstCheck;
          mock.onGet(refsPath('new')).reply(
            () =>
              new Promise((resolve) => {
                resolveFirstCheck = () => resolve([HTTP_STATUS_OK, { Branches: [] }]);
              }),
          );
          mock.onGet(refsPath('new-branch')).reply(() => new Promise(() => {}));
          findTargetBranch().vm.$emit('input', 'new');
          runDebounce();
          await waitForPromises();
          findTargetBranch().vm.$emit('input', 'new-branch');
          resolveFirstCheck();
          await waitForPromises();
        });

        it('keeps the submit button loading', () => {
          expect(isSubmitLoading()).toBe(true);
        });
      });

      describe('when the field is cleared during a check', () => {
        beforeEach(async () => {
          mock.onGet(refsPath('new')).reply(() => new Promise(() => {}));
          findTargetBranch().vm.$emit('input', 'new');
          runDebounce();
          await waitForPromises();
          findTargetBranch().vm.$emit('input', '');
          runDebounce();
          await waitForPromises();
        });

        it('releases the submit button and marks the branch invalid', () => {
          expect(
            mock.history.get
              .filter(({ url }) => url.startsWith('/fullPath/refs'))
              .map(({ url }) => url),
          ).toEqual([refsPath('new')]);
          expect(isSubmitLoading()).toBe(false);
          expect(isSubmitDisabled()).toBe(true);
        });
      });

      describe('when a confidential work item has no fork selected', () => {
        const { selectedProject } = confidentialMergeRequestState;

        beforeEach(async () => {
          confidentialMergeRequestState.selectedProject = {};
          createWrapper({ showBranchFlow: false, isConfidentialWorkItem: true });
          await waitForPromises();
          mock.resetHistory();
        });

        afterEach(() => {
          confidentialMergeRequestState.selectedProject = selectedProject;
        });

        it('releases the submit button without checking the branch name', async () => {
          findTargetBranch().vm.$emit('input', 'new-branch');
          runDebounce();
          await waitForPromises();

          expect(mock.history.get.filter(({ url }) => url.includes('/refs'))).toEqual([]);
          expect(isSubmitLoading()).toBe(false);
          expect(createAlert).not.toHaveBeenCalled();
        });
      });
    });

    describe('Branch creation', () => {
      it('calls the create branch mutation with the correct parameters', async () => {
        createWrapper();
        await waitForPromises();

        jest.spyOn(axios, 'post');
        mock
          .onPost('/fullPath/-/branches')
          .reply(HTTP_STATUS_OK, { data: { url: 'http://test.com/branch' } });

        firePrimaryEvent();
        await waitForPromises();

        expect(axios.post).toHaveBeenCalledWith(`/fullPath/-/branches`, {
          branch_name: 'suggested_branch_name#with_hash',
          confidential_issue_project_id: null,
          format: 'json',
          issue_iid: '1',
          ref: 'master',
        });
      });

      it('calls the create branch with correct source and target branch', async () => {
        createWrapper();
        await waitForPromises();

        jest.spyOn(axios, 'post');
        mock
          .onPost('/fullPath/-/branches')
          .reply(HTTP_STATUS_OK, { data: { url: 'http://test.com/branch' } });

        findRefSelector().vm.$emit('input', 'source');
        findTargetBranch().vm.$emit('input', 'target');
        firePrimaryEvent();

        await waitForPromises();

        expect(axios.post).toHaveBeenCalledWith(`/fullPath/-/branches`, {
          branch_name: 'target',
          confidential_issue_project_id: null,
          format: 'json',
          issue_iid: '1',
          ref: 'source',
        });
      });

      describe('Copy to clipboard', () => {
        it('shows a button that copies the branch name to the clipboard', async () => {
          findTargetBranch().vm.$emit('input', 'target');

          await nextTick();

          expect(findCopyToClipboardButton().exists()).toBe(true);
          expect(findCopyToClipboardButton().props()).toMatchObject({
            text: `target`,
            title: 'Copy to clipboard',
          });
        });
      });

      describe('when branch is created', () => {
        beforeEach(async () => {
          createWrapper();
          await waitForPromises();
          mock
            .onPost('/fullPath/-/branches')
            .reply(HTTP_STATUS_OK, { data: { url: 'http://test.com/branch' } });
          firePrimaryEvent();
          await waitForPromises();
        });

        it('shows a success toast message', () => {
          expect(showToast).toHaveBeenCalledWith('Branch created.', {
            autoHideDelay: 10000,
            action: {
              text: 'View branch',
              onClick: expect.any(Function),
            },
          });
        });
      });

      describe('when branch creation fails', () => {
        beforeEach(async () => {
          mock
            .onPost('/fullPath/-/branches')
            .reply(HTTP_STATUS_UNPROCESSABLE_ENTITY, { message: 'Error creating branch' });
          createWrapper();
          await waitForPromises();
          firePrimaryEvent();
          await waitForPromises();
        });

        it('shows an error alert', () => {
          expect(createAlert).toHaveBeenCalledWith({
            message: 'Failed to create a branch for this issue. Please try again.',
          });
        });
      });
    });

    describe('Merge request creation', () => {
      it('redirects to the the create merge branch request url with the correct parameters', async () => {
        createWrapper({ showBranchFlow: false });
        await waitForPromises();

        jest.spyOn(axios, 'post');
        mock
          .onPost('/fullPath/-/branches')
          .reply(HTTP_STATUS_OK, { name: 'target_mr', url: 'http://test.com/branch' });

        findRefSelector().vm.$emit('input', 'source_mr');
        findTargetBranch().vm.$emit('input', 'target_mr');
        firePrimaryEvent();

        await waitForPromises();

        expect(axios.post).toHaveBeenCalledWith(`/fullPath/-/branches`, {
          branch_name: 'target_mr',
          confidential_issue_project_id: null,
          format: 'json',
          issue_iid: '1',
          ref: 'source_mr',
        });

        await waitForPromises();

        await nextTick();

        expect(visitUrl).toHaveBeenCalledWith(
          '/fullPath/-/merge_requests/new?merge_request%5Bissue_iid%5D=1&merge_request%5Bsource_branch%5D=target_mr&merge_request%5Btarget_branch%5D=source_mr',
        );
      });

      it('uses the branch name returned by branch creation', async () => {
        createWrapper({ showBranchFlow: false });
        await waitForPromises();

        mock.onPost('/fullPath/-/branches').reply(HTTP_STATUS_OK, {
          name: 'created_branch',
          url: 'http://test.com/branch',
        });

        firePrimaryEvent();
        await waitForPromises();

        expect(visitUrl).toHaveBeenCalledWith(
          '/fullPath/-/merge_requests/new?merge_request%5Bissue_iid%5D=1&merge_request%5Bsource_branch%5D=created_branch&merge_request%5Btarget_branch%5D=master',
        );
      });

      describe('confidential merge request', () => {
        beforeEach(() => {
          createWrapper({ showBranchFlow: false, isConfidentialWorkItem: true });
          return waitForPromises();
        });

        it('shows the private forks selector', () => {
          expect(findPrivateForksSelector().exists()).toBe(true);
        });

        it('passes the required props to the private forks selector', () => {
          expect(findPrivateForksSelector().props()).toMatchObject({
            namespacePath: 'groupPath',
            projectPath: 'fullPath',
            helpPagePath: '/help/user/project/merge_requests/_index.md',
            newForkPath: '/fullPath/-/forks/new',
          });
        });

        it('enables the create merge request button if a private fork is selected', () => {
          expect(findPrimaryButton().attributes.disabled).toEqual(false);
        });

        it('replaces the create branch and create merge request paths with forkPath with passing of work item project id', async () => {
          jest.spyOn(axios, 'post');
          mock.onPost('/fullPath-fork-new/-/branches').reply(HTTP_STATUS_OK, {
            name: 'suggested_branch_name#with_hash',
            url: 'http://test.com/branch',
          });

          firePrimaryEvent();
          await waitForPromises();

          expect(axios.post).toHaveBeenCalledWith(`/fullPath-fork-new/-/branches`, {
            branch_name: 'suggested_branch_name#with_hash',
            confidential_issue_project_id: 'gid://gitlab/Project/2',
            format: 'json',
            issue_iid: '1',
            ref: 'master',
          });

          await waitForPromises();

          await nextTick();

          expect(visitUrl).toHaveBeenCalledWith(
            '/fullPath-fork-new/-/merge_requests/new?merge_request%5Bissue_iid%5D=1&merge_request%5Bsource_branch%5D=suggested_branch_name%23with_hash&merge_request%5Btarget_branch%5D=master',
          );
        });
      });

      describe('branch targets', () => {
        it('does not look up a branch target in the branch flow', async () => {
          createWrapper({ showBranchFlow: true });
          await waitForPromises();

          expect(findTargetBranchMock).not.toHaveBeenCalled();
        });

        it('sets the target branch to the branch target of the suggested branch name', async () => {
          findTargetBranchMock.mockResolvedValue('release');

          createWrapper({ showBranchFlow: false });
          await waitForPromises();

          expect(findTargetBranchMock).toHaveBeenCalledWith(
            'fullPath',
            'suggested_branch_name#with_hash',
            expect.anything(),
          );
          expect(findRefSelector().props('value')).toBe('release');
        });

        it('looks up the branch target of the work item project for a confidential work item', async () => {
          createWrapper({ showBranchFlow: false, isConfidentialWorkItem: true });
          await waitForPromises();

          expect(findTargetBranchMock).toHaveBeenCalledWith(
            'fullPath',
            'suggested_branch_name#with_hash',
            expect.anything(),
          );
        });

        describe('when no branch target is returned', () => {
          beforeEach(async () => {
            findTargetBranchMock.mockResolvedValue(null);
            createWrapper({ showBranchFlow: false });
            await waitForPromises();
            findRefSelector().vm.$emit('input', 'release/1.0');
            findTargetBranch().vm.$emit('input', 'my-source-branch');
            await waitForPromises();
          });

          it('keeps the selected target branch', () => {
            expect(findTargetBranchMock).toHaveBeenCalledWith(
              'fullPath',
              'my-source-branch',
              expect.anything(),
            );
            expect(findRefSelector().props('value')).toBe('release/1.0');
          });
        });

        it('discards a branch target for a branch name that has since changed', async () => {
          const resolvers = [];
          findTargetBranchMock.mockImplementation(
            () =>
              new Promise((resolve) => {
                resolvers.push(resolve);
              }),
          );

          createWrapper({ showBranchFlow: false });
          await waitForPromises();

          findTargetBranch().vm.$emit('input', 'my-source-branch');
          resolvers[0]('release');
          await waitForPromises();

          expect(findRefSelector().props('value')).toBe('master');
        });
      });
    });
  });

  describe('when hosted at a relative root', () => {
    useConfigurePathHelpers('/gitlab');

    beforeEach(() => {
      mock = new MockAdapter(axios);
      mock
        .onGet('/gitlab/fullPath/refs?search=suggested_branch_name')
        .reply(HTTP_STATUS_OK, { Branches: [] });
    });

    it('calls the create branch mutation with the correct parameters', async () => {
      createWrapper({ suggestedBranchName: 'suggested_branch_name' });
      await waitForPromises();

      jest.spyOn(axios, 'post');
      mock
        .onPost('/gitlab/fullPath/-/branches')
        .reply(HTTP_STATUS_OK, { data: { url: 'http://test.com/branch' } });

      firePrimaryEvent();
      await waitForPromises();

      expect(axios.post).toHaveBeenCalledWith(`/gitlab/fullPath/-/branches`, {
        branch_name: 'suggested_branch_name',
        confidential_issue_project_id: null,
        format: 'json',
        issue_iid: '1',
        ref: 'master',
      });
    });
  });
});
