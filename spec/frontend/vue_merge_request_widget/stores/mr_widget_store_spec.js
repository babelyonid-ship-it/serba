import getStateQueryResponse from 'test_fixtures/graphql/merge_requests/get_state.query.graphql.json';
import MergeRequestStore from '~/vue_merge_request_widget/stores/mr_widget_store';
import { STATE_MACHINE } from '~/vue_merge_request_widget/constants';
import { stateKey } from '~/vue_merge_request_widget/stores/state_maps';
import mockData, { mockPipelineSubscription } from '../mock_data';

describe('MergeRequestStore', () => {
  let store;

  beforeEach(() => {
    store = new MergeRequestStore(mockData);
  });

  it('should initialize ona attributes', () => {
    expect(store).toMatchObject({
      gitpodEnabled: mockData.gitpod_enabled,
      showGitpodButton: mockData.show_gitpod_button,
      gitpodUrl: mockData.gitpod_url,
    });
  });

  describe('setData', () => {
    it('should update cached sha after rebasing', () => {
      store.setData({ ...mockData, diff_head_sha: 'abc123' }, true);

      expect(store.sha).toBe('abc123');
    });

    describe('isPipelinePassing', () => {
      describe('when the CI status is `success`', () => {
        beforeEach(() => {
          store.setData({ ...mockData, ci_status: 'success' });
        });

        it('is true', () => {
          expect(store.isPipelinePassing).toBe(true);
        });
      });

      describe('when the CI status is `success-with-warnings`', () => {
        beforeEach(() => {
          store.setData({ ...mockData, ci_status: 'success-with-warnings' });
        });

        it('is true', () => {
          expect(store.isPipelinePassing).toBe(true);
        });
      });

      describe('when the CI status is `failed`', () => {
        beforeEach(() => {
          store.setData({ ...mockData, ci_status: 'failed' });
        });

        it('is false', () => {
          expect(store.isPipelinePassing).toBe(false);
        });
      });

      describe('when the CI status is anything except `success`', () => {
        beforeEach(() => {
          store.setData({ ...mockData, ci_status: 'foobarbaz' });
        });

        it('is false', () => {
          expect(store.isPipelinePassing).toBe(false);
        });
      });
    });

    describe('isPipelineBlocked', () => {
      const pipelineWaitingForManualAction = {
        details: {
          status: {
            group: 'manual',
          },
        },
      };

      describe('when the pipeline status is missing', () => {
        beforeEach(() => {
          store.setData({ ...mockData, pipeline: undefined });
        });

        it('should be `false`', () => {
          expect(store.isPipelineBlocked).toBe(false);
        });
      });

      describe('when the pipeline is waiting for manual action', () => {
        beforeEach(() => {
          store.setData({ ...mockData, pipeline: pipelineWaitingForManualAction });
        });

        it('should be `false`', () => {
          expect(store.isPipelineBlocked).toBe(false);
        });
      });

      describe('when the pipeline is waiting for manual action and the pipeline must succeed', () => {
        beforeEach(() => {
          store.setData({
            ...mockData,
            pipeline: pipelineWaitingForManualAction,
            only_allow_merge_if_pipeline_succeeds: true,
          });
        });

        it('should be `true`', () => {
          expect(store.isPipelineBlocked).toBe(true);
        });
      });
    });

    describe('isNothingToMergeState', () => {
      describe('when nothingToMerge', () => {
        beforeEach(() => {
          store.state = stateKey.nothingToMerge;
        });

        it('returns true', () => {
          expect(store.isNothingToMergeState).toBe(true);
        });
      });

      describe('when not nothingToMerge', () => {
        beforeEach(() => {
          store.state = 'state';
        });

        it('returns false', () => {
          expect(store.isNothingToMergeState).toBe(false);
        });
      });
    });
  });

  describe('setPaths', () => {
    it('should set sourceProjectDefaultUrl', () => {
      store.setPaths({ ...mockData });

      expect(store.sourceProjectDefaultUrl).toBe('/gitlab-org/html5-boilerplate.git');
    });

    describe.each([true, false])('when the flag is %s', (flag) => {
      beforeEach(() => {
        window.gon.features = { mergeRequestReportsWidgetGroup: flag };
        store.setPaths({ ...mockData, reportsTabPath: '/reports' });
        store.setData({ ...mockData });
      });

      it('keeps reportsTabPath if later widget data does not include it', () => {
        expect(store.reportsTabPath).toBe('/reports');
      });
    });
  });

  describe('preventMerge', () => {
    describe('when approvals are not available', () => {
      beforeEach(() => {
        store.hasApprovalsAvailable = false;
      });

      it('is false', () => {
        expect(store.preventMerge).toBe(false);
      });
    });

    describe('when approvals are available', () => {
      beforeEach(() => {
        store.hasApprovalsAvailable = true;
      });

      describe('when MR is not approved', () => {
        beforeEach(() => {
          store.setApprovals({ approved: false });
        });

        it('is true', () => {
          expect(store.preventMerge).toBe(true);
        });
      });

      describe('when MR is approved', () => {
        beforeEach(() => {
          store.setApprovals({ approved: true });
        });

        it('is false', () => {
          expect(store.preventMerge).toBe(false);
        });
      });
    });

    describe('setRemoveSourceBranch', () => {
      it('updates removeSourceBranch', () => {
        store.setRemoveSourceBranch(true);
        expect(store.shouldRemoveSourceBranch).toBe(true);

        store.setRemoveSourceBranch(false);
        expect(store.shouldRemoveSourceBranch).toBe(false);
      });
    });
  });

  describe('isMergeAllowed', () => {
    it('reads the mergeability checks from a push', () => {
      store.setGraphqlSubscriptionData({
        ...getStateQueryResponse.data.project.mergeRequest,
        mergeabilityChecks: [{ identifier: 'DRAFT_STATUS', status: 'SUCCESS' }],
      });

      expect(store.isMergeAllowed).toBe(true);
    });

    it.each`
      mergeabilityChecks                                      | expected
      ${null}                                                 | ${false}
      ${[{ identifier: 'CI_MUST_PASS', status: 'CHECKING' }]} | ${false}
      ${[{ identifier: 'DRAFT_STATUS', status: 'FAILED' }]}   | ${false}
      ${[{ identifier: 'DRAFT_STATUS', status: 'SUCCESS' }]}  | ${true}
    `('is $expected for the checks $mergeabilityChecks', ({ mergeabilityChecks, expected }) => {
      store.setMergeabilityChecks(mergeabilityChecks);

      expect(store.isMergeAllowed).toBe(expected);
    });
  });

  describe('formatUserObject', () => {
    describe('when there is no user', () => {
      let result;

      beforeEach(() => {
        result = MergeRequestStore.formatUserObject(null);
      });

      it('returns an empty object', () => {
        expect(result).toEqual({});
      });
    });

    it('maps the user `path` to `webPath`', () => {
      expect(
        MergeRequestStore.formatUserObject({
          name: 'Administrator',
          username: 'root',
          path: '/root',
          avatar_url: 'avatar.png',
        }),
      ).toEqual({
        name: 'Administrator',
        username: 'root',
        webPath: '/root',
        avatarUrl: 'avatar.png',
      });
    });
  });

  describe('buildMetrics', () => {
    describe('when metrics is undefined', () => {
      let result;

      beforeEach(() => {
        result = MergeRequestStore.buildMetrics(undefined);
      });

      it('returns empty object', () => {
        expect(result).toEqual({});
      });
    });

    describe('when closed_at and merged_at are null', () => {
      let result;

      beforeEach(() => {
        result = MergeRequestStore.buildMetrics({ closed_at: null, merged_at: null });
      });

      it('does not format dates', () => {
        expect(result.closedAt).toBeNull();
        expect(result.mergedAt).toBeNull();
      });
    });

    describe('when closed_at is provided', () => {
      let result;

      beforeEach(() => {
        result = MergeRequestStore.buildMetrics({
          closed_at: '2020-01-01T00:00:00.000Z',
          merged_at: null,
        });
      });

      it('formats closedAt', () => {
        expect(result.closedAt).not.toBeNull();
        expect(result.mergedAt).toBeNull();
      });
    });

    describe('when merged_at is provided', () => {
      let result;

      beforeEach(() => {
        result = MergeRequestStore.buildMetrics({
          closed_at: null,
          merged_at: '2020-01-01T00:00:00.000Z',
        });
      });

      it('formats mergedAt', () => {
        expect(result.closedAt).toBeNull();
        expect(result.mergedAt).not.toBeNull();
      });
    });
  });

  describe('setGraphqlData', () => {
    const { project } = getStateQueryResponse.data;
    const setGraphqlState = (state) =>
      store.setGraphqlData({ ...project, mergeRequest: { ...project.mergeRequest, state } });

    beforeEach(() => {
      store.setData({ ...mockData, state: 'opened', merge_ongoing: false });
      store.state = stateKey.pipelineFailed;
    });

    describe.each(['locked', 'merged'])('when GraphQL reports %s', (state) => {
      beforeEach(() => {
        setGraphqlState(state);
      });

      it('shows the merging state', () => {
        expect(store.state).toBe(stateKey.merging);
      });
    });

    describe('when GraphQL still reports opened', () => {
      beforeEach(() => {
        store.transitionStateMachine({ transition: STATE_MACHINE.transitions.MERGE });

        setGraphqlState('opened');
      });

      it('stays in the merging machine state', () => {
        expect(store.machineValue).toBe(STATE_MACHINE.states.MERGING);
      });
    });

    describe('when REST reports no merge ongoing', () => {
      beforeEach(() => {
        store.transitionStateMachine({ transition: STATE_MACHINE.transitions.MERGE });

        store.setData({ ...mockData, state: 'opened', merge_ongoing: false });
      });

      it('leaves the merging machine state', () => {
        expect(store.machineValue).toBe(STATE_MACHINE.states.IDLE);
      });
    });

    describe('when GraphQL reports closed', () => {
      beforeEach(() => {
        setGraphqlState('closed');
      });

      it('keeps the current state', () => {
        expect(store.state).toBe(stateKey.pipelineFailed);
      });
    });
  });

  describe('setGraphqlSubscriptionData', () => {
    const { project } = getStateQueryResponse.data;

    it('updates the fields the polled query writes', () => {
      store.setGraphqlData(project);

      store.setGraphqlSubscriptionData({
        ...project.mergeRequest,
        project,
        state: 'closed',
        draft: true,
        mergeError: 'Merge failed',
      });

      expect(store.mergeRequestState).toBe('closed');
      expect(store.draft).toBe(true);
      expect(store.mergeError).toBe('Merge failed');
    });
  });

  describe('setPipelineStatusData', () => {
    it('sets ciStatus field', () => {
      expect(store.ciStatus).toBe('success');

      store.setPipelineStatusData(mockPipelineSubscription);

      expect(store.ciStatus).toBe('running');
    });

    it('sets isPipelineActive field', () => {
      expect(store.isPipelineActive).toBe(false);

      store.setPipelineStatusData(mockPipelineSubscription);

      expect(store.isPipelineActive).toBe(true);
    });

    it('sets isPipelineBlocked field', () => {
      store.onlyAllowMergeIfPipelineSucceeds = true;

      expect(store.isPipelineBlocked).toBe(false);

      store.setPipelineStatusData({ ...mockPipelineSubscription, status: 'MANUAL' });

      expect(store.isPipelineBlocked).toBe(true);
    });

    it('sets isPipelineFailed field', () => {
      expect(store.isPipelineFailed).toBe(false);

      store.setPipelineStatusData({ ...mockPipelineSubscription, status: 'FAILED' });

      expect(store.isPipelineFailed).toBe(true);
    });

    it('sets isPipelinePassing field', () => {
      expect(store.isPipelinePassing).toBe(true);

      store.setPipelineStatusData(mockPipelineSubscription);

      expect(store.isPipelinePassing).toBe(false);
    });

    it('sets pipelineDetailedStatus field', () => {
      store.setPipelineStatusData(mockPipelineSubscription);

      expect(store.pipelineDetailedStatus).toMatchObject({
        icon: 'status_running',
        id: 'running-1027-1027',
        label: 'running',
        name: 'RUNNING',
        text: 'Running',
        tooltip: 'running',
        details_path: '/root/ci-project/-/pipelines/1027',
      });
    });

    describe('stage updates', () => {
      it('does not modify stages that are not in the subscription data', () => {
        expect(store.pipeline.details.stages[0].status).toMatchObject({
          text: 'failed',
          label: 'failed',
        });

        // current mock data does not contain a stage with ID matching
        // the current store data
        store.setPipelineStatusData(mockPipelineSubscription);

        expect(store.pipeline.details.stages[0].status).toMatchObject({
          text: 'failed',
          label: 'failed',
        });
      });

      it('updates stage status while preserving existing stage properties', () => {
        // update current store pipeline to have IDs that match
        // subscription returned data
        store.pipeline = {
          details: {
            status: {},
            stages: [
              {
                name: 'build',
                id: 1296,
                title: 'build: failed',
                status: {
                  icon: 'status_failed',
                  favicon: 'favicon_status_failed',
                  text: 'failed',
                  label: 'failed',
                  group: 'failed',
                  has_details: true,
                  details_path: '/root/ci-project/-/pipelines/1027#build',
                },
                path: '/root/ci-project/-/pipelines/1027#build',
                dropdown_path: '/root/ci-project/-/pipelines/1027/stage.json?stage=build',
              },
              {
                name: 'test',
                id: 1297,
                title: 'test: pending',
                status: {
                  icon: 'status_pending',
                  favicon: 'favicon_status_pending',
                  text: 'Pending',
                  label: 'pending',
                  group: 'pending',
                  has_details: true,
                  details_path: '/root/ci-project/-/pipelines/1027#test',
                },
                path: '/root/ci-project/-/pipelines/1027#test',
                dropdown_path: '/root/ci-project/-/pipelines/1027/stage.json?stage=test',
              },
            ],
          },
        };

        store.setPipelineStatusData(mockPipelineSubscription);

        const [buildStage, testStage] = store.pipeline.details.stages;

        // status updated from subscription
        expect(buildStage.status.icon).toBe('status_success');
        expect(buildStage.status.text).toBe('Passed');
        expect(buildStage.status.group).toBe('success');
        expect(buildStage.status.details_path).toBe('/root/ci-project/-/pipelines/1027#build');

        // existing properties preserved
        expect(buildStage.name).toBe('build');
        expect(buildStage.dropdown_path).toBe(
          '/root/ci-project/-/pipelines/1027/stage.json?stage=build',
        );
        expect(buildStage.path).toBe('/root/ci-project/-/pipelines/1027#build');
        expect(buildStage.status.has_details).toBe(true);

        // second stage also updated
        expect(testStage.status.icon).toBe('status_running');
        expect(testStage.status.text).toBe('Running');
        expect(testStage.dropdown_path).toBe(
          '/root/ci-project/-/pipelines/1027/stage.json?stage=test',
        );
      });
    });

    describe('when isPostMerge is true', () => {
      it('updates mergePipeline instead of pipeline', () => {
        const originalPipeline = { ...store.pipeline };

        expect(store.mergePipeline).toEqual({});

        store.setPipelineStatusData(mockPipelineSubscription, true);

        expect(store.mergePipeline.details.status.name).toBe('RUNNING');
        expect(store.pipeline).toEqual(originalPipeline);
      });
    });

    it('preserves existing pipeline details properties', () => {
      expect(store.pipeline.details.status.text).toBe('passed');
      expect(store.pipeline.details.artifacts[0]).toEqual({
        job_name: 'generate-artifact',
        job_path: 'bar',
        name: 'generate-artifact',
        path: 'bar',
      });

      store.setPipelineStatusData(mockPipelineSubscription);

      expect(store.pipeline.details.status.text).toBe('Running');
      expect(store.pipeline.details.artifacts[0]).toEqual({
        job_name: 'generate-artifact',
        job_path: 'bar',
        name: 'generate-artifact',
        path: 'bar',
      });
    });
  });

  describe('translateStateToMachine', () => {
    const { transitions } = STATE_MACHINE;

    const openMergeableGraphqlData = {
      archived: false,
      onlyAllowMergeIfPipelineSucceeds: false,
      mergeRequest: {
        id: 'gid://gitlab/MergeRequest/132',
        state: 'opened',
        detailedMergeStatus: 'MERGEABLE',
        commitCount: 1,
        draft: false,
        mergeError: null,
        autoMergeEnabled: false,
        userPermissions: { canMerge: true },
      },
    };

    const createStore = () => new MergeRequestStore({ ...mockData, state: 'opened' });

    describe('when a merge is in progress', () => {
      beforeEach(() => {
        store = createStore();
        store.transitionStateMachine({ transition: transitions.MERGE });
      });

      describe('when a refresh still reports the merge request open', () => {
        beforeEach(() => {
          store.setGraphqlData(openMergeableGraphqlData);
        });

        it('stays MERGING', () => {
          expect(store.machineValue).toBe('MERGING');
        });
      });

      describe('when a refresh reports the merge request merged', () => {
        beforeEach(() => {
          store.setGraphqlData({
            ...openMergeableGraphqlData,
            mergeRequest: {
              ...openMergeableGraphqlData.mergeRequest,
              state: 'merged',
              detailedMergeStatus: 'NOT_OPEN',
              userPermissions: { canMerge: false },
            },
          });
        });

        it('stays MERGING because only the REST refresh provides the merge metrics', () => {
          expect(store.machineValue).toBe('MERGING');
        });
      });

      describe('when a refresh reports the merge request closed', () => {
        beforeEach(() => {
          store.setGraphqlData({
            ...openMergeableGraphqlData,
            mergeRequest: {
              ...openMergeableGraphqlData.mergeRequest,
              state: 'closed',
              detailedMergeStatus: 'NOT_OPEN',
              userPermissions: { canMerge: false },
            },
          });
        });

        it('stays MERGING because only the REST refresh provides the closed merge metrics', () => {
          expect(store.machineValue).toBe('MERGING');
        });
      });

      it('reaches MERGED from the REST refresh with merge metrics', () => {
        store.setData({
          ...mockData,
          state: 'merged',
          metrics: { merged_by: { username: 'root', name: 'Root' } },
        });

        expect(store.metrics.mergedBy.username).toBe('root');
        expect(store.machineValue).toBe('MERGED');
      });

      describe('when the REST refresh reports the merge request closed', () => {
        beforeEach(() => {
          store.setData({ ...mockData, state: 'closed', metrics: {} });
        });

        it('leaves MERGING', () => {
          expect(store.machineValue).toBe('IDLE');
        });
      });
    });

    describe('when auto-merge is in progress', () => {
      beforeEach(() => {
        store = createStore();
        store.transitionStateMachine({ transition: transitions.AUTO_MERGE });
      });

      describe('when a refresh still reports the merge request open', () => {
        beforeEach(() => {
          store.setGraphqlData(openMergeableGraphqlData);
        });

        it('returns to IDLE', () => {
          expect(store.machineValue).toBe('IDLE');
        });
      });

      describe('when Merge is clicked after the refresh', () => {
        beforeEach(() => {
          store.setGraphqlData(openMergeableGraphqlData);
          store.transitionStateMachine({ transition: transitions.MERGE });
        });

        it('reaches MERGING', () => {
          expect(store.machineValue).toBe('MERGING');
        });
      });
    });

    describe('when the machine is idle', () => {
      beforeEach(() => {
        store = createStore();
      });

      it('stays IDLE for states without a mapped transition', () => {
        store.setGraphqlData(openMergeableGraphqlData);

        expect(store.machineValue).toBe('IDLE');
      });
    });
  });
});
