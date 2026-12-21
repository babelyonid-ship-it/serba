import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { cloneDeep } from 'lodash-es';
import { createMockSubscription } from 'mock-apollo-client';
import { shallowMount } from '@vue/test-utils';
import pipelineResponse from 'test_fixtures/graphql/merge_requests/widget/mr_widget_pipeline.query.graphql.json';
import retargetedResponse from 'test_fixtures/graphql/merge_requests/widget/mr_widget_pipeline_retargeted.query.graphql.json';
import postMergeResponse from 'test_fixtures/graphql/merge_requests/widget/mr_widget_pipeline_post_merge.query.graphql.json';
import missingResponse from 'test_fixtures/graphql/merge_requests/widget/mr_widget_pipeline_missing.query.graphql.json';
import noCiResponse from 'test_fixtures/graphql/merge_requests/widget/mr_widget_pipeline_no_ci.query.graphql.json';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import { TYPENAME_CI_PIPELINE } from '~/graphql_shared/constants';
import { convertToGraphQLId, getIdFromGraphQLId } from '~/graphql_shared/utils';
import MrWidgetPipelineGraphql from '~/vue_merge_request_widget/components/pipeline/mr_widget_pipeline_graphql.vue';
import MrWidgetPipelineRow from '~/vue_merge_request_widget/components/pipeline/mr_widget_pipeline_row.vue';
import { EVENT_PIPELINE_STATUS_UPDATED } from '~/vue_merge_request_widget/constants';
import eventHub from '~/vue_merge_request_widget/event_hub';
import createMergeRequestPipelineMutation from '~/vue_merge_request_widget/queries/create_merge_request_pipeline.mutation.graphql';
import mrWidgetPipelineQuery from '~/vue_merge_request_widget/queries/mr_widget_pipeline.query.graphql';
import mrWidgetPipelineStatusUpdated from '~/vue_merge_request_widget/subscriptions/mr_widget_pipeline_status_updated.subscription.graphql';
import mrPipelineCreationRequestUpdated from '~/vue_merge_request_widget/subscriptions/mr_pipeline_creation_request_updated.subscription.graphql';
import mrHeadPipelineUpdated from '~/vue_merge_request_widget/subscriptions/mr_head_pipeline_updated.subscription.graphql';

Vue.use(VueApollo);
jest.mock('~/alert');
jest.mock('~/vue_shared/plugins/global_toast');

const { mergeRequest } = pipelineResponse.data.project;
const { headPipeline } = mergeRequest;
const pipelineDbId = getIdFromGraphQLId(headPipeline.id);
const newerPipelineId = convertToGraphQLId(TYPENAME_CI_PIPELINE, pipelineDbId + 1000);
// Older than the shown pipeline, and above 0, so only the age check rejects it.
const olderPipelineId = convertToGraphQLId(TYPENAME_CI_PIPELINE, pipelineDbId - 1);

// The `ciPipelineStatusUpdated` payload for the fixture pipeline after it passed.
const successStatus = (subjectId) => ({
  __typename: 'DetailedStatus',
  id: `success-${subjectId}-${subjectId}`,
  name: 'SUCCESS',
  favicon: '/favicon_status_success.png',
  group: 'success',
  label: 'passed',
  tooltip: 'passed',
  icon: 'status_success',
  text: 'Passed',
  detailsPath: headPipeline.path,
});
const finishedAt = '2026-12-16T10:00:00Z';
const statusUpdatedPayload = {
  data: {
    ciPipelineStatusUpdated: {
      __typename: 'Pipeline',
      id: headPipeline.id,
      path: headPipeline.path,
      active: false,
      status: 'SUCCESS',
      finishedAt,
      coverage: 91.5,
      downstream: headPipeline.downstream,
      detailedStatus: successStatus(pipelineDbId),
      stages: {
        __typename: 'CiStageConnection',
        nodes: headPipeline.stages.nodes.map((stage) => ({
          __typename: 'CiStage',
          id: stage.id,
          name: stage.name,
          status: 'success',
          detailedStatus: successStatus(getIdFromGraphQLId(stage.id)),
        })),
      },
    },
  },
};

