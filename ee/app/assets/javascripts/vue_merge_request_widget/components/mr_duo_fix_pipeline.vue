<script>
import FixPipelineAction from 'ee/ai/shared/widgets/fix_pipeline_action.vue';
import { relativePathToAbsolute } from '~/lib/utils/url_utility';
import { buildFixPipelineContext } from '~/ci/utils';
import { s__ } from '~/locale';

export default {
  name: 'MrWidgetPipelineDuoAction',
  components: {
    FixPipelineAction,
  },
  props: {
    pipeline: {
      type: Object,
      required: true,
    },
    mergeRequestPath: {
      type: String,
      required: true,
    },
    targetProjectFullPath: {
      type: String,
      required: true,
    },
    sourceBranch: {
      type: String,
      required: true,
    },
  },
  computed: {
    getPipelinePath() {
      if (this.pipeline?.path) {
        return relativePathToAbsolute(this.pipeline.path, gon.gitlab_url);
      }
      return null;
    },
    getAdditionalContext() {
      return buildFixPipelineContext({
        source: this.pipeline?.source,
        sourceBranch: this.sourceBranch,
        mergeRequestPath: relativePathToAbsolute(this.mergeRequestPath, gon.gitlab_url),
      });
    },
    fixPipelineText() {
      return s__('Pipeline|Fix pipeline with Duo');
    },
  },
  SOURCE: 'merge_request_fix_pipeline',
};
</script>

<template>
  <div v-if="getPipelinePath" class="gl-pt-2">
    <fix-pipeline-action
      :goal="getPipelinePath"
      :project-path="targetProjectFullPath"
      :hover-message="fixPipelineText"
      :source-branch="sourceBranch"
      :additional-context="getAdditionalContext"
      :source="$options.SOURCE"
    >
      {{ fixPipelineText }}
    </fix-pipeline-action>
  </div>
</template>
