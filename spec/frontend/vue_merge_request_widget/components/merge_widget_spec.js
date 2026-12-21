import Vue, { nextTick } from 'vue';
import { GlButtonGroup, GlFormTextarea, GlLink, GlSprintf } from '@gitlab/ui';
import VueApollo from 'vue-apollo';
import produce from 'immer';
import { createMockSubscription as createMockApolloSubscription } from 'mock-apollo-client';
import MockAdapter from 'axios-mock-adapter';
import { HTTP_STATUS_FORBIDDEN } from '@gitlab/frontend-utils';
import readyToMergeResponse from 'test_fixtures/graphql/merge_requests/states/merge_widget.query.graphql.json';
import axios from '~/lib/utils/axios_utils';
import { createAlert } from '~/alert';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import readyToMergeQuery from '~/vue_merge_request_widget/queries/states/merge_widget.query.graphql';
import CommitEdit from '~/vue_merge_request_widget/components/states/commit_edit.vue';
import CommitMessageDropdown from '~/vue_merge_request_widget/components/states/commit_message_dropdown.vue';
import ReadyToMerge from '~/vue_merge_request_widget/components/merge_widget.vue';
import SquashBeforeMerge from '~/vue_merge_request_widget/components/states/squash_before_merge.vue';
import MergeFailedPipelineConfirmationDialog from '~/vue_merge_request_widget/components/states/merge_failed_pipeline_confirmation_dialog.vue';
import RebaseConfirmationDialog from '~/vue_merge_request_widget/components/states/rebase_confirmation_dialog.vue';
import { MWCP_MERGE_STRATEGY } from '~/vue_merge_request_widget/constants';
import eventHub from '~/vue_merge_request_widget/event_hub';
import readyToMergeSubscription from '~/vue_merge_request_widget/queries/states/merge_widget.subscription.graphql';
import { joinPaths } from '~/lib/utils/url_utility';

jest.mock('~/alert');
jest.mock('~/lib/utils/simple_poll', () =>
  jest.fn().mockImplementation(jest.requireActual('~/lib/utils/simple_poll').default),
);

const commitMessage = readyToMergeResponse.data.project.mergeRequest.defaultMergeCommitMessage;
const squashCommitMessage =
  readyToMergeResponse.data.project.mergeRequest.defaultSquashCommitMessage;
const createTestMr = (customConfig) => {
  const mr = {
    iid: 1,
    isPipelineActive: false,
    pipeline: null,
    isPipelineFailed: false,
    isPipelinePassing: false,
    isMergeAllowed: true,
    isApproved: true,
    onlyAllowMergeIfPipelineSucceeds: false,
    ffOnlyEnabled: false,
    hasCI: false,
    ciStatus: null,
    sha: '12345678',
    squash: false,
    squashIsReadonly: false,
    squashIsSelected: false,
    commitMessage,
    squashCommitMessage,
    defaultMergeCommitMessage: commitMessage,
    defaultSquashCommitMessage: squashCommitMessage,
    shouldRemoveSourceBranch: true,
    canRemoveSourceBranch: false,
    targetBranch: 'main',
    preferredAutoMergeStrategy: MWCP_MERGE_STRATEGY,
    availableAutoMergeStrategies: [MWCP_MERGE_STRATEGY],
    mergeImmediatelyDocsPath: 'path/to/merge/immediately/docs',
    transitionStateMachine: (transition) => eventHub.$emit('StateMachineValueChanged', transition),
    translateStateToMachine: () => this.transitionStateMachine(),
    state: 'readyToMerge',
    canMerge: true,
    userPermissions: {
      removeSourceBranch: true,
      canMerge: true,
    },
    targetProjectId: 1,
  };

  Object.assign(mr, customConfig.mr);

  return mr;
};

const createTestService = () => ({
  merge: jest.fn().mockResolvedValue(),
  poll: jest.fn().mockResolvedValue(),
});

Vue.use(VueApollo);

let service;
let wrapper;
let readyToMergeResponseSpy;
let mockedSubscription;

const createReadyToMergeResponse = (customMr) => {
  return produce(readyToMergeResponse, (draft) => {
    Object.assign(draft.data.project.mergeRequest, customMr);
  });
};

const createComponent = (customConfig = {}, createState = true, provide = {}) => {
  mockedSubscription = createMockApolloSubscription();
  const apolloProvider = createMockApollo([[readyToMergeQuery, readyToMergeResponseSpy]]);
  const subscriptionResponse = {
    data: { mergeRequestMergeStatusUpdated: { ...readyToMergeResponse.data.project.mergeRequest } },
  };
  subscriptionResponse.data.mergeRequestMergeStatusUpdated.defaultMergeCommitMessage =
    'New default merge commit message';

  const subscriptionHandlers = [[readyToMergeSubscription, () => mockedSubscription]];

  subscriptionHandlers.forEach(([query, stream]) => {
    apolloProvider.defaultClient.setRequestHandler(query, stream);
  });

  wrapper = shallowMountExtended(ReadyToMerge, {
    propsData: {
      mr: createTestMr(customConfig),
      service,
    },
    data() {
      if (createState) {
        return {
          loading: false,
          state: {
            ...createTestMr(customConfig),
          },
        };
      }
      return {
        loading: true,
      };
    },
    stubs: {
      CommitEdit,
      GlFormTextarea,
      GlSprintf,
    },
    provide,
    apolloProvider,
  });
};

const findMergeButton = () => wrapper.findComponent('[data-testid="merge-button"]');
const findMergeButtonGroup = () => wrapper.findComponent(GlButtonGroup);
const findMergeImmediatelyDropdown = () =>
  wrapper.find('[data-testid="merge-immediately-dropdown"');
const findSourceBranchDeletedText = () =>
  wrapper.find('[data-testid="source-branch-deleted-text"]');
const findPipelineFailedConfirmModal = () =>
  wrapper.findComponent(MergeFailedPipelineConfirmationDialog);
