import { GlButton, GlLink, GlSprintf } from '@gitlab/ui';
import pipelineResponse from 'test_fixtures/graphql/merge_requests/widget/mr_widget_pipeline.query.graphql.json';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { projectPath } from '~/lib/utils/path_helpers/project';
import { projectTreePath } from '~/lib/utils/path_helpers/repository';
import CiIcon from '~/vue_shared/components/ci_icon/ci_icon.vue';
import HelpPopover from '~/vue_shared/components/help_popover.vue';
import PipelineArtifactsDropdown from '~/ci/common/pipeline_artifacts_dropdown.vue';
import PipelineMiniGraph from '~/ci/pipeline_mini_graph/pipeline_mini_graph.vue';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import MrWidgetPipelineRow from '~/vue_merge_request_widget/components/pipeline/mr_widget_pipeline_row.vue';
import { PIPELINE_EVENT_TYPE_MAP } from '~/vue_merge_request_widget/constants';

const { headPipeline } = pipelineResponse.data.project.mergeRequest;
const branchPath = projectTreePath(headPipeline.project.fullPath, headPipeline.ref);

describe('MrWidgetPipelineRow', () => {
  let wrapper;

  const defaultProps = {
    pipeline: headPipeline,
    targetProjectFullPath: headPipeline.project.fullPath,
    iid: '1',
    linkBranch: true,
  };

  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(MrWidgetPipelineRow, {
      propsData: { ...defaultProps, ...props },
      stubs: { GlSprintf },
    });
  };

  const findInfo = () => wrapper.findByTestId('pipeline-info-container');
  const findDetails = () => wrapper.findByTestId('pipeline-details-container');
  const findCoverage = () => wrapper.findByTestId('pipeline-coverage');
  const findDetailsLinks = () => findDetails().findAllComponents(GlLink);

  describe('with a pipeline', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows the status, the pipeline link and the status label', () => {
      expect(wrapper.findComponent(CiIcon).props('status')).toBe(headPipeline.detailedStatus);
      expect(findInfo().text()).toContain(
        `Pipeline #${getIdFromGraphQLId(headPipeline.id)} ${headPipeline.detailedStatus.label}`,
      );
      expect(wrapper.findByTestId('pipeline-id').attributes('href')).toBe(headPipeline.path);
    });

    it('passes the GraphQL stages and linked pipelines to the mini graph', () => {
      expect(wrapper.findComponent(PipelineMiniGraph).props()).toMatchObject({
        pipelineStages: headPipeline.stages.nodes,
        downstreamPipelines: headPipeline.downstream.nodes,
        downstreamCount: headPipeline.downstream.count,
        upstreamPipeline: headPipeline.upstream,
        pipelinePath: headPipeline.path,
        isMergeTrain: false,
      });
    });

    it('links the commit and the branch of the pipeline', () => {
      expect(wrapper.findByTestId('commit-link').attributes('href')).toBe(
        headPipeline.commit.webPath,
      );
      expect(findDetails().text()).toContain(
        `for ${headPipeline.commit.shortId} on ${headPipeline.ref}`,
      );
      expect(findDetailsLinks().at(1).attributes('href')).toBe(branchPath);
    });

    it('shows no event type help popover for a branch pipeline', () => {
      expect(wrapper.findComponent(HelpPopover).exists()).toBe(false);
    });
  });

  describe('mini graph', () => {
    const noStages = { ...headPipeline.stages, nodes: [] };

    it('shows the linked pipelines of a pipeline without stages', () => {
      createComponent({ pipeline: { ...headPipeline, stages: noStages, upstream: null } });

      expect(wrapper.findComponent(PipelineMiniGraph).props('downstreamPipelines')).toBe(
        headPipeline.downstream.nodes,
      );
    });

    it('hides for a pipeline without stages or linked pipelines', () => {
      const downstream = { ...headPipeline.downstream, count: 0, nodes: [] };
      createComponent({
        pipeline: { ...headPipeline, stages: noStages, upstream: null, downstream },
      });

      expect(wrapper.findComponent(PipelineMiniGraph).exists()).toBe(false);
    });
  });

  describe('branch', () => {
    describe('when it cannot link the branch', () => {
      it('shows the branch as text', () => {
        createComponent({ linkBranch: false });

        expect(findDetails().text()).toContain(`on ${headPipeline.ref}`);
        expect(findDetailsLinks()).toHaveLength(1);
      });
    });

    describe('when the pipeline runs in a fork', () => {
      const forkNamespace = headPipeline.project.fullPath.split('/').slice(0, -1).join('/');

      it('shows the namespace of the fork before the branch', () => {
        createComponent({ targetProjectFullPath: 'parent-group/project' });

        expect(findDetails().text()).toContain(`on ${forkNamespace}:${headPipeline.ref}`);
        expect(findDetailsLinks().at(1).attributes('href')).toBe(
          projectPath(headPipeline.project.fullPath),
        );
        expect(findDetailsLinks().at(2).attributes('href')).toBe(branchPath);
      });

      describe('when it cannot link the branch', () => {
        it('shows the namespace and the branch as text', () => {
          createComponent({ targetProjectFullPath: 'parent-group/project', linkBranch: false });

          expect(findDetails().text()).toContain(`on ${forkNamespace}:${headPipeline.ref}`);
          expect(findDetailsLinks()).toHaveLength(1);
        });
      });
    });

    it('shows no branch for a merge request pipeline', () => {
      createComponent({ pipeline: { ...headPipeline, type: 'merge_request' } });

      expect(findDetails().text()).not.toContain(`on ${headPipeline.ref}`);
    });
  });

  it('shows the finished time', () => {
    const finishedAt = '2026-12-04T10:00:00Z';
    createComponent({ pipeline: { ...headPipeline, finishedAt } });

    expect(wrapper.findComponent(TimeAgoTooltip).props('time')).toBe(finishedAt);
  });

  it.each`
    type               | name
    ${'merge_request'} | ${'Merge request pipeline'}
    ${'merged_result'} | ${'Merged results pipeline'}
    ${'merge_train'}   | ${'Merge train pipeline'}
  `('names a $type pipeline and explains it', ({ type, name }) => {
    createComponent({ pipeline: { ...headPipeline, type } });

    expect(findInfo().text()).toContain(`${name} #`);
    expect(wrapper.findComponent(HelpPopover).props('options')).toBe(PIPELINE_EVENT_TYPE_MAP[name]);
  });

  it('loads the artifacts like the pipelines page, from the project of the pipeline', () => {
    const project = { id: 'gid://gitlab/Project/2', fullPath: 'fork-group/project' };
    createComponent({ pipeline: { ...headPipeline, project } });

    expect(wrapper.findComponent(PipelineArtifactsDropdown).props()).toEqual({
      fullPath: project.fullPath,
      pipelineId: getIdFromGraphQLId(headPipeline.id),
    });
  });

  describe('coverage', () => {
    it('shows the pipeline coverage with two decimals', () => {
      createComponent();

      expect(findCoverage().text()).toBe(`Test coverage ${headPipeline.coverage.toFixed(2)}%`);
    });

    describe('when the coverage is 0', () => {
      it('shows a coverage of 0%', () => {
        createComponent({ pipeline: { ...headPipeline, coverage: 0 } });

        expect(findCoverage().text()).toBe('Test coverage 0.00%');
      });
    });

    describe('when the pipeline has none', () => {
      it('shows no coverage', () => {
        createComponent({ pipeline: { ...headPipeline, coverage: null } });

        expect(findCoverage().exists()).toBe(false);
      });
    });
  });

  describe('states', () => {
    it('shows the error message', () => {
      createComponent({ hasError: true });

      expect(wrapper.findByTestId('ci-error-message').text()).toContain(
        'Could not retrieve the pipeline status',
      );
      expect(
        wrapper.findByTestId('ci-error-message').findComponent(GlLink).attributes('href'),
      ).toBe('/help/user/project/merge_requests/merge_request_troubleshooting.md');
    });

    it('asks for a new pipeline and emits run-pipeline', () => {
      createComponent({ showRetargetedMessage: true, canRunPipeline: true });

      expect(wrapper.findByTestId('retargeted-message').exists()).toBe(true);

      wrapper.findComponent(GlButton).vm.$emit('click');

      expect(wrapper.emitted('run-pipeline')).toHaveLength(1);
    });

    describe('when no pipeline can run', () => {
      it('asks for a new pipeline without a button', () => {
        createComponent({ showRetargetedMessage: true });

        expect(wrapper.findComponent(GlButton).exists()).toBe(false);
      });
    });

    it('shows that a pipeline is being created', () => {
      createComponent({ showCreatingMessage: true });

      expect(wrapper.findByTestId('pipeline-creation-message').exists()).toBe(true);
    });

    it('shows a loading icon while the first query runs', () => {
      createComponent({ pipeline: null, loading: true });

      expect(wrapper.findByTestId('pipeline-loading').exists()).toBe(true);
      expect(wrapper.findByTestId('monitoring-pipeline-message').exists()).toBe(false);
    });

    it('explains that no pipeline ran for the latest commit', () => {
      createComponent({ pipeline: null, showMissingMessage: true });

      expect(wrapper.findByTestId('missing-pipeline-message').text()).toContain(
        'No pipeline ran for the latest commit.',
      );
      expect(
        wrapper.findByTestId('missing-pipeline-message').findComponent(GlLink).attributes('href'),
      ).toBe('/help/ci/debugging.md');
      expect(wrapper.findByTestId('monitoring-pipeline-message').exists()).toBe(false);
    });

    describe('when there is no pipeline', () => {
      it('shows that it is checking the pipeline status', () => {
        createComponent({ pipeline: null });

        expect(wrapper.findByTestId('monitoring-pipeline-message').text()).toContain(
          'Checking pipeline status.',
        );
        expect(
          wrapper
            .findByTestId('monitoring-pipeline-message')
            .findComponent(GlLink)
            .attributes('href'),
        ).toBe('/help/ci/debugging.md');
      });
    });
  });
});
