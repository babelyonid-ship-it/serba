<script>
import { createAlert } from '~/alert';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { helpPagePath } from '~/helpers/help_page_helper';
import { __, s__ } from '~/locale';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import toast from '~/vue_shared/plugins/global_toast';
import createMergeRequestPipelineMutation from '../../queries/create_merge_request_pipeline.mutation.graphql';
import mrWidgetPipelineQuery from '../../queries/mr_widget_pipeline.query.graphql';
import mrWidgetPipelineStatusUpdated from '../../subscriptions/mr_widget_pipeline_status_updated.subscription.graphql';
import mrPipelineCreationRequestUpdated from '../../subscriptions/mr_pipeline_creation_request_updated.subscription.graphql';
import mrHeadPipelineUpdated from '../../subscriptions/mr_head_pipeline_updated.subscription.graphql';
import eventHub from '../../event_hub';
import { EVENT_PIPELINE_STATUS_UPDATED } from '../../constants';
import MrWidgetPipelineRow from './mr_widget_pipeline_row.vue';
import { readCreationRequests } from './utils';

// Pipeline creation states
const IDLE = 'IDLE';
const CREATING = 'CREATING';
const CREATED = 'CREATED';

export default {
  name: 'MrWidgetPipelineGraphql',
  components: {
    MrWidgetPipelineRow,
  },
  props: {
    targetProjectFullPath: {
      type: String,
      required: true,
    },
    iid: {
      type: String,
      required: true,
    },
    isPostMerge: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  apollo: {
    mergeRequest: {
      query: mrWidgetPipelineQuery,
      context: { batchKey: 'MRWidgetData' },
      variables() {
        return {
          fullPath: this.targetProjectFullPath,
          iid: this.iid,
          isPostMerge: this.isPostMerge,
        };
      },
      update: (data) => data.project?.mergeRequest || null,
      error(error) {
        // A failed refetch keeps the pipeline that already loaded.
        this.hasError = !this.mergeRequest;
        Sentry.captureException(error);
      },
      // Apollo merges each payload into the cache by `id` and `__typename`. `updateQuery`
      // returns nothing, so Apollo does not write the query a second time.
      subscribeToMore: [
        {
          document: mrWidgetPipelineStatusUpdated,
          variables() {
            return { pipelineId: this.pipeline.id };
          },
          skip() {
            return !this.pipeline?.id;
          },
          updateQuery(_, { subscriptionData }) {
            const pipeline = subscriptionData.data?.ciPipelineStatusUpdated;
            if (!pipeline) return;

            eventHub.$emit(EVENT_PIPELINE_STATUS_UPDATED, {
              pipeline,
              isPostMerge: this.isPostMerge,
            });
          },
          error(error) {
            Sentry.captureException(error);
          },
        },
        {
          document: mrPipelineCreationRequestUpdated,
          variables() {
            return { mergeRequestId: this.mergeRequest.id };
          },
          skip() {
            return this.isPostMerge || !this.mergeRequest?.id;
          },
          updateQuery(_, { subscriptionData }) {
            const creationRequests =
              subscriptionData.data?.ciPipelineCreationRequestsUpdated?.pipelineCreationRequests;
            if (!creationRequests) return;

            const creation = readCreationRequests({
              creationRequests,
              seenCreationRequestIds: this.seenCreationRequestIds,
              shownPipelineId: this.pipelineId,
            });

            this.seenCreationRequestIds = creation.seenCreationRequestIds;
            this.updateCreation({
              inProgress: creation.isCreating,
              createdPipelineId: creation.newPipelineId,
            });
            if (creation.newPipelineId) this.refetchPipeline();
          },
          error(error) {
            this.updateCreation({ inProgress: false, createdPipelineId: null });
            Sentry.captureException(error);
          },
        },
      ],
    },
    $subscribe: {
      // eslint-disable-next-line @gitlab/vue-no-undef-apollo-properties -- subscriptions set no data
      headPipeline: {
        query: mrHeadPipelineUpdated,
        // Not in subscribeToMore, which writes to the cache: a bare `headPipeline { id }` there
        // would leave the query incomplete. The row refetches the full pipeline instead.
        fetchPolicy: 'no-cache',
        variables() {
          return { issuableId: this.mergeRequest.id };
        },
        skip() {
          return this.isPostMerge || !this.mergeRequest?.id;
        },
        result({ data }) {
          const update = data?.mergeRequestMergeStatusUpdated;
          if (!update || !this.mergeRequest) return;

          // A push that creates no pipeline leaves no head pipeline. The missing state reads the
          // commit count and `hasCi`, which change when Sidekiq prepares a new merge request.
          const { commitCount, hasCi } = this.mergeRequest;
          const changed =
            (update.headPipeline?.id || null) !== (this.pipeline?.id || null) ||
            update.commitCount !== commitCount ||
            update.hasCi !== hasCi;

          if (changed) this.refetchPipeline();
        },
        error(error) {
          Sentry.captureException(error);
        },
      },
    },
  },
  data() {
    return {
      mergeRequest: null,
      hasError: false,
      creation: {
        started: false,
        inProgress: false,
        createdPipelineId: null,
      },
      isCreatingPipeline: false,
    };
  },
  computed: {
    creationState() {
      const { started, inProgress, createdPipelineId } = this.creation;

      if (!started) return IDLE;
      if (inProgress) return CREATING;
      // Only the pipeline of this creation ends it. Another refetch can load first.
      if (createdPipelineId && this.pipelineId < createdPipelineId) return CREATING;
      // A pipeline saved with errors comes from the head pipeline event.
      return CREATED;
    },
    pipeline() {
      const key = this.isPostMerge ? 'mergePipeline' : 'headPipeline';
      return this.mergeRequest?.[key] || null;
    },
    pipelineId() {
      return this.pipeline?.id ? getIdFromGraphQLId(this.pipeline.id) : 0;
    },
    loading() {
      // A refetch keeps the current state on screen.
      return this.$apollo.queries.mergeRequest.loading && !this.mergeRequest;
    },
    canRunPipeline() {
      return Boolean(this.latestPipeline?.mergeRequestEventType);
    },
    showRetargetedMessage() {
      // Once creation has started, yield to the creating and pipeline states.
      return Boolean(this.mergeRequest?.retargeted) && this.creationState === IDLE;
    },
    showCreatingMessage() {
      return this.creationState === CREATING;
    },
    latestPipeline() {
      return this.mergeRequest?.latestPipelines?.nodes?.[0] || null;
    },
    showMissingMessage() {
      if (this.pipeline || this.showCreatingMessage) return false;

      // External CI reports the pipeline of a new commit later, so the row keeps waiting for it.
      if (this.latestPipeline) return this.latestPipeline.source !== 'external';

      // Pipelines must succeed, but no pipeline counts. Without commits, Sidekiq has not
      // prepared the merge request and its pipeline yet.
      const { hasCi, commitCount, project } = this.mergeRequest || {};
      return !hasCi && commitCount > 0 && Boolean(project?.onlyAllowMergeIfPipelineSucceeds);
    },
    sourceBranch() {
      // The Duo actions push a fix to this branch.
      const key = this.isPostMerge ? 'targetBranch' : 'sourceBranch';
      return this.mergeRequest?.[key] || '';
    },
    linkBranch() {
      return !this.isPostMerge && Boolean(this.mergeRequest?.sourceBranchExists);
    },
  },
  created() {
    // Not reactive: the request IDs only filter the next creation event.
    this.seenCreationRequestIds = new Set();
  },
  methods: {
    // The only writer of the creation state. A started creation never returns to IDLE,
    // so the retargeted message stays away. Only a running creation waits for a pipeline.
    updateCreation({ inProgress, createdPipelineId }) {
      const isCreating = this.creationState === CREATING;

      this.creation = {
        started: this.creation.started || inProgress,
        inProgress,
        createdPipelineId: isCreating && !inProgress ? createdPipelineId : null,
      };
    },
    refetchPipeline() {
      // The error() hook of the query handles a failed refetch.
      this.$apollo.queries.mergeRequest.refetch().catch(() => {});
    },
    async runPipeline() {
      this.isCreatingPipeline = true;

      try {
        const { data } = await this.$apollo.mutate({
          mutation: createMergeRequestPipelineMutation,
          variables: { projectPath: this.targetProjectFullPath, iid: this.iid },
        });
        const [errorMessage] = data.mergeRequestPipelineCreate.errors;
        if (errorMessage) {
          this.showRunPipelineError(errorMessage);
          return;
        }

        toast(s__('Pipeline|Creating pipeline.'));
      } catch (error) {
        this.showRunPipelineError(
          __('An error occurred while trying to run a new pipeline for this merge request.'),
        );
        Sentry.captureException(error);
      } finally {
        this.isCreatingPipeline = false;
      }
    },
    showRunPipelineError(message) {
      createAlert({
        message,
        primaryButton: {
          text: __('Learn more'),
          link: helpPagePath('ci/pipelines/merge_request_pipelines.md'),
        },
      });
    },
  },
};
</script>
<template>
  <mr-widget-pipeline-row
    :pipeline="pipeline"
    :loading="loading"
    :has-error="hasError"
    :retargeted="Boolean(mergeRequest && mergeRequest.retargeted)"
    :show-retargeted-message="showRetargetedMessage"
    :can-run-pipeline="canRunPipeline"
    :is-creating-pipeline="isCreatingPipeline"
    :show-creating-message="showCreatingMessage"
    :show-missing-message="showMissingMessage"
    :source-branch="sourceBranch"
    :link-branch="linkBranch"
    :target-project-full-path="targetProjectFullPath"
    :iid="iid"
    @run-pipeline="runPipeline"
  />
</template>
