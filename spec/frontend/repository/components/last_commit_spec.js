import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import LastCommit from '~/repository/components/last_commit.vue';
import CommitInfo from '~/repository/components/commit_info.vue';
import SignatureBadge from '~/commit/components/signature_badge.vue';
import CiIcon from '~/vue_shared/components/ci_icon/ci_icon.vue';
import eventHub from '~/repository/event_hub';
import pathLastCommitQuery from 'shared_queries/repository/path_last_commit.query.graphql';
import pipelineStatusUpdatedSubscription from '~/repository/subscriptions/pipeline_status_updated.subscription.graphql';
import projectPathQuery from '~/repository/queries/project_path.query.graphql';
import refQuery from '~/repository/queries/ref.query.graphql';
import { FORK_UPDATED_EVENT } from '~/repository/constants';
import { markRepositoryContent } from '~/repository/utils/performance';
import { mockPipelineStatusUpdatedResponse, createCommitData } from '../mock_data';

jest.mock('~/repository/utils/performance');

Vue.use(VueApollo);

const { bindInternalEventDocument } = useMockInternalEventsTracking();

describe('Repository last commit component', () => {
  let wrapper;
  let commitData;
  let mockResolver;
  let apolloProvider;

  const findLastCommitLabel = () => wrapper.findByTestId('last-commit-id-label');
  const findHistoryButton = () => wrapper.findComponentByTestId('last-commit-history');
  const findLoadingSkeleton = () => wrapper.findByTestId('last-commit-loading');
  const findStatusBox = () => wrapper.findComponent(SignatureBadge);
  const findCommitInfo = () => wrapper.findComponent(CommitInfo);
  const findPipelineStatus = () => wrapper.findComponent(CiIcon);

  const subscriptionHandler = jest.fn().mockResolvedValue(mockPipelineStatusUpdatedResponse);

  const createComponent = (
    data = {},
    pipelineSubscriptionHandler = subscriptionHandler,
    resolver = null,
  ) => {
    const currentPath = 'path';

    commitData = createCommitData(data);
    mockResolver = resolver || jest.fn().mockResolvedValue(commitData);

    apolloProvider = createMockApollo([
      [pathLastCommitQuery, mockResolver],
      [pipelineStatusUpdatedSubscription, pipelineSubscriptionHandler],
    ]);

    apolloProvider.clients.defaultClient.cache.writeQuery({
      query: projectPathQuery,
      data: { projectPath: 'gitlab-org/gitlab' },
    });
    apolloProvider.clients.defaultClient.cache.writeQuery({
      query: refQuery,
      data: { ref: 'main', escapedRef: 'main' },
    });

    wrapper = shallowMountExtended(LastCommit, {
      apolloProvider,
      propsData: { currentPath, historyUrl: '/history' },
    });
  };

  it('shows the loading skeleton before the commit is loaded', () => {
    createComponent();

    expect(findLoadingSkeleton().exists()).toBe(true);
  });

  describe('when loaded', () => {
    beforeEach(async () => {
      createComponent();

      await waitForPromises();
    });

    it('hides the loading skeleton', () => {
      expect(findLoadingSkeleton().exists()).toBe(false);
    });
  });

  it('hides the loading skeleton from assistive technology', () => {
    createComponent();

    expect(findLoadingSkeleton().attributes('aria-hidden')).toBe('true');
  });

  it('renders a CommitInfo component', async () => {
    createComponent();

    await waitForPromises();

    const { pipelines, ...commit } = commitData.data.project.repository.lastCommit;

    expect(findCommitInfo().props().commit).toMatchObject(commit);
  });

  it('renders commit widget', async () => {
    createComponent();

    await waitForPromises();

    expect(wrapper.element).toMatchSnapshot();
  });

  it('renders short commit ID', async () => {
    createComponent();

    await waitForPromises();

    expect(findLastCommitLabel().text()).toBe('12345678');
  });

  describe('history button', () => {
    beforeEach(async () => {
      await createComponent();
    });

    it('renders History button with correct href', () => {
      expect(findHistoryButton().attributes('href')).toContain('/history');
    });

    describe('when clicked on history button', () => {
      let trackEventSpy;

      beforeEach(() => {
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));
        findHistoryButton().vm.$emit('click');
      });

      it('should call trackEvent method', () => {
        expect(trackEventSpy).toHaveBeenCalledWith(
          'click_history_control_on_blob_page',
          {},
          undefined,
        );
      });
    });
  });

  describe('when pipeline does not exist', () => {
    beforeEach(async () => {
      createComponent({ pipelineEdges: [] });

      await waitForPromises();
    });

    it('hides pipeline components', () => {
      expect(findPipelineStatus().exists()).toBe(false);
    });
  });

  describe('when the response has no project', () => {
    beforeEach(async () => {
      createComponent(
        {},
        subscriptionHandler,
        jest.fn().mockResolvedValue({ data: { project: null } }),
      );

      await waitForPromises();
    });

    it('renders no commit widget', () => {
      expect(findCommitInfo().exists()).toBe(false);
    });
  });

  describe('when pipeline exists', () => {
    beforeEach(async () => {
      createComponent();

      await waitForPromises();
    });

    it('renders pipeline components', () => {
      expect(findPipelineStatus().exists()).toBe(true);
    });
  });

  describe('created', () => {
    it('binds `epicsListScrolled` event listener via eventHub', () => {
      jest.spyOn(eventHub, '$on').mockImplementation(() => {});

      createComponent();

      expect(eventHub.$on).toHaveBeenCalledWith(FORK_UPDATED_EVENT, expect.any(Function));
    });
  });

  describe('beforeUnmount', () => {
    it('unbinds `epicsListScrolled` event listener via eventHub', () => {
      jest.spyOn(eventHub, '$off').mockImplementation(() => {});

      createComponent();

      wrapper.destroy();

      expect(eventHub.$off).toHaveBeenCalledWith(FORK_UPDATED_EVENT, expect.any(Function));
    });
  });

  it('renders the signature HTML as returned by the backend', async () => {
    const signatureResponse = {
      __typename: 'GpgSignature',
      gpgKeyPrimaryKeyid: 'xxx',
      verificationStatus: 'VERIFIED',
    };

    createComponent({
      signature: {
        ...signatureResponse,
      },
    });

    await waitForPromises();

    expect(findStatusBox().props()).toMatchObject({ signature: signatureResponse });
  });

  describe('subscription', () => {
    it('calls subscription with correct variables', async () => {
      createComponent();

      await waitForPromises();

      expect(subscriptionHandler).toHaveBeenCalledWith({
        pipelineId: 'gid://gitlab/Ci::Pipeline/167',
      });
    });

    describe('when the subscription pushes a new status', () => {
      beforeEach(async () => {
        createComponent();

        await waitForPromises();
      });

      it('updates the pipeline status', () => {
        expect(findPipelineStatus().props('status')).toMatchObject({
          icon: 'status_success',
          text: 'Passed',
        });
      });
    });

    it('does not make redundant subscription calls for refetches', async () => {
      createComponent();

      await waitForPromises();

      expect(subscriptionHandler).toHaveBeenCalledTimes(1);

      wrapper.vm.refetchLastCommit();

      await waitForPromises();

      expect(subscriptionHandler).toHaveBeenCalledTimes(1);
    });

    it('does not resubscribe if the pipeline ID remains the same during polling', async () => {
      createComponent();

      await waitForPromises();

      expect(subscriptionHandler).toHaveBeenCalledTimes(1);

      // Advance timers to trigger polling
      jest.advanceTimersByTime(30000);
      await waitForPromises();

      expect(subscriptionHandler).toHaveBeenCalledTimes(1);
    });

    it('resubscribes if the pipeline ID changes during polling', async () => {
      createComponent();

      await waitForPromises();

      expect(subscriptionHandler).toHaveBeenCalledTimes(1);
      expect(subscriptionHandler).toHaveBeenCalledWith({
        pipelineId: 'gid://gitlab/Ci::Pipeline/167',
      });

      // Simulate a poll/refetch that returns a different pipeline ID
      const newCommitData = createCommitData({
        pipelineEdges: [
          {
            __typename: 'PipelineEdge',
            node: {
              __typename: 'Pipeline',
              id: 'gid://gitlab/Ci::Pipeline/200',
              detailedStatus: {
                __typename: 'DetailedStatus',
                id: 'id',
                detailsPath: 'https://test.com/pipeline',
                icon: 'status_running',
                text: 'failed',
              },
            },
          },
        ],
      });

      mockResolver.mockResolvedValueOnce(newCommitData);

      // Advance timers to trigger polling
      jest.advanceTimersByTime(30000);
      await waitForPromises();

      // Should have called the subscription handler again with the new ID
      expect(subscriptionHandler).toHaveBeenCalledTimes(2);
      expect(subscriptionHandler).toHaveBeenLastCalledWith({
        pipelineId: 'gid://gitlab/Ci::Pipeline/200',
      });
    });

    describe('when pipeline ID changes', () => {
      let unsubscribeMock;

      beforeEach(async () => {
        unsubscribeMock = jest.fn();

        createComponent();

        await waitForPromises();

        // Mock the subscription object with unsubscribe method
        wrapper.vm.pipelineSubscription = { unsubscribe: unsubscribeMock };

        // Simulate a poll/refetch that returns a different pipeline ID
        const newCommitData = createCommitData({
          pipelineEdges: [
            {
              __typename: 'PipelineEdge',
              node: {
                __typename: 'Pipeline',
                id: 'gid://gitlab/Ci::Pipeline/200',
                detailedStatus: {
                  __typename: 'DetailedStatus',
                  id: 'id',
                  detailsPath: 'https://test.com/pipeline',
                  icon: 'status_running',
                  text: 'failed',
                },
              },
            },
          ],
        });

        mockResolver.mockResolvedValueOnce(newCommitData);

        // Advance timers to trigger polling
        jest.advanceTimersByTime(30000);
        await waitForPromises();
      });

      it('unsubscribes from old pipeline', () => {
        expect(unsubscribeMock).toHaveBeenCalledTimes(1);
      });
    });

    it('unsubscribes from pipeline on component destroy', async () => {
      const unsubscribeMock = jest.fn();

      createComponent();

      await waitForPromises();

      // Mock the subscription object with unsubscribe method
      wrapper.vm.pipelineSubscription = { unsubscribe: unsubscribeMock };

      wrapper.destroy();

      expect(unsubscribeMock).toHaveBeenCalledTimes(1);
    });
  });

  describe('timing', () => {
    const commitMeasure = {
      mark: 'repository-last-commit-rendered',
      treeMeasure: 'Repository File List: Last commit',
      blobMeasure: 'Repository File Viewer: Last commit',
    };

    it('marks the commit after it renders', async () => {
      const rendered = [];
      markRepositoryContent.mockImplementationOnce(() => rendered.push(findCommitInfo().exists()));

      createComponent();
      await waitForPromises();

      expect(markRepositoryContent).toHaveBeenCalledWith(undefined, commitMeasure);
      expect(rendered).toEqual([true]);
    });

    it('marks once per path, not on refetches', async () => {
      createComponent();
      await waitForPromises();

      eventHub.$emit(FORK_UPDATED_EVENT);
      await waitForPromises();

      expect(mockResolver).toHaveBeenCalledTimes(2);
      expect(markRepositoryContent).toHaveBeenCalledTimes(1);

      await wrapper.setProps({ currentPath: 'another-path' });
      await waitForPromises();

      expect(markRepositoryContent).toHaveBeenCalledTimes(2);
    });
  });

  describe('polling', () => {
    it('polls for last commit and pipeline data', () => {
      createComponent();

      expect(LastCommit.apollo.commit.pollInterval).toBe(30000);
    });
  });
});
