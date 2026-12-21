<script>
import { glListenersMixin } from '~/lib/utils/vue3compat/gl_listeners_mixin';
import { glSlotsMixin } from '~/lib/utils/vue3compat/gl_slots_mixin';
import { FIX_PIPELINE_AGENT_PRIVILEGES } from '~/duo_agent_platform/constants';
import { s__ } from '~/locale';
import getFixPipelineWorkflowsQuery from 'ee/ai/graphql/get_fix_pipeline_workflows.query.graphql';
import DuoWorkflowAction from './duo_workflow_action.vue';

// One Fix pipeline session per pipeline, until a new pipeline runs.
export default {
  name: 'FixPipelineAction',
  components: {
    DuoWorkflowAction,
  },
  mixins: [glListenersMixin, glSlotsMixin],
  inheritAttrs: false,
  FIX_PIPELINE_AGENT_PRIVILEGES,
  props: {
    goal: {
      type: String,
      required: true,
    },
    projectPath: {
      type: String,
      required: true,
    },
    hoverMessage: {
      type: String,
      required: false,
      default: '',
    },
  },
  emits: ['agent-flow-started'],
  apollo: {
    workflows: {
      query: getFixPipelineWorkflowsQuery,
      skip() {
        return !this.goal;
      },
      variables() {
        return {
          projectPath: this.projectPath,
          search: this.goal,
        };
      },
      update(data) {
        return data?.project?.duoWorkflowWorkflows?.edges ?? [];
      },
    },
  },
  data() {
    return {
      workflows: [],
      startedGoal: null,
    };
  },
  computed: {
    isAlreadyRun() {
      return this.startedGoal === this.goal || this.workflows.length > 0;
    },
    message() {
      return this.isAlreadyRun
        ? s__(
            'Pipeline|A Fix pipeline session is already running or completed for this pipeline. Push a new commit or run a new pipeline to try again.',
          )
        : this.hoverMessage;
    },
  },
  methods: {
    onAgentFlowStarted(data) {
      this.startedGoal = this.goal;
      this.$emit('agent-flow-started', data);
    },
  },
};
</script>

<template>
  <duo-workflow-action
    :goal="goal"
    :project-path="projectPath"
    :hover-message="message"
    :disabled="isAlreadyRun"
    :agent-privileges="$options.FIX_PIPELINE_AGENT_PRIVILEGES"
    workflow-definition="fix_pipeline/v1"
    v-bind="$attrs"
    v-on="{ ...glListeners(), 'agent-flow-started': onAgentFlowStarted }"
  >
    <template v-if="glSlots().default" #default><slot /></template>
  </duo-workflow-action>
</template>
