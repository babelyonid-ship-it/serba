import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { shallowMount } from '@vue/test-utils';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import DuoWorkflowAction from 'ee/ai/shared/widgets/duo_workflow_action.vue';
import FixPipelineAction from 'ee/ai/shared/widgets/fix_pipeline_action.vue';
import getFixPipelineWorkflowsQuery from 'ee/ai/graphql/get_fix_pipeline_workflows.query.graphql';

Vue.use(VueApollo);

describe('FixPipelineAction', () => {
  let wrapper;

  const goal = 'http://test.host/gitlab-org/gitlab/-/pipelines/172';
  const projectPath = 'gitlab-org/gitlab';
  const alreadyRunMessage =
    'A Fix pipeline session is already running or completed for this pipeline. Push a new commit or run a new pipeline to try again.';

  const workflowsResponse = (edges) => ({
    data: { project: { id: 'gid://gitlab/Project/1', duoWorkflowWorkflows: { edges } } },
  });

  const noSessionsHandler = jest.fn().mockResolvedValue(workflowsResponse([]));
  const existingSessionHandler = jest
    .fn()
    .mockResolvedValue(
      workflowsResponse([{ node: { id: 'gid://gitlab/Ai::DuoWorkflows::Workflow/42' } }]),
    );

  const findDuoWorkflowAction = () => wrapper.findComponent(DuoWorkflowAction);

  const createComponent = ({ handler = noSessionsHandler, listeners = {} } = {}) => {
    wrapper = shallowMount(FixPipelineAction, {
      propsData: { goal, projectPath, hoverMessage: 'Fix pipeline with Duo' },
      attrs: { size: 'medium', sourceBranch: 'feature-branch', source: 'fix_pipeline' },
      listeners,
      slots: { default: 'Fix pipeline with Duo' },
      apolloProvider: createMockApollo([[getFixPipelineWorkflowsQuery, handler]]),
    });

    return waitForPromises();
  };

  describe('rendering', () => {
    beforeEach(() => createComponent());

    it('renders the Fix pipeline flow', () => {
      expect(findDuoWorkflowAction().props()).toMatchObject({
        workflowDefinition: 'fix_pipeline/v1',
        goal,
        projectPath,
        hoverMessage: 'Fix pipeline with Duo',
        size: 'medium',
        sourceBranch: 'feature-branch',
        source: 'fix_pipeline',
        agentPrivileges: [1, 2, 3, 4, 5],
      });
    });

    it('renders the slot content', () => {
      expect(findDuoWorkflowAction().text()).toBe('Fix pipeline with Duo');
    });

    it('looks up existing sessions by the pipeline URL', () => {
      expect(noSessionsHandler).toHaveBeenCalledWith({ projectPath, search: goal });
    });
  });

  describe('without a slot', () => {
    it('does not pass a default slot', async () => {
      wrapper = shallowMount(FixPipelineAction, {
        propsData: { goal, projectPath },
        apolloProvider: createMockApollo([[getFixPipelineWorkflowsQuery, noSessionsHandler]]),
      });
      await waitForPromises();

      expect(findDuoWorkflowAction().text()).toBe('');
    });
  });

  describe('when no session exists for the pipeline', () => {
    beforeEach(() => createComponent());

    it('leaves the action enabled', () => {
      expect(findDuoWorkflowAction().attributes('disabled')).toBeUndefined();
    });

    it('keeps the given hover message', () => {
      expect(findDuoWorkflowAction().props('hoverMessage')).toBe('Fix pipeline with Duo');
    });
  });

  describe('when a session already exists for the pipeline', () => {
    beforeEach(() => createComponent({ handler: existingSessionHandler }));

    it('disables the action', () => {
      expect(findDuoWorkflowAction().attributes('disabled')).toBeDefined();
    });

    it('explains why in the hover message', () => {
      expect(findDuoWorkflowAction().props('hoverMessage')).toBe(alreadyRunMessage);
    });
  });

  describe('when the user starts the flow', () => {
    const onTriggering = jest.fn();

    beforeEach(() => createComponent({ listeners: { triggering: onTriggering } }));

    it('disables the action and explains why', async () => {
      findDuoWorkflowAction().vm.$emit('agent-flow-started', { id: 7 });
      await nextTick();

      expect(findDuoWorkflowAction().attributes('disabled')).toBeDefined();
      expect(findDuoWorkflowAction().props('hoverMessage')).toBe(alreadyRunMessage);
    });

    it('emits agent-flow-started with the flow data', () => {
      findDuoWorkflowAction().vm.$emit('agent-flow-started', { id: 7 });

      expect(wrapper.emitted('agent-flow-started')).toEqual([[{ id: 7 }]]);
    });

    it('passes other events through', () => {
      findDuoWorkflowAction().vm.$emit('triggering');

      expect(onTriggering).toHaveBeenCalledTimes(1);
    });
  });

  describe('when the goal changes after the user started the flow', () => {
    beforeEach(async () => {
      await createComponent();
      findDuoWorkflowAction().vm.$emit('agent-flow-started', { id: 7 });
      await wrapper.setProps({ goal: 'http://test.host/gitlab-org/gitlab/-/pipelines/173' });
      await waitForPromises();
    });

    it('enables the action for the new pipeline', () => {
      expect(findDuoWorkflowAction().attributes('disabled')).toBeUndefined();
    });

    it('restores the given hover message', () => {
      expect(findDuoWorkflowAction().props('hoverMessage')).toBe('Fix pipeline with Duo');
    });

    it('looks up existing sessions for the new pipeline', () => {
      expect(noSessionsHandler).toHaveBeenCalledWith({
        projectPath,
        search: 'http://test.host/gitlab-org/gitlab/-/pipelines/173',
      });
    });
  });
});