const findCheckboxElement = () => wrapper.findComponent(SquashBeforeMerge);
const findCommitEditElements = () => wrapper.findAllComponents(CommitEdit);
const findCommitDropdownElement = () => wrapper.findComponent(CommitMessageDropdown);
const findFirstCommitEditLabel = () => findCommitEditElements().at(0).props('label');
const findTipLink = () => wrapper.findComponent(GlSprintf);
const findCommitEditWithInputId = (inputId) =>
  findCommitEditElements().wrappers.find((x) => x.props('inputId') === inputId);
const findMergeCommitMessage = () => findCommitEditWithInputId('merge-message-edit').props('value');
const findSquashCommitMessage = () =>
  findCommitEditWithInputId('squash-message-edit').props('value');
const findDeleteSourceBranchCheckbox = () =>
  wrapper.findComponent('[data-testid="delete-source-branch-checkbox"]');

const triggerApprovalUpdated = () => eventHub.$emit('ApprovalUpdated');
const triggerEditCommitInput = () =>
  wrapper.findComponent('[data-testid="widget_edit_commit_message"]').vm.$emit('input', true);
const triggerEditSquashInput = (text) =>
  findCommitEditWithInputId('squash-message-edit').vm.$emit('input', text);
const triggerEditMergeInput = (text) =>
  wrapper.findComponent('[data-testid="merge-commit-message"]').vm.$emit('input', text);
const findMergeHelperText = () => wrapper.find('[data-testid="auto-merge-helper-text"]');
const findTextareas = () => wrapper.findAllComponents(GlFormTextarea);

