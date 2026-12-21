<script>
import { GlButton, GlIcon, GlLink, GlLoadingIcon, GlSprintf, GlTooltipDirective } from '@gitlab/ui';
import MrWidgetPipelineDuoAction from 'ee_component/vue_merge_request_widget/components/mr_duo_fix_pipeline.vue';
import MrWidgetPipelineDuoResolveDependencyBump from 'ee_component/vue_merge_request_widget/components/mr_duo_resolve_dependency_bump.vue';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { helpPagePath } from '~/helpers/help_page_helper';
import { projectMergeRequestPath } from '~/lib/utils/path_helpers/merge_requests';
import { projectPath } from '~/lib/utils/path_helpers/project';
import { projectTreePath } from '~/lib/utils/path_helpers/repository';
import { formatNumber, s__ } from '~/locale';
import CiIcon from '~/vue_shared/components/ci_icon/ci_icon.vue';
import PipelineArtifactsDropdown from '~/ci/common/pipeline_artifacts_dropdown.vue';
import PipelineMiniGraph from '~/ci/pipeline_mini_graph/pipeline_mini_graph.vue';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import TooltipOnTruncate from '~/vue_shared/components/tooltip_on_truncate/tooltip_on_truncate.vue';
import HelpPopover from '~/vue_shared/components/help_popover.vue';
import HelpIcon from '~/vue_shared/components/help_icon/help_icon.vue';
import { EVENT_TYPES } from './constants';