const creationPayload = (requests) => ({
  data: {
    ciPipelineCreationRequestsUpdated: {
      __typename: 'MergeRequest',
      id: mergeRequest.id,
      pipelineCreationRequests: requests.map((request, index) => ({
        __typename: 'CiPipelineCreationRequest',
        id: `${index}`,
        pipelineId: null,
        ...request,
      })),
    },
  },
});

const headPipelinePayload = (
  id,
  { commitCount = mergeRequest.commitCount, hasCi = mergeRequest.hasCi } = {},
) => ({
  data: {
    mergeRequestMergeStatusUpdated: {
      __typename: 'MergeRequest',
      id: mergeRequest.id,
      commitCount,
      hasCi,
      headPipeline: id ? { __typename: 'Pipeline', id } : null,
    },
  },
});

const noCiResponseWith = ({ project, ...fields }) => {
  const response = cloneDeep(noCiResponse);
  const { mergeRequest: mr } = response.data.project;
  Object.assign(mr, fields);
  Object.assign(mr.project, project);
  return response;
};

describe('MrWidgetPipelineGraphql', () => {
  let wrapper;
  let mockApollo;
  let pipelineHandler;
  let subscriptions;
  let createPipelineHandler;

  const defaultProps = {
    targetProjectFullPath: headPipeline.project.fullPath,
    iid: '1',
  };

  const createComponent = ({ props = {}, response = pipelineResponse } = {}) => {
    pipelineHandler = jest.fn().mockResolvedValue(response);
    createPipelineHandler = jest
      .fn()
      .mockResolvedValue({ data: { mergeRequestPipelineCreate: { errors: [] } } });
    mockApollo = createControlledMockApollo([
      [mrWidgetPipelineQuery, pipelineHandler],
      [createMergeRequestPipelineMutation, createPipelineHandler],
    ]);

    subscriptions = {};
    [
      ['status', mrWidgetPipelineStatusUpdated],
      ['creation', mrPipelineCreationRequestUpdated],
      ['headPipeline', mrHeadPipelineUpdated],
    ].forEach(([key, document]) => {
      mockApollo.client.setRequestHandler(document, () => {
        subscriptions[key] = createMockSubscription();
        return subscriptions[key];
      });
    });

    wrapper = shallowMount(MrWidgetPipelineGraphql, {
      propsData: { ...defaultProps, ...props },
      apolloProvider: mockApollo.apolloProvider,
    });
  };

  const findRow = () => wrapper.findComponent(MrWidgetPipelineRow);

  const loadPipeline = async (options) => {
    createComponent(options);
    await mockApollo.resolveAll();
  };

  describe('while the query loads', () => {
    it('shows the loading state', async () => {
      createComponent();
      await nextTick();

      expect(findRow().props()).toMatchObject({ loading: true, pipeline: null });
    });
  });

  describe('with a head pipeline', () => {
    beforeEach(async () => {
      await loadPipeline();
    });

    it('asks for the pre-merge pipeline of the merge request', () => {
      expect(pipelineHandler).toHaveBeenCalledWith({
        fullPath: defaultProps.targetProjectFullPath,
        iid: '1',
        isPostMerge: false,
      });
    });

    it('passes the head pipeline to the row', () => {
      expect(findRow().props()).toMatchObject({
        pipeline: expect.objectContaining({ id: headPipeline.id }),
        loading: false,
        hasError: false,
        retargeted: false,
        showRetargetedMessage: false,
        showCreatingMessage: false,
      });
    });

    it('passes the source branch and lets the row link it', () => {
      expect(findRow().props()).toMatchObject({
        sourceBranch: mergeRequest.sourceBranch,
        linkBranch: true,
      });
    });
  });

  describe('when the source branch was deleted', () => {
    beforeEach(async () => {
      const response = cloneDeep(pipelineResponse);
      response.data.project.mergeRequest.sourceBranchExists = false;

      await loadPipeline({ response });
    });

    it('does not link the branch', () => {
      expect(findRow().props('linkBranch')).toBe(false);
    });
  });

  describe('when the query fails', () => {
    beforeEach(async () => {
      createComponent();
      mockApollo.rejectQuery(mrWidgetPipelineQuery, new Error('boom'));
      await waitForPromises();
    });

    it('shows the error state', () => {
      expect(findRow().props('hasError')).toBe(true);
    });
  });

  describe('when the pipeline status changes', () => {
    let statusListener;

    beforeEach(async () => {
      statusListener = jest.fn();
      eventHub.$on(EVENT_PIPELINE_STATUS_UPDATED, statusListener);

      await loadPipeline();

      subscriptions.status.next(statusUpdatedPayload);
      await waitForPromises();
    });

    afterEach(() => {
      eventHub.$off(EVENT_PIPELINE_STATUS_UPDATED, statusListener);
    });

    it('merges the new status into the cached pipeline without a refetch', () => {
      const pipeline = findRow().props('pipeline');

      expect(pipelineHandler).toHaveBeenCalledTimes(1);
      expect(pipeline.detailedStatus.label).toBe('passed');
      expect(
        pipeline.stages.nodes.map(({ name, detailedStatus }) => [name, detailedStatus.label]),
      ).toEqual(headPipeline.stages.nodes.map(({ name }) => [name, 'passed']));
    });

    it('shows the finished time and the coverage of the finished pipeline', () => {
      expect(findRow().props('pipeline')).toMatchObject({ finishedAt, coverage: 91.5 });
    });

    it('keeps the fields that the subscription does not send', () => {
      const pipeline = findRow().props('pipeline');

      expect(pipeline.ref).toBe(headPipeline.ref);
      expect(pipeline.commit).toEqual(headPipeline.commit);
    });

    it('emits the update for the other readers of the store', () => {
      expect(statusListener).toHaveBeenCalledWith({
        pipeline: statusUpdatedPayload.data.ciPipelineStatusUpdated,
        isPostMerge: false,
      });
    });
  });

  describe('when the head pipeline changes', () => {
    beforeEach(async () => {
      await loadPipeline();
    });

    it('refetches the pipeline', async () => {
      subscriptions.headPipeline.next(headPipelinePayload(newerPipelineId));
      await mockApollo.resolveAll();

      expect(pipelineHandler).toHaveBeenCalledTimes(2);
    });

    describe('when the head pipeline is the same', () => {
      it('does not refetch', async () => {
        subscriptions.headPipeline.next(headPipelinePayload(headPipeline.id));
        await waitForPromises();

        expect(pipelineHandler).toHaveBeenCalledTimes(1);
      });
    });

    describe('when a push leaves no head pipeline', () => {
      it('refetches and stops showing the old pipeline', async () => {
        const response = cloneDeep(pipelineResponse);
        response.data.project.mergeRequest.headPipeline = null;
        pipelineHandler.mockResolvedValue(response);

        subscriptions.headPipeline.next(headPipelinePayload(null));
        await mockApollo.resolveAll();

        expect(pipelineHandler).toHaveBeenCalledTimes(2);
        expect(findRow().props('pipeline')).toBeNull();
      });
    });

    describe('when a refetch fails', () => {
      it('keeps the loaded pipeline', async () => {
        subscriptions.headPipeline.next(headPipelinePayload(newerPipelineId));
        await nextTick();
        mockApollo.rejectQuery(mrWidgetPipelineQuery, new Error('boom'));
        await waitForPromises();

        expect(findRow().props()).toMatchObject({
          hasError: false,
          pipeline: expect.objectContaining({ id: headPipeline.id }),
        });
      });
    });
  });

  describe('pipeline creation', () => {
    beforeEach(async () => {
      await loadPipeline();
    });

    it('shows that a pipeline is being created', async () => {
      subscriptions.creation.next(creationPayload([{ status: 'IN_PROGRESS' }]));
      await nextTick();

      expect(findRow().props('showCreatingMessage')).toBe(true);
    });

    it('refetches for a newer created pipeline, then shows it', async () => {
      subscriptions.creation.next(creationPayload([{ status: 'IN_PROGRESS' }]));
      await nextTick();

      const response = cloneDeep(pipelineResponse);
      response.data.project.mergeRequest.headPipeline.id = newerPipelineId;
      pipelineHandler.mockResolvedValue(response);

      subscriptions.creation.next(
        creationPayload([{ status: 'SUCCEEDED', pipelineId: newerPipelineId }]),
      );
      await mockApollo.resolveAll();

      expect(pipelineHandler).toHaveBeenCalledTimes(2);
      expect(findRow().props()).toMatchObject({
        showCreatingMessage: false,
        pipeline: expect.objectContaining({ id: newerPipelineId }),
      });
    });

    describe('when it ended without a pipeline', () => {
      // A pipeline saved with errors comes from the head pipeline event.
      it('stops showing the creation without a refetch', async () => {
        subscriptions.creation.next(creationPayload([{ status: 'IN_PROGRESS' }]));
        await nextTick();

        subscriptions.creation.next(creationPayload([{ status: 'FAILED' }]));
        await waitForPromises();

        expect(pipelineHandler).toHaveBeenCalledTimes(1);
        expect(findRow().props('showCreatingMessage')).toBe(false);
      });
    });

    it('does not refetch for a pipeline older than the one it shows', async () => {
      subscriptions.creation.next(creationPayload([{ status: 'IN_PROGRESS' }]));
      await nextTick();

      subscriptions.creation.next(
        creationPayload([{ status: 'SUCCEEDED', pipelineId: olderPipelineId }]),
      );
      await waitForPromises();

      expect(pipelineHandler).toHaveBeenCalledTimes(1);
    });

    it('keeps showing a second creation until its own pipeline loads', async () => {
      const otherPipelineId = convertToGraphQLId(TYPENAME_CI_PIPELINE, pipelineDbId + 2000);
      const respondWithHeadPipeline = (id) => {
        const response = cloneDeep(pipelineResponse);
        response.data.project.mergeRequest.headPipeline.id = id;
        pipelineHandler.mockResolvedValue(response);
      };
      const firstRequest = { status: 'SUCCEEDED', pipelineId: newerPipelineId };

      subscriptions.creation.next(creationPayload([{ status: 'IN_PROGRESS' }]));
      respondWithHeadPipeline(newerPipelineId);
      subscriptions.creation.next(creationPayload([firstRequest]));
      await mockApollo.resolveAll();

      subscriptions.creation.next(creationPayload([firstRequest, { status: 'IN_PROGRESS' }]));
      respondWithHeadPipeline(otherPipelineId);
      subscriptions.headPipeline.next(headPipelinePayload(otherPipelineId));
      await mockApollo.resolveAll();

      expect(findRow().props()).toMatchObject({
        showCreatingMessage: true,
        pipeline: expect.objectContaining({ id: otherPipelineId }),
      });
    });
  });

  describe('subscriptions', () => {
    it('subscribes to the merge request once its id is known', async () => {
      createComponent();
      await nextTick();

      expect(Object.keys(subscriptions)).toEqual([]);

      await mockApollo.resolveAll();

      expect(Object.keys(subscriptions).sort()).toEqual(['creation', 'headPipeline', 'status']);
    });
  });

  describe('when no pipeline ran for the latest commit', () => {
    beforeEach(async () => {
      await loadPipeline({ response: missingResponse });
    });

    it('shows the missing pipeline message', () => {
      expect(findRow().props()).toMatchObject({ pipeline: null, showMissingMessage: true });
    });

    it('keeps the message while a refetch loads', async () => {
      subscriptions.headPipeline.next(headPipelinePayload(newerPipelineId));
      await nextTick();

      expect(pipelineHandler).toHaveBeenCalledTimes(2);
      expect(findRow().props()).toMatchObject({ loading: false, showMissingMessage: true });
    });

    it('hides the message while a pipeline is being created', async () => {
      subscriptions.creation.next(creationPayload([{ status: 'IN_PROGRESS' }]));
      await nextTick();

      expect(findRow().props()).toMatchObject({
        showCreatingMessage: true,
        showMissingMessage: false,
      });
    });

    // An older request can still list the pipeline it created for the previous commit.
    it('ends a creation that failed, despite an older finished request', async () => {
      const olderRequest = { status: 'SUCCEEDED', pipelineId: newerPipelineId };

      subscriptions.creation.next(creationPayload([olderRequest, { status: 'IN_PROGRESS' }]));
      await nextTick();
      subscriptions.creation.next(creationPayload([olderRequest, { status: 'FAILED' }]));
      await waitForPromises();

      expect(pipelineHandler).toHaveBeenCalledTimes(1);
      expect(findRow().props()).toMatchObject({
        showCreatingMessage: false,
        showMissingMessage: true,
      });
    });

    it('shows the first pipeline once it was created', async () => {
      subscriptions.creation.next(creationPayload([{ status: 'IN_PROGRESS' }]));
      await nextTick();

      pipelineHandler.mockResolvedValue(pipelineResponse);
      subscriptions.creation.next(
        creationPayload([{ status: 'SUCCEEDED', pipelineId: headPipeline.id }]),
      );
      await mockApollo.resolveAll();

      expect(findRow().props()).toMatchObject({
        showCreatingMessage: false,
        pipeline: expect.objectContaining({ id: headPipeline.id }),
      });
    });
  });

  describe.each`
    case                                           | latestPipelines
    ${'the latest pipeline came from external CI'} | ${(nodes) => [{ ...nodes[0], source: 'external' }]}
    ${'the user can see no pipeline'}              | ${() => []}
  `('when no pipeline ran for the latest commit and $case', ({ latestPipelines }) => {
    beforeEach(async () => {
      const response = cloneDeep(missingResponse);
      const { mergeRequest: mr } = response.data.project;
      mr.latestPipelines.nodes = latestPipelines(mr.latestPipelines.nodes);

      await loadPipeline({ response });
    });

    it('shows that it is checking the pipeline status', () => {
      expect(findRow().props()).toMatchObject({ pipeline: null, showMissingMessage: false });
    });
  });

  describe('when pipelines must succeed and no pipeline counts for the merge request', () => {
    beforeEach(async () => {
      await loadPipeline({ response: noCiResponse });
    });

    it('shows the missing pipeline message', () => {
      expect(findRow().props()).toMatchObject({ pipeline: null, showMissingMessage: true });
    });
  });

  describe.each`
    case                                            | override
    ${'pipelines do not have to succeed'}           | ${{ project: { onlyAllowMergeIfPipelineSucceeds: false } }}
    ${'the merge request has CI'}                   | ${{ hasCi: true }}
    ${'Sidekiq has not prepared the merge request'} | ${{ commitCount: 0 }}
  `('when no pipeline counts for the merge request and $case', ({ override }) => {
    beforeEach(async () => {
      await loadPipeline({ response: noCiResponseWith(override) });
    });

    it('shows that it is checking the pipeline status', () => {
      expect(findRow().props()).toMatchObject({ pipeline: null, showMissingMessage: false });
    });
  });

  describe('when Sidekiq prepares the merge request after the page loaded', () => {
    beforeEach(async () => {
      await loadPipeline({ response: noCiResponseWith({ commitCount: 0 }) });
      pipelineHandler.mockResolvedValue(noCiResponse);

      const { commitCount, hasCi } = noCiResponse.data.project.mergeRequest;
      subscriptions.headPipeline.next(headPipelinePayload(null, { commitCount, hasCi }));
      await mockApollo.resolveAll();
    });

    it('refetches the merge request and shows the missing pipeline message', () => {
      expect(pipelineHandler).toHaveBeenCalledTimes(2);
      expect(findRow().props()).toMatchObject({ pipeline: null, showMissingMessage: true });
    });
  });

  // The state subscription of the widget can write the new commit count into the cache first.
  describe('when only `hasCi` changed since the row loaded', () => {
    beforeEach(async () => {
      await loadPipeline({ response: noCiResponse });

      const { commitCount } = noCiResponse.data.project.mergeRequest;
      subscriptions.headPipeline.next(headPipelinePayload(null, { commitCount, hasCi: true }));
      await mockApollo.resolveAll();
    });

    it('refetches the merge request', () => {
      expect(pipelineHandler).toHaveBeenCalledTimes(2);
    });
  });

  describe('when the target branch changed', () => {
    beforeEach(async () => {
      await loadPipeline({ response: retargetedResponse });
    });

    it('asks for a new pipeline and offers to run one', () => {
      expect(findRow().props()).toMatchObject({
        retargeted: true,
        showRetargetedMessage: true,
        canRunPipeline: true,
      });
    });

    it('runs a new pipeline for the merge request', async () => {
      findRow().vm.$emit('run-pipeline');
      await nextTick();

      expect(findRow().props('isCreatingPipeline')).toBe(true);

      await mockApollo.resolveAll();

      expect(createPipelineHandler).toHaveBeenCalledWith({
        projectPath: defaultProps.targetProjectFullPath,
        iid: defaultProps.iid,
      });
      expect(findRow().props('isCreatingPipeline')).toBe(false);
    });

    describe('when the pipeline cannot be created', () => {
      it('shows the error', async () => {
        const error = 'Insufficient permissions to create a new pipeline';
        createPipelineHandler.mockResolvedValue({
          data: { mergeRequestPipelineCreate: { errors: [error] } },
        });

        findRow().vm.$emit('run-pipeline');
        await mockApollo.resolveAll();

        expect(createAlert).toHaveBeenCalledWith(expect.objectContaining({ message: error }));
      });
    });

    describe('when the request fails', () => {
      it('shows a generic error and lets the user try again', async () => {
        findRow().vm.$emit('run-pipeline');
        await nextTick();
        await mockApollo.rejectMutation(createMergeRequestPipelineMutation, new Error('boom'));

        expect(createAlert).toHaveBeenCalledWith(
          expect.objectContaining({
            message: 'An error occurred while trying to run a new pipeline for this merge request.',
          }),
        );
        expect(findRow().props('isCreatingPipeline')).toBe(false);
      });
    });

    describe('when the creation ended without a pipeline', () => {
      it('does not ask again', async () => {
        subscriptions.creation.next(creationPayload([{ status: 'IN_PROGRESS' }]));
        await nextTick();
        subscriptions.creation.next(creationPayload([{ status: 'FAILED' }]));
        await waitForPromises();

        expect(findRow().props()).toMatchObject({
          showCreatingMessage: false,
          showRetargetedMessage: false,
        });
      });
    });
  });

  describe('after the merge', () => {
    const postMergeRequest = postMergeResponse.data.project.mergeRequest;

    beforeEach(async () => {
      await loadPipeline({ props: { isPostMerge: true }, response: postMergeResponse });
    });

    it('asks for the post-merge pipeline', () => {
      expect(pipelineHandler).toHaveBeenCalledWith(expect.objectContaining({ isPostMerge: true }));
    });

    it('shows the merge pipeline on the target branch, as text', () => {
      expect(findRow().props()).toMatchObject({
        pipeline: expect.objectContaining({ id: postMergeRequest.mergePipeline.id }),
        sourceBranch: postMergeRequest.targetBranch,
        linkBranch: false,
      });
    });

    it('emits the status updates of the merge pipeline', async () => {
      const statusListener = jest.fn();
      eventHub.$on(EVENT_PIPELINE_STATUS_UPDATED, statusListener);

      subscriptions.status.next(statusUpdatedPayload);
      await waitForPromises();
      eventHub.$off(EVENT_PIPELINE_STATUS_UPDATED, statusListener);

      expect(statusListener).toHaveBeenCalledWith(expect.objectContaining({ isPostMerge: true }));
    });

    it('does not listen for pipeline creation or a new head pipeline', () => {
      expect(subscriptions.creation).toBeUndefined();
      expect(subscriptions.headPipeline).toBeUndefined();
    });
  });
});
