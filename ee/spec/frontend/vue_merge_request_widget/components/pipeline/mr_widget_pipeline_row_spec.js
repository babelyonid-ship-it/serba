import { shallowMount } from '@vue/test-utils';
import pipelineResponse from 'test_fixtures/graphql/merge_requests/widget/mr_widget_pipeline.query.graphql.json';
import MrWidgetPipelineDuoAction from 'ee/vue_merge_request_widget/components/mr_duo_fix_pipeline.vue';
import MrWidgetPipelineDuoResolveDependencyBump from 'ee/vue_merge_request_widget/components/mr_duo_resolve_dependency_bump.vue';
import { projectMergeRequestPath } from '~/lib/utils/path_helpers/merge_requests';
import MrWidgetPipelineRow from '~/vue_merge_request_widget/components/pipeline/mr_widget_pipeline_row.vue';

const { headPipeline } = pipelineResponse.data.project.mergeRequest;
const failedPipeline = {
  ...headPipeline,
  detailedStatus: { ...headPipeline.detailedStatus, group: 'failed' },
};

describe('MrWidgetPipelineRow EE', () => {
  let wrapper;

  const defaultProps = {
    pipeline: failedPipeline,
    targetProjectFullPath: 'gitlab-org/gitlab',
    sourceBranch: 'feature-branch',
    iid: '1',
  };

  const findDuoAction = () => wrapper.findComponent(MrWidgetPipelineDuoAction);
  const findResolveDependencyBump = () =>
    wrapper.findComponent(MrWidgetPipelineDuoResolveDependencyBump);

  const createWrapper = (props = {}) => {
    wrapper = shallowMount(MrWidgetPipelineRow, { propsData: { ...defaultProps, ...props } });
  };

  describe('when the pipeline failed', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('offers to fix the pipeline with Duo', () => {
      expect(findDuoAction().props()).toEqual({
        pipeline: failedPipeline,
        mergeRequestPath: projectMergeRequestPath('gitlab-org/gitlab', '1'),
        targetProjectFullPath: defaultProps.targetProjectFullPath,
        sourceBranch: defaultProps.sourceBranch,
      });
    });

    it('offers to resolve the dependency bump with Duo', () => {
      expect(findResolveDependencyBump().props()).toEqual({
        pipeline: failedPipeline,
        mergeRequestPath: projectMergeRequestPath('gitlab-org/gitlab', '1'),
        targetProjectFullPath: defaultProps.targetProjectFullPath,
        sourceBranch: defaultProps.sourceBranch,
        iid: defaultProps.iid,
      });
    });
  });

  it('offers no Duo action while a new pipeline is needed', () => {
    createWrapper({ showRetargetedMessage: true });

    expect(findDuoAction().exists()).toBe(false);
  });

  it('offers no Duo action for a pipeline of the old target branch', () => {
    createWrapper({ retargeted: true });

    expect(findDuoAction().exists()).toBe(false);
    expect(findResolveDependencyBump().exists()).toBe(false);
  });

  it('offers no Duo action for a running pipeline', () => {
    createWrapper({ pipeline: headPipeline });

    expect(findDuoAction().exists()).toBe(false);
  });
});