export default {
  name: 'MrWidgetPipelineRow',
  components: {
    CiIcon,
    GlButton,
    GlIcon,
    GlLink,
    GlLoadingIcon,
    GlSprintf,
    HelpIcon,
    HelpPopover,
    MrWidgetPipelineDuoAction,
    MrWidgetPipelineDuoResolveDependencyBump,
    PipelineArtifactsDropdown,
    PipelineMiniGraph,
    TimeAgoTooltip,
    TooltipOnTruncate,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  props: {
    pipeline: {
      type: Object,
      required: false,
      default: null,
    },
    loading: {
      type: Boolean,
      required: false,
      default: false,
    },
    hasError: {
      type: Boolean,
      required: false,
      default: false,
    },
    retargeted: {
      type: Boolean,
      required: false,
      default: false,
    },
    showRetargetedMessage: {
      type: Boolean,
      required: false,
      default: false,
    },
    canRunPipeline: {
      type: Boolean,
      required: false,
      default: false,
    },
    isCreatingPipeline: {
      type: Boolean,
      required: false,
      default: false,
    },
    showCreatingMessage: {
      type: Boolean,
      required: false,
      default: false,
    },
    showMissingMessage: {
      type: Boolean,
      required: false,
      default: false,
    },
    sourceBranch: {
      type: String,
      required: false,
      default: '',
    },
    linkBranch: {
      type: Boolean,
      required: false,
      default: false,
    },
    targetProjectFullPath: {
      type: String,
      required: true,
    },
    iid: {
      type: String,
      required: true,
    },
  },
  emits: ['run-pipeline'],
  computed: {
    mergeRequestPath() {
      return projectMergeRequestPath(this.targetProjectFullPath, this.iid);
    },
    status() {
      return this.pipeline?.detailedStatus || {};
    },
    pipelineId() {
      return this.pipeline?.id ? getIdFromGraphQLId(this.pipeline.id) : '';
    },
    eventType() {
      return EVENT_TYPES[this.pipeline?.type] || null;
    },
    eventTypeName() {
      return this.eventType?.name || s__('Pipeline|Pipeline');
    },
    isMergeTrain() {
      return this.pipeline?.type === 'merge_train';
    },
    showBranch() {
      return this.pipeline?.type === 'branch' && Boolean(this.pipeline.ref);
    },
    branchProjectPath() {
      return this.pipeline?.project?.fullPath || '';
    },
    branchPath() {
      if (!this.linkBranch || !this.branchProjectPath) return '';
      return projectTreePath(this.branchProjectPath, this.pipeline.ref);
    },
    // A fork pipeline runs in the fork, so its branch shows with the fork namespace.
    isForkPipeline() {
      return (
        Boolean(this.branchProjectPath) && this.branchProjectPath !== this.targetProjectFullPath
      );
    },
    branchNamespace() {
      if (!this.isForkPipeline) return '';

      // Project.namespace is null for readers of a personal namespace they do not own.
      const { fullPath } = this.pipeline.project;
      return fullPath.substring(0, fullPath.lastIndexOf('/'));
    },
    branchNamespacePath() {
      return this.isForkPipeline && this.linkBranch ? projectPath(this.branchProjectPath) : '';
    },
    stages() {
      return this.pipeline?.stages?.nodes || [];
    },
    downstreamPipelines() {
      return this.pipeline?.downstream?.nodes || [];
    },
    downstreamCount() {
      return this.pipeline?.downstream?.count || 0;
    },
    formattedCoverage() {
      return formatNumber(this.pipeline.coverage, {
        minimumFractionDigits: 2,
        maximumFractionDigits: 2,
      });
    },
    showDuoWorkflowAction() {
      // A pipeline for the old target branch cannot be fixed for the new one.
      return this.status.group === 'failed' && !this.retargeted;
    },
  },
  mrTroubleshootingDocsPath: helpPagePath(
    'user/project/merge_requests/merge_request_troubleshooting.md',
  ),
  ciTroubleshootingDocsPath: helpPagePath('ci/debugging.md'),
};
</script>
<template>
  <div class="ci-widget media">
    <template v-if="hasError">
      <gl-icon name="status_failed" :size="24" variant="danger" />
      <p class="gl-mb-0 gl-ml-5 gl-grow" data-testid="ci-error-message">
        <gl-sprintf
          :message="
            s__(
              'Pipeline|Could not retrieve the pipeline status. For troubleshooting steps, read the %{linkStart}documentation%{linkEnd}.',
            )
          "
        >
          <template #link="{ content }">
            <gl-link :href="$options.mrTroubleshootingDocsPath">{{ content }}</gl-link>
          </template>
        </gl-sprintf>
      </p>
    </template>
    <template v-else-if="showRetargetedMessage">
      <gl-icon name="status_canceled" class="gl-mr-3 gl-self-center" />
      <p class="gl-mb-0 gl-ml-3 gl-flex gl-grow gl-text-subtle" data-testid="retargeted-message">
        {{
          __(
            'You should run a new pipeline, because the target branch has changed for this merge request.',
          )
        }}
      </p>
      <gl-button
        v-if="canRunPipeline"
        category="tertiary"
        variant="confirm"
        size="small"
        :loading="isCreatingPipeline"
        data-testid="run-pipeline-button"
        @click="$emit('run-pipeline')"
      >
        {{ __('Run pipeline') }}
      </gl-button>
    </template>
    <template v-else-if="showCreatingMessage">
      <div class="gl-flex gl-items-center">
        <gl-loading-icon size="sm" />
        <p class="gl-mb-0 gl-ml-3" data-testid="pipeline-creation-message">
          {{ s__('Pipeline|Creating pipeline...') }}
        </p>
      </div>
    </template>
    <template v-else-if="loading && !pipeline">
      <gl-loading-icon size="sm" data-testid="pipeline-loading" />
    </template>
    <template v-else-if="showMissingMessage && !pipeline">
      <gl-icon name="status_notfound" class="gl-mr-3 gl-self-center" />
      <p
        class="gl-mb-0 gl-ml-3 gl-flex gl-grow gl-text-subtle"
        data-testid="missing-pipeline-message"
      >
        {{ s__('Pipeline|No pipeline ran for the latest commit.') }}
        <gl-link
          v-gl-tooltip
          :href="$options.ciTroubleshootingDocsPath"
          target="_blank"
          :title="__('Get more information about troubleshooting pipelines')"
          class="gl-ml-2 gl-flex gl-items-center"
        >
          <help-icon :aria-label="__('Link to go to GitLab pipeline documentation')" />
        </gl-link>
      </p>
    </template>
    <template v-else-if="!pipeline">
      <gl-loading-icon size="sm" />
      <p class="gl-mb-0 gl-ml-3 gl-flex gl-grow" data-testid="monitoring-pipeline-message">
        {{ s__('Pipeline|Checking pipeline status.') }}
        <gl-link
          v-gl-tooltip
          :href="$options.ciTroubleshootingDocsPath"
          target="_blank"
          :title="__('Get more information about troubleshooting pipelines')"
          class="gl-ml-2 gl-flex gl-items-center"
        >
          <help-icon :aria-label="__('Link to go to GitLab pipeline documentation')" />
        </gl-link>
      </p>
    </template>
    <template v-else>
      <ci-icon :status="status" class="gl-mr-3 gl-mt-2 gl-self-start" />
      <div
        class="gl-flex gl-flex-1 gl-flex-col gl-justify-between @md/panel:gl-flex-row @md/panel:gl-items-center"
      >
        <div class="ci-widget-content">
          <div class="media-body">
            <div
              data-testid="pipeline-info-container"
              class="gl-flex gl-flex-wrap gl-items-center gl-justify-between"
            >
              <p
                class="mr-pipeline-title !gl-m-0 !gl-mr-3 gl-self-start gl-font-bold gl-text-default"
              >
                {{ eventTypeName }}
                <gl-link :href="pipeline.path" class="pipeline-id" data-testid="pipeline-id"
                  >#{{ pipelineId }}</gl-link
                >
                {{ status.label }}
              </p>
              <div class="gl-inline-flex gl-grow gl-items-center gl-justify-between">
                <div>
                  <pipeline-mini-graph
                    v-if="stages.length || pipeline.upstream || downstreamCount"
                    :downstream-pipelines="downstreamPipelines"
                    :downstream-count="downstreamCount"
                    :is-merge-train="isMergeTrain"
                    :pipeline-path="pipeline.path"
                    :pipeline-stages="stages"
                    :upstream-pipeline="pipeline.upstream"
                  />
                </div>
                <pipeline-artifacts-dropdown
                  v-if="pipeline.project"
                  :full-path="pipeline.project.fullPath"
                  :pipeline-id="pipelineId"
                  class="gl-ml-3"
                />
              </div>
            </div>

            <div class="gl-flex gl-flex-wrap gl-items-center">
              <p class="gl-m-0 gl-text-sm gl-text-subtle" data-testid="pipeline-details-container">
                {{ eventTypeName }} {{ status.label }}
                <template v-if="pipeline.commit">
                  {{ s__('Pipeline|for') }}
                  <gl-link
                    :href="pipeline.commit.webPath"
                    class="commit-sha-container"
                    data-testid="commit-link"
                    >{{ pipeline.commit.shortId }}</gl-link
                  >
                </template>
                <template v-if="showBranch">
                  {{ s__('Pipeline|on') }}
                  <tooltip-on-truncate
                    :title="pipeline.ref"
                    truncate-target="child"
                    class="label-branch label-truncate ref-container"
                  >
                    <span
                      ><template v-if="branchNamespace"
                        ><gl-link v-if="branchNamespacePath" :href="branchNamespacePath">{{
                          branchNamespace
                        }}</gl-link
                        ><template v-else>{{ branchNamespace }}</template
                        >:</template
                      ><gl-link v-if="branchPath" :href="branchPath">{{ pipeline.ref }}</gl-link
                      ><template v-else>{{ pipeline.ref }}</template></span
                    >
                  </tooltip-on-truncate>
                </template>
                <time-ago-tooltip
                  v-if="pipeline.finishedAt"
                  :time="pipeline.finishedAt"
                  tooltip-placement="bottom"
                  data-testid="finished-at"
                />
              </p>
              <help-popover
                v-if="eventType"
                class="gl-ml-2 gl-inline-flex"
                :options="eventType.popover"
              />
            </div>

            <div
              v-if="pipeline.coverage !== null"
              class="gl-mt-1 gl-text-sm gl-leading-normal gl-text-subtle"
              data-testid="pipeline-coverage"
            >
              {{ s__('Pipeline|Test coverage') }} {{ formattedCoverage }}%
            </div>
            <mr-widget-pipeline-duo-action
              v-if="showDuoWorkflowAction"
              :pipeline="pipeline"
              :merge-request-path="mergeRequestPath"
              :target-project-full-path="targetProjectFullPath"
              :source-branch="sourceBranch"
            />
            <mr-widget-pipeline-duo-resolve-dependency-bump
              v-if="showDuoWorkflowAction"
              :pipeline="pipeline"
              :merge-request-path="mergeRequestPath"
              :target-project-full-path="targetProjectFullPath"
              :source-branch="sourceBranch"
              :iid="iid"
            />
          </div>
        </div>
      </div>
    </template>
  </div>
</template>