describe('ReadyToMerge', () => {
  beforeEach(() => {
    service = createTestService();
    readyToMergeResponseSpy = jest.fn().mockResolvedValueOnce(readyToMergeResponse);
  });

  describe('computed', () => {
    describe('status', () => {
      it('defaults to success', () => {
        createComponent({ mr: { pipeline: true, availableAutoMergeStrategies: [] } });

        expect(wrapper.vm.status).toEqual('success');
      });

      describe('when MR has CI but also has an unknown status', () => {
        beforeEach(() => {
          createComponent({ mr: { hasCI: true } });
        });

        it('returns failed', () => {
          expect(wrapper.vm.status).toEqual('failed');
        });
      });

      describe('when MR has no pipeline', () => {
        beforeEach(() => {
          createComponent({ mr: { availableAutoMergeStrategies: [] } });
        });

        it('returns default', () => {
          expect(wrapper.vm.status).toEqual('success');
        });
      });

      describe('when pipeline is active', () => {
        beforeEach(() => {
          createComponent({ mr: { pipeline: { active: true }, isPipelineActive: true } });
        });

        it('returns pending', () => {
          expect(wrapper.vm.status).toEqual('pending');
        });
      });

      describe('when pipeline is failed', () => {
        beforeEach(() => {
          createComponent({
            mr: { pipeline: { status: 'FAILED' }, availableAutoMergeStrategies: [], hasCI: true },
          });
        });

        it('returns failed', () => {
          expect(wrapper.vm.status).toEqual('failed');
        });
      });
    });
  });

  describe('merge button text', () => {
    describe('when no auto merge strategies are available', () => {
      beforeEach(() => {
        createComponent({
          mr: { availableAutoMergeStrategies: [] },
        });
      });

      it('should return "Merge"', () => {
        expect(findMergeButton().text()).toBe('Merge');
      });
    });

    describe('when an auto merge strategy is preferred', () => {
      beforeEach(() => {
        createComponent({ mr: { preferredAutoMergeStrategy: MWCP_MERGE_STRATEGY } });
      });

      it('shows Set to auto-merge in the button and the merge checks helper text', () => {
        expect(findMergeButton().text()).toBe('Set to auto-merge');
        expect(findMergeHelperText().text()).toBe('Merge when all merge checks pass');
      });
    });

    describe('when pipeline has failed and has an auto merge strategy', () => {
      beforeEach(() => {
        createComponent({
          mr: {
            pipeline: { status: 'FAILED' },
            availableAutoMergeStrategies: [MWCP_MERGE_STRATEGY],
            hasCI: true,
          },
        });
      });

      it('should show merge help text', () => {
        expect(findMergeButton().text()).toBe('Set to auto-merge');
        expect(findMergeHelperText().text()).toBe('Merge when all merge checks pass');
      });
    });
  });

  describe('merge immediately dropdown', () => {
    it('dropdown should be visible if auto merge is available', () => {
      createComponent({
        mr: {
          availableAutoMergeStrategies: [MWCP_MERGE_STRATEGY],
          isMergeAllowed: true,
          headPipeline: { active: false },
          onlyAllowMergeIfPipelineSucceeds: false,
        },
      });

      expect(findMergeImmediatelyDropdown().exists()).toBe(true);
    });

    it('dropdown should be hidden if auto merge is unavailable', () => {
      createComponent({
        mr: {
          availableAutoMergeStrategies: [],
          isMergeAllowed: true,
          headPipeline: { active: true },
          onlyAllowMergeIfPipelineSucceeds: false,
        },
      });

      expect(findMergeImmediatelyDropdown().exists()).toBe(false);
    });

    it('dropdown should be hidden if the MR is not mergeable', () => {
      createComponent({
        mr: {
          availableAutoMergeStrategies: [MWCP_MERGE_STRATEGY],
          isMergeAllowed: false,
          headPipeline: { active: true },
          onlyAllowMergeIfPipelineSucceeds: false,
        },
      });

      expect(findMergeImmediatelyDropdown().exists()).toBe(false);
    });
  });

  describe('merge button shimmer', () => {
    const shimmerClass = 'mr-merge-button-shimmer';
    const withFlag = { glFeatures: { mergeButtonShimmer: true } };

    describe('when the feature flag is off', () => {
      beforeEach(() => {
        createComponent();
      });

      it('is not applied', () => {
        expect(findMergeButtonGroup().classes()).not.toContain(shimmerClass);
      });
    });

    describe('when the feature flag is on', () => {
      beforeEach(() => {
        createComponent({}, true, withFlag);
      });

      it('is applied to the merge button group', () => {
        expect(findMergeButtonGroup().classes()).toContain(shimmerClass);
      });
    });

    describe('when the merge button is disabled', () => {
      beforeEach(() => {
        createComponent({ mr: { commitMessage: '' } }, true, withFlag);
      });

      it('is not applied', () => {
        expect(findMergeButtonGroup().classes()).not.toContain(shimmerClass);
      });
    });

    it('is not applied while auto-merge strategies are loading', () => {
      createComponent({ mr: { availableAutoMergeStrategies: undefined } }, true, withFlag);

      expect(findMergeButtonGroup().classes()).not.toContain(shimmerClass);
    });

    it('is removed while the merge request is being made', async () => {
      createComponent({ mr: { isMergeAllowed: true } }, true, withFlag);

      findMergeButton().vm.$emit('click');
      await nextTick();

      expect(findMergeButtonGroup().classes()).not.toContain(shimmerClass);
    });
  });

  describe('merge button disabled state', () => {
    it('should not be disabled initally', () => {
      createComponent();

      expect(findMergeButton().props('disabled')).toBe(false);
    });

    describe('when there is no commit message', () => {
      beforeEach(() => {
        createComponent({ mr: { commitMessage: '' } });
      });

      it('should be disabled', () => {
        expect(findMergeButton().props('disabled')).toBe(true);
      });
    });

    it('should not exist if merge is not allowed', () => {
      createComponent({ mr: { state: 'mergeChecksFailed' } });

      expect(findMergeButton().exists()).toBe(false);
    });

    describe('when making request', () => {
      beforeEach(async () => {
        jest.spyOn(service, 'merge').mockReturnValue(new Promise(() => {}));
        // Matches the query response so the autoMergeEnabled watcher can't reset loading.
        createComponent({ mr: { isMergeAllowed: true, autoMergeEnabled: false } }, true);

        findMergeButton().vm.$emit('click');
        await nextTick();
      });

      it('should be disabled', () => {
        expect(findMergeButton().props('disabled')).toBe(true);
      });
    });

    describe('when auto-merge is genuinely unavailable (loaded empty [])', () => {
      // [] means "loaded, no auto-merge strategy", so an immediate Merge is the correct
      // action and the button must stay enabled. Only `undefined` (not yet loaded) disables it.
      beforeEach(() => {
        createComponent({ mr: { availableAutoMergeStrategies: [] } });
      });

      it('stays enabled', () => {
        expect(findMergeButton().props('disabled')).toBe(false);
        expect(findMergeButton().text()).toBe('Merge');
      });
    });

    it('shows a spinner instead of a clickable button while strategies are still loading', () => {
      // Regression for #593704: strategies load from a separate poll, so a
      // clickable "Merge" button here would let a user immediately merge and
      // bypass a merge train before auto-merge availability is known. Show a
      // loading spinner (and keep it non-interactive) until the poll resolves.
      createComponent({ mr: { availableAutoMergeStrategies: undefined } });

      expect(findMergeButton().props('loading')).toBe(true);
      expect(findMergeButton().props('disabled')).toBe(true);
      expect(findMergeButton().text()).toBe('Checking if auto-merge is available…');
    });

    it('enables the auto-merge action once strategies arrive from the poll', async () => {
      // Simulates the real lifecycle: initial data has no strategies
      // (undefined) until the widget poll populates them as an array.
      createComponent({ mr: { availableAutoMergeStrategies: undefined } });
      expect(findMergeButton().props('loading')).toBe(true);

      await wrapper.setProps({
        mr: createTestMr({ mr: { availableAutoMergeStrategies: [MWCP_MERGE_STRATEGY] } }),
      });

      expect(findMergeButton().props('loading')).toBe(false);
      expect(findMergeButton().props('disabled')).toBe(false);
      expect(findMergeButton().text()).toBe('Set to auto-merge');
    });
  });

  describe('sourceBranchDeletedText', () => {
    const should = 'Source branch will be deleted.';
    const shouldNot = 'Source branch will not be deleted.';
    const did = 'Deleted the source branch.';
    const didNot = 'Did not delete the source branch.';
    const scenarios = [
      "the MR hasn't merged yet, and the backend-provided value expects to delete the branch",
      "the MR hasn't merged yet, and the backend-provided value expects to leave the branch",
      "the MR hasn't merged yet, and the backend-provided value is a non-boolean falsey value",
      "the MR hasn't merged yet, and the backend-provided value is a non-boolean truthy value",
      'the MR has been merged, and the backend reports that the branch has been removed',
      'the MR has been merged, and the backend reports that the branch has not been removed',
      'the MR has been merged, and the backend reports a non-boolean falsey value',
      'the MR has been merged, and the backend reports a non-boolean truthy value',
    ];

    it.each`
      describe        | premerge | mrShould  | mrRemoved | output
      ${scenarios[0]} | ${true}  | ${true}   | ${null}   | ${should}
      ${scenarios[1]} | ${true}  | ${false}  | ${null}   | ${shouldNot}
      ${scenarios[2]} | ${true}  | ${null}   | ${null}   | ${shouldNot}
      ${scenarios[3]} | ${true}  | ${'yeah'} | ${null}   | ${should}
      ${scenarios[4]} | ${false} | ${null}   | ${true}   | ${did}
      ${scenarios[5]} | ${false} | ${null}   | ${false}  | ${didNot}
      ${scenarios[6]} | ${false} | ${null}   | ${null}   | ${didNot}
      ${scenarios[7]} | ${false} | ${null}   | ${'yep'}  | ${did}
    `(
      'in the case that $describe, returns "$output"',
      ({ premerge, mrShould, mrRemoved, output }) => {
        createComponent({
          mr: {
            state: !premerge ? 'merged' : 'literally-anything-else',
            shouldRemoveSourceBranch: mrShould,
            sourceBranchRemoved: mrRemoved,
            autoMergeEnabled: true,
          },
        });

        expect(findSourceBranchDeletedText().text()).toBe(output);
      },
    );

    describe('when source branch is protected', () => {
      describe.each`
        mrShould | description
        ${true}  | ${'removeSourceBranch is true'}
        ${false} | ${'removeSourceBranch is false'}
      `('when $description', ({ mrShould }) => {
        beforeEach(() => {
          createComponent({
            mr: {
              state: 'literally-anything-else',
              shouldRemoveSourceBranch: mrShould,
              autoMergeEnabled: true,
              sourceBranchProtected: true,
            },
          });
        });

        it('returns "Source branch will not be deleted."', () => {
          expect(findSourceBranchDeletedText().text()).toBe(shouldNot);
        });
      });
    });
  });

  describe('Merge Button Variant', () => {
    it('defaults to confirm class', () => {
      createComponent({
        mr: { availableAutoMergeStrategies: [] },
      });

      expect(findMergeButton().attributes('variant')).toBe('confirm');
    });
  });

  describe('Merge button click', () => {
    const response = (status) => ({
      data: {
        status,
      },
    });

    beforeEach(() => {
      readyToMergeResponseSpy = jest
        .fn()
        .mockResolvedValueOnce(createReadyToMergeResponse({ squash: true, squashOnMerge: true }))
        .mockResolvedValue(
          createReadyToMergeResponse({
            squash: true,
            squashOnMerge: true,
            defaultMergeCommitMessage: '',
            defaultSquashCommitMessage: '',
          }),
        );
    });

    it('should handle auto merge', async () => {
      createComponent({ mr: { shouldRemoveSourceBranch: false } }, true);

      jest.spyOn(eventHub, '$emit').mockImplementation(() => {});
      jest.spyOn(service, 'merge').mockResolvedValue(response(MWCP_MERGE_STRATEGY));

      findMergeButton().vm.$emit('click');

      await waitForPromises();

      expect(eventHub.$emit).toHaveBeenCalledWith('mr-widget-update-requested');
      expect(eventHub.$emit).toHaveBeenCalledWith('StateMachineValueChanged', {
        transition: 'start-auto-merge',
      });

      const params = service.merge.mock.calls[0][0];

      expect(params).toEqual(
        expect.objectContaining({
          sha: '12345678',
          should_remove_source_branch: false,
          auto_merge_strategy: 'merge_when_checks_pass',
        }),
      );
    });

    describe('commit message content', () => {
      describe('with squashing', () => {
        const NEW_SQUASH_MESSAGE = 'updated squash message';

        beforeEach(async () => {
          createComponent({
            mr: { shouldRemoveSourceBranch: false, enableSquashBeforeMerge: true },
          });

          jest.spyOn(service, 'merge').mockResolvedValue(response('merge_when_pipeline_succeeds'));

          await triggerEditCommitInput();
          await findCheckboxElement().vm.$emit('input', true);
        });

        it('sends the user-updated squash message', async () => {
          await triggerEditSquashInput(NEW_SQUASH_MESSAGE);
          await findMergeButton().vm.$emit('click');

          expect(service.merge).toHaveBeenCalledWith(
            expect.objectContaining({
              squash_commit_message: NEW_SQUASH_MESSAGE,
            }),
          );
        });

        it('does not send the squash message if the user has not updated it', async () => {
          await findMergeButton().vm.$emit('click');

          expect(service.merge).toHaveBeenCalledTimes(1);
          expect(service.merge).toHaveBeenCalledWith(
            expect.not.objectContaining({
              squash_commit_message: expect.anything(),
            }),
          );
        });
      });

      describe('without squashing', () => {
        const NEW_COMMIT_MESSAGE = 'updated commit message';

        beforeEach(async () => {
          createComponent({ mr: { shouldRemoveSourceBranch: false } });

          jest.spyOn(service, 'merge').mockResolvedValue(response('merge_when_pipeline_succeeds'));
          await triggerEditCommitInput(); // Note this is intentional: `commit_message` shouldn't send until they actually edit it, even if they check the box
        });

        it('sends the user-updated commit message', async () => {
          await triggerEditMergeInput(NEW_COMMIT_MESSAGE);
          await findMergeButton().vm.$emit('click');

          expect(service.merge).toHaveBeenCalledWith(
            expect.objectContaining({
              commit_message: NEW_COMMIT_MESSAGE,
            }),
          );
        });

        it('does not send the commit message if the user has not updated it', async () => {
          await findMergeButton().vm.$emit('click');

          expect(service.merge).toHaveBeenCalledTimes(1);
          expect(service.merge).toHaveBeenCalledWith(
            expect.not.objectContaining({
              commit_message: expect.anything(),
            }),
          );
        });
      });
    });

    it('should handle merge failed', async () => {
      createComponent({ mr: { availableAutoMergeStrategies: [] } });

      jest.spyOn(eventHub, '$emit').mockImplementation(() => {});
      jest.spyOn(service, 'merge').mockResolvedValue(response('failed'));

      findMergeButton().vm.$emit('click');

      await waitForPromises();

      expect(eventHub.$emit).toHaveBeenCalledWith('failed-to-merge', undefined);

      const params = service.merge.mock.calls[0][0];

      expect(params.should_remove_source_branch).toBe(true);
      expect(params.auto_merge_strategy).toBeUndefined();
    });

    it.each(['failed', 'hook_validation_error', 'sha_mismatch'])(
      'stops loading and refreshes the widget after setting auto-merge returns %s',
      async (status) => {
        // Matches the query response so the autoMergeEnabled watcher can't reset loading.
        createComponent({ mr: { autoMergeEnabled: false } });

        jest.spyOn(eventHub, '$emit').mockImplementation(() => {});
        jest.spyOn(service, 'merge').mockResolvedValue(response(status));

        findMergeButton().vm.$emit('click');
        await nextTick();

        expect(findMergeButton().props('loading')).toBe(true);

        await waitForPromises();

        expect(service.merge.mock.calls[0][0].auto_merge_strategy).toBe(MWCP_MERGE_STRATEGY);
        expect(findMergeButton().props('loading')).toBe(false);
        expect(eventHub.$emit).toHaveBeenCalledWith('mr-widget-check-status');
      },
    );

    it('resets the merge button text after merging immediately fails', async () => {
      createComponent({
        mr: {
          autoMergeEnabled: false,
          isMergeAllowed: true,
          headPipeline: { active: false },
          onlyAllowMergeIfPipelineSucceeds: false,
        },
      });

      jest.spyOn(eventHub, '$emit').mockImplementation(() => {});
      jest.spyOn(service, 'merge').mockResolvedValue(response('failed'));

      wrapper.findComponentByTestId('merge-immediately-button').vm.$emit('action');
      await nextTick();

      expect(findMergeButton().text()).toBe('Merge in progress');

      await waitForPromises();

      expect(service.merge.mock.calls[0][0].auto_merge_strategy).toBeUndefined();
      expect(findMergeButton().text()).not.toBe('Merge in progress');
    });

    it('should handle merge action accepted case', async () => {
      createComponent({ mr: { availableAutoMergeStrategies: [] } });

      jest.spyOn(eventHub, '$emit').mockImplementation(() => {});
      jest.spyOn(service, 'merge').mockResolvedValue(response('success'));
      jest.spyOn(wrapper.vm.mr, 'transitionStateMachine');

      findMergeButton().vm.$emit('click');

      expect(eventHub.$emit).toHaveBeenCalledWith('StateMachineValueChanged', {
        transition: 'start-merge',
      });

      await waitForPromises();

      expect(wrapper.vm.mr.transitionStateMachine).toHaveBeenCalledWith({
        transition: 'start-merge',
      });

      const params = service.merge.mock.calls[0][0];

      expect(params.should_remove_source_branch).toBe(true);
      expect(params.auto_merge_strategy).toBeUndefined();
    });

    it('hides edit commit message', async () => {
      createComponent();

      jest.spyOn(eventHub, '$emit').mockImplementation(() => {});
      jest.spyOn(service, 'merge').mockResolvedValue(response('success'));

      await triggerEditCommitInput();

      expect(wrapper.findByTestId('edit_commit_message').exists()).toBe(true);

      findMergeButton().vm.$emit('click');

      await waitForPromises();

      expect(wrapper.findByTestId('edit_commit_message').exists()).toBe(false);
    });
  });

  describe('Remove source branch checkbox', () => {
    describe('when user can merge but cannot delete branch', () => {
      it('should be disabled in the rendered output', () => {
        createComponent({
          mr: {
            isMergeAllowed: true,
            userPermissions: {
              removeSourceBranch: false,
              canMerge: true,
            },
          },
        });

        expect(findDeleteSourceBranchCheckbox().exists()).toBe(false);
      });
    });

    describe('when user can merge and can delete branch', () => {
      beforeEach(() => {
        createComponent({
          mr: { canRemoveSourceBranch: true, isMergeAllowed: true },
        });
      });

      it('isRemoveSourceBranchButtonDisabled should be false', () => {
        expect(findDeleteSourceBranchCheckbox().props('disabled')).toBe(false);
      });
    });
  });

  describe('render children components', () => {
    describe('squash checkbox', () => {
      describe('when squash before merge is enabled and there is more than 1 commit', () => {
        beforeEach(() => {
          createComponent({
            mr: { commitsCount: 2, enableSquashBeforeMerge: true, isMergeAllowed: true },
          });
        });

        it('should be rendered', () => {
          expect(findCheckboxElement().exists()).toBe(true);
        });
      });

      describe('when squash before merge is disabled', () => {
        beforeEach(() => {
          createComponent({ mr: { commitsCount: 2, enableSquashBeforeMerge: false } });
        });

        it('should not be rendered', () => {
          expect(findCheckboxElement().exists()).toBe(false);
        });
      });

      describe('when there is only 1 commit', () => {
        beforeEach(() => {
          createComponent({ mr: { commitsCount: 1, enableSquashBeforeMerge: true } });
        });

        it('should be rendered', () => {
          expect(findCheckboxElement().exists()).toBe(true);
        });
      });

      describe('squash options', () => {
        describe.each`
          squashState           | state           | prop            | expectation
          ${'squashIsReadonly'} | ${'enabled'}    | ${'isDisabled'} | ${false}
          ${'squashIsSelected'} | ${'selected'}   | ${'value'}      | ${false}
          ${'squashIsSelected'} | ${'unselected'} | ${'value'}      | ${false}
        `('when $squashState is $expectation', ({ squashState, state, prop, expectation }) => {
          beforeEach(() => {
            createComponent({
              mr: { commitsCount: 2, enableSquashBeforeMerge: true, [squashState]: expectation },
            });
          });

          it(`is ${state}`, () => {
            expect(findCheckboxElement().props(prop)).toBe(expectation);
          });
        });

        it('is not rendered for "Do not allow" option', () => {
          createComponent({
            mr: {
              commitsCount: 2,
              enableSquashBeforeMerge: true,
              squashIsReadonly: true,
              squashIsSelected: false,
            },
          });

          expect(findCheckboxElement().exists()).toBe(false);
        });
      });
    });

    describe('commits edit components', () => {
      describe('when fast-forward merge is enabled', () => {
        it('should not be rendered if squash is disabled', () => {
          createComponent({
            mr: {
              ffOnlyEnabled: true,
              squash: false,
              enableSquashBeforeMerge: true,
              commitsCount: 2,
            },
          });

          expect(findCommitEditElements()).toHaveLength(0);
        });

        it('should not be rendered if squash before merge is disabled', () => {
          createComponent({
            mr: {
              ffOnlyEnabled: true,
              squash: true,
              enableSquashBeforeMerge: false,
              commitsCount: 2,
            },
          });

          expect(findCommitEditElements()).toHaveLength(0);
        });

        it('should not be rendered if there is only one commit', () => {
          createComponent({
            mr: {
              ffOnlyEnabled: true,
              squash: true,
              enableSquashBeforeMerge: true,
              commitsCount: 1,
            },
          });

          expect(findCommitEditElements()).toHaveLength(0);
        });

        it('should have one edit component if squash is enabled and there is more than 1 commit', async () => {
          createComponent({
            mr: {
              ffOnlyEnabled: true,
              squashIsSelected: true,
              enableSquashBeforeMerge: true,
              commitsCount: 2,
              mergeRequestsFfOnlyEnabled: true,
            },
          });

          await triggerEditCommitInput();

          expect(findCommitEditElements()).toHaveLength(1);
          expect(findFirstCommitEditLabel()).toBe('Squash commit message');
        });
      });

      describe('when squash is enabled and there is more than 1 commit', () => {
        beforeEach(async () => {
          createComponent({
            mr: {
              commitsCount: 2,
              squashIsSelected: true,
              enableSquashBeforeMerge: true,
            },
          });

          await triggerEditCommitInput();
        });

        it('should have two edit components', () => {
          expect(findCommitEditElements()).toHaveLength(2);
        });
      });

      describe('when squash is enabled', () => {
        beforeEach(async () => {
          createComponent(
            {
              mr: {
                squashIsSelected: true,
                enableSquashBeforeMerge: true,
              },
            },
            true,
          );

          await triggerEditCommitInput();
        });

        it('should have two edit components', () => {
          expect(findCommitEditElements()).toHaveLength(2);
        });
      });

      it('should have correct edit squash commit label', async () => {
        createComponent({
          mr: {
            commitsCount: 2,
            squashIsSelected: true,
            enableSquashBeforeMerge: true,
          },
        });

        await triggerEditCommitInput();

        expect(findFirstCommitEditLabel()).toBe('Squash commit message');
      });
    });

    describe('commits dropdown', () => {
      it('should not be rendered if squash is disabled', () => {
        createComponent();

        expect(findCommitDropdownElement().exists()).toBe(false);
      });

      it('should  be rendered if squash is enabled and there is more than 1 commit', async () => {
        createComponent({
          mr: { enableSquashBeforeMerge: true, squashIsSelected: true, commitsCount: 2 },
        });

        await triggerEditCommitInput();

        expect(findCommitDropdownElement().exists()).toBe(true);
      });
    });

    it('renders a tip including a link to docs on templates', async () => {
      createComponent();

      await triggerEditCommitInput();

      expect(findTipLink().exists()).toBe(true);
    });
  });

  describe('source and target branches diverged', () => {
    describe('when the MR is showing the Merge button', () => {
      it('does not display the diverged commits message if the source branch is not behind the target', () => {
        createComponent({ mr: { divergedCommitsCount: 0 } });

        const textBody = wrapper.text();

        expect(textBody).toEqual(
          expect.not.stringContaining('The source branch is 0 commits behind the target branch'),
        );
        expect(textBody).toEqual(
          expect.not.stringContaining('The source branch is 0 commit behind the target branch'),
        );
        expect(textBody).toEqual(
          expect.not.stringContaining('The source branch is behind the target branch'),
        );
      });

      describe('shows the diverged commits text when the source branch is behind the target', () => {
        describe('when the MR can be merged', () => {
          beforeEach(() => {
            createComponent({
              mr: { divergedCommitsCount: 9001 },
            });
          });

          it('shows the diverged commits text', () => {
            expect(wrapper.text()).toEqual(
              expect.stringContaining('The source branch is 9001 commits behind the target branch'),
            );
          });
        });

        it('links to the comparison of the source and target branches', () => {
          createComponent({
            mr: {
              divergedCommitsCount: 9001,
              divergedCommitsComparePath: '/project/-/compare/feature...main',
              targetBranchPath: '/project/-/commits/main',
            },
          });

          const link = wrapper.findComponent(GlLink);

          expect(link.attributes('href')).toBe('/project/-/compare/feature...main');
          expect(link.text()).toBe('9001 commits behind');
        });

        describe('when there is no compare path', () => {
          beforeEach(() => {
            createComponent({
              mr: {
                divergedCommitsCount: 9001,
                divergedCommitsComparePath: null,
                targetBranchPath: '/project/-/commits/main',
              },
            });
          });

          it('falls back to the target branch commits', () => {
            expect(wrapper.findComponent(GlLink).attributes('href')).toBe(
              '/project/-/commits/main',
            );
          });
        });

        describe('when the MR cannot be merged', () => {
          beforeEach(() => {
            createComponent({
              mr: {
                divergedCommitsCount: 9001,
                userPermissions: { canMerge: false },
                canMerge: false,
              },
            });
          });

          it('shows the diverged commits text', () => {
            expect(wrapper.text()).toEqual(
              expect.stringContaining('The source branch is 9001 commits behind the target branch'),
            );
          });
        });
      });
    });
  });

  describe('Merge button when pipeline has failed', () => {
    beforeEach(() => {
      createComponent({
        mr: { headPipeline: { status: 'FAILED' }, availableAutoMergeStrategies: [], hasCI: true },
      });
    });

    it('should display the correct merge text', () => {
      expect(findMergeButton().text()).toBe('Merge…');
    });

    it('should display confirmation modal after the merge button is clicked', async () => {
      expect(findPipelineFailedConfirmModal().props()).toEqual(
        expect.objectContaining({ visible: false }),
      );

      await findMergeButton().vm.$emit('click');

      expect(findPipelineFailedConfirmModal().props()).toEqual(
        expect.objectContaining({ visible: true }),
      );
    });
  });

  describe('Merge button when merge request has been retargeted', () => {
    beforeEach(() => {
      createComponent({
        mr: { retargeted: true },
      });
    });

    it('should display confirmation modal after the merge button is clicked', async () => {
      expect(findPipelineFailedConfirmModal().props()).toEqual(
        expect.objectContaining({ visible: false }),
      );

      await findMergeButton().vm.$emit('click');

      expect(findPipelineFailedConfirmModal().props()).toEqual(
        expect.objectContaining({ visible: true }),
      );
    });
  });

  describe('updating graphql data triggers commit message update when default changed', () => {
    const UPDATED_MERGE_COMMIT_MESSAGE = 'New merge message from BE';
    const UPDATED_SQUASH_COMMIT_MESSAGE = 'New squash message from BE';
    const USER_COMMIT_MESSAGE = 'Merge message provided manually by user';

    const createDefaultGqlComponent = () =>
      createComponent({ mr: { commitsCount: 2, enableSquashBeforeMerge: true } }, false);

    beforeEach(() => {
      readyToMergeResponseSpy = jest
        .fn()
        .mockResolvedValueOnce(createReadyToMergeResponse({ squash: true, squashOnMerge: true }))
        .mockResolvedValue(
          createReadyToMergeResponse({
            squash: true,
            squashOnMerge: true,
            defaultMergeCommitMessage: UPDATED_MERGE_COMMIT_MESSAGE,
            defaultSquashCommitMessage: UPDATED_SQUASH_COMMIT_MESSAGE,
          }),
        );
    });

    describe.each`
      desc                       | finderFn                   | initialValue           | updatedValue                     | variant
      ${'merge commit message'}  | ${findMergeCommitMessage}  | ${commitMessage}       | ${UPDATED_MERGE_COMMIT_MESSAGE}  | ${1}
      ${'squash commit message'} | ${findSquashCommitMessage} | ${squashCommitMessage} | ${UPDATED_SQUASH_COMMIT_MESSAGE} | ${0}
    `('with $desc', ({ finderFn, initialValue, updatedValue, variant }) => {
      it('should have initial value', async () => {
        createDefaultGqlComponent();

        await waitForPromises();

        await triggerEditCommitInput();

        expect(finderFn()).toBe(initialValue);
      });

      it('should have updated value after graphql refetch', async () => {
        createDefaultGqlComponent();
        await waitForPromises();
        await triggerEditCommitInput();

        triggerApprovalUpdated();
        await waitForPromises();

        expect(finderFn()).toBe(updatedValue);
      });

      it('should not update if user has touched', async () => {
        createDefaultGqlComponent();
        await waitForPromises();
        await triggerEditCommitInput();

        findTextareas().at(variant).vm.$emit('input', USER_COMMIT_MESSAGE);

        triggerApprovalUpdated();
        await waitForPromises();

        expect(finderFn()).toBe(USER_COMMIT_MESSAGE);
      });
    });
  });

  describe('merge details', () => {
    describe('when auto merge is set and some checks have failed', () => {
      beforeEach(() => {
        createComponent({ mr: { state: 'mergeChecksFailed', autoMergeEnabled: true } });
      });

      it('shows auto-merge hint', () => {
        expect(wrapper.text()).toContain('Auto-merge enabled');
      });
    });

    describe('when auto merge is not set', () => {
      beforeEach(() => {
        createComponent({ mr: { autoMergeEnabled: false } });
      });

      it("doesn't show auto-merge hint", () => {
        expect(wrapper.text()).not.toContain('Auto-merge enabled');
      });
    });
  });

  describe('rebase button', () => {
    describe('when rebasing', () => {
      let axiosSpy;

      beforeEach(() => {
        axiosSpy = jest.spyOn(axios, 'post').mockResolvedValue({});

        createComponent(
          {
            mr: {
              divergedCommitsCount: 2,
              targetProjectFullPath: 'namespace/project',
              iid: 123,
              sourceBranch: 'feature-branch',
              state: 'readyToMerge',
              userPermissions: { canMerge: true },
              availableAutoMergeStrategies: [],
              canPushToSourceBranch: true,
            },
          },
          true,
        );
      });

      describe('when clicking rebase button handler', () => {
        beforeEach(async () => {
          wrapper.vm.handleRebaseClick();
          await nextTick();
        });

        it('shows confirmation dialog', () => {
          expect(wrapper.vm.isRebaseModalVisible).toBe(true);
        });
      });

      describe('when confirmed', () => {
        let expectedPath;

        beforeEach(async () => {
          expectedPath = joinPaths('/', 'namespace/project/-/merge_requests/123/rebase');

          wrapper.vm.isRebaseModalVisible = true;
          wrapper.vm.rebaseConfirmed();

          await waitForPromises();
        });

        it('calls rebase endpoint', () => {
          expect(axiosSpy).toHaveBeenCalledWith(expectedPath);
          expect(wrapper.vm.isRebaseInProgress).toBe(false);
        });
      });

      it('has correct computed properties for showing rebase button', () => {
        expect(wrapper.vm.sourceHasDivergedFromTarget).toBe(true);
        expect(wrapper.vm.mr.canPushToSourceBranch).toBe(true);
        expect(wrapper.vm.canRebase).toBe(true);
      });
    });

    describe('when the rebase request is rejected', () => {
      let axiosMock;

      const findRebaseButton = () => wrapper.findComponent('[data-testid="rebase-button"]');

      const rebaseWithResponse = async (body) => {
        axiosMock
          .onPost('/namespace/project/-/merge_requests/123/rebase')
          .reply(HTTP_STATUS_FORBIDDEN, body);

        createComponent(
          {
            mr: {
              divergedCommitsCount: 2,
              targetProjectFullPath: 'namespace/project',
              iid: 123,
              sourceBranch: 'feature-branch',
              state: 'readyToMerge',
              userPermissions: { canMerge: true },
              availableAutoMergeStrategies: [],
              canPushToSourceBranch: true,
            },
          },
          true,
        );

        findRebaseButton().vm.$emit('click');
        await nextTick();

        wrapper.findComponent(RebaseConfirmationDialog).vm.$emit('rebase-confirmed');
        await waitForPromises();
      };

      beforeEach(() => {
        axiosMock = new MockAdapter(axios);
      });

      afterEach(() => {
        axiosMock.restore();
      });

      it('alerts the reason the backend sent', async () => {
        await rebaseWithResponse({ merge_error: 'Source branch is protected from force push' });

        expect(createAlert).toHaveBeenCalledWith({
          message: 'Failed to rebase: Source branch is protected from force push.',
          variant: 'danger',
        });
      });

      describe('when the backend sent no reason', () => {
        beforeEach(async () => {
          await rebaseWithResponse({});
        });

        it('alerts a generic message', () => {
          expect(createAlert).toHaveBeenCalledWith({
            message: 'Failed to rebase. Please try again.',
            variant: 'danger',
          });
        });
      });

      it('stops the rebase button from loading', async () => {
        await rebaseWithResponse({ merge_error: 'Cannot push to source branch' });

        expect(findRebaseButton().props('loading')).toBe(false);
      });
    });

    describe('rebase button permissions', () => {
      const findRebaseButton = () => wrapper.find('[data-testid="rebase-button"]');

      describe('when source branch has diverged from target', () => {
        describe('when user can push to source branch', () => {
          beforeEach(() => {
            createComponent({
              mr: {
                divergedCommitsCount: 5,
                canPushToSourceBranch: true,
              },
            });
          });

          it('shows rebase button', () => {
            expect(findRebaseButton().exists()).toBe(true);
          });
        });

        describe('when user cannot push to source branch', () => {
          beforeEach(() => {
            createComponent({
              mr: {
                divergedCommitsCount: 5,
                canPushToSourceBranch: false,
              },
            });
          });

          it('hides rebase button', () => {
            expect(findRebaseButton().exists()).toBe(false);
          });
        });
      });

      describe('when source branch is up to date with target', () => {
        it('hides rebase button even if user can push to source branch', () => {
          createComponent({
            mr: {
              divergedCommitsCount: 0,
              canPushToSourceBranch: true,
            },
          });

          expect(findRebaseButton().exists()).toBe(false);
        });
      });

      describe('rebase button text when source branch has diverged', () => {
        describe('when showAutomaticRebaseInfo is true', () => {
          beforeEach(() => {
            createComponent({
              mr: {
                divergedCommitsCount: 5,
                canPushToSourceBranch: true,
                showAutomaticRebaseInfo: true,
              },
            });
          });

          it('shows "Rebase with pipeline"', () => {
            expect(findRebaseButton().text()).toBe('Rebase with pipeline');
          });
        });

        describe('when showAutomaticRebaseInfo is false', () => {
          beforeEach(() => {
            createComponent({
              mr: {
                divergedCommitsCount: 5,
                canPushToSourceBranch: true,
                showAutomaticRebaseInfo: false,
              },
            });
          });

          it('shows "Rebase source branch"', () => {
            expect(findRebaseButton().text()).toBe('Rebase source branch');
          });
        });
      });
    });

    describe('automatic rebase info message', () => {
      const findAutomaticRebaseInfo = () => wrapper.findByTestId('automatic-rebase-info');

      describe('when showAutomaticRebaseInfo is true', () => {
        beforeEach(() => {
          createComponent({
            mr: {
              showAutomaticRebaseInfo: true,
            },
          });
        });

        it('shows rebased without pipeline message', () => {
          expect(findAutomaticRebaseInfo().exists()).toBe(true);
          expect(findAutomaticRebaseInfo().text()).toBe(
            'Source branch will be rebased without pipeline.',
          );
        });
      });

      describe('when showAutomaticRebaseInfo is false', () => {
        beforeEach(() => {
          createComponent({
            mr: {
              showAutomaticRebaseInfo: false,
            },
          });
        });

        it('does not show rebased without pipeline message', () => {
          expect(findAutomaticRebaseInfo().exists()).toBe(false);
        });
      });
    });
  });

  describe('commit message', () => {
    it('updates commit message from subscription', async () => {
      createComponent({ mr: { id: 1 } });

      await waitForPromises();

      await wrapper.findComponentByTestId('widget_edit_commit_message').vm.$emit('input', true);

      expect(wrapper.findComponentByTestId('merge-commit-message').props('value')).not.toEqual(
        'Updated commit message',
      );

      mockedSubscription.next({
        data: {
          mergeRequestMergeStatusUpdated: {
            ...readyToMergeResponse.data.project.mergeRequest,
            defaultMergeCommitMessage: 'Updated commit message',
          },
        },
      });

      await waitForPromises();

      expect(wrapper.findComponentByTestId('merge-commit-message').props('value')).toEqual(
        'Updated commit message',
      );
    });

    it('does not update commit message from subscription if commit message has been manually changed', async () => {
      createComponent({ mr: { id: 1 } });

      await waitForPromises();

      await wrapper.findComponentByTestId('widget_edit_commit_message').vm.$emit('input', true);

      await wrapper
        .findComponentByTestId('merge-commit-message')
        .vm.$emit('input', 'Manually updated commit message');

      mockedSubscription.next({
        data: {
          mergeRequestMergeStatusUpdated: {
            ...readyToMergeResponse.data.project.mergeRequest,
            defaultMergeCommitMessage: 'Updated commit message',
          },
        },
      });

      await waitForPromises();

      expect(wrapper.findComponentByTestId('merge-commit-message').props('value')).toEqual(
        'Manually updated commit message',
      );
    });
  });
});
