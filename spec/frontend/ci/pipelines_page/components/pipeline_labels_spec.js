import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { trimText } from 'helpers/text_helper';
import PipelineLabelsComponent from '~/ci/pipelines_page/components/pipeline_labels.vue';
import { SCHEDULE_ORIGIN, API_ORIGIN, AGENT_SESSION_ORIGIN } from '~/ci/pipelines_page/constants';

const defaultPipeline = {
  id: 'gid://gitlab/Ci::Pipeline/1',
  source: 'merge_request_event',
  project: { id: 'gid://gitlab/Project/1', fullPath: 'test/test', isForked: false },
};

describe('Pipeline label component', () => {
  let wrapper;

  const findScheduledTag = () => wrapper.findByTestId('pipeline-url-scheduled');
  const findTriggeredTag = () => wrapper.findByTestId('pipeline-url-triggered');
  const findLatestTag = () => wrapper.findByTestId('pipeline-url-latest');
  const findYamlTag = () => wrapper.findByTestId('pipeline-url-yaml');
  const findStuckTag = () => wrapper.findByTestId('pipeline-url-stuck');
  const findAutoDevopsTag = () => wrapper.findByTestId('pipeline-url-autodevops');
  const findAutoDevopsTagLink = () => wrapper.findByTestId('pipeline-url-autodevops-link');
  const findDetachedTag = () => wrapper.findByTestId('pipeline-url-detached');
  const findMergedResultsTag = () => wrapper.findByTestId('pipeline-url-merged-results');
  const findBranchTag = () => wrapper.findByTestId('pipeline-url-branch');
  const findTagTag = () => wrapper.findByTestId('pipeline-url-tag');
  const findFailureTag = () => wrapper.findByTestId('pipeline-url-failure');
  const findForkTag = () => wrapper.findByTestId('pipeline-url-fork');
  const findTrainTag = () => wrapper.findByTestId('pipeline-url-train');
  const findApiTag = () => wrapper.findByTestId('pipeline-api-badge');
  const findAgentSessionTag = () => wrapper.findByTestId('pipeline-agent-session-badge');

  const createComponent = (pipeline = {}) => {
    wrapper = shallowMountExtended(PipelineLabelsComponent, {
      propsData: { pipeline: { ...defaultPipeline, ...pipeline } },
      provide: {
        pipelineSchedulesPath: 'group/project/-/schedules',
      },
    });
  };

  describe('when flags are not set', () => {
    beforeEach(() => {
      createComponent();
    });

    it('should not render tags', () => {
      expect(findStuckTag().exists()).toBe(false);
      expect(findLatestTag().exists()).toBe(false);
      expect(findYamlTag().exists()).toBe(false);
      expect(findAutoDevopsTag().exists()).toBe(false);
      expect(findFailureTag().exists()).toBe(false);
      expect(findScheduledTag().exists()).toBe(false);
      expect(findTriggeredTag().exists()).toBe(false);
      expect(findForkTag().exists()).toBe(false);
      expect(findTrainTag().exists()).toBe(false);
      expect(findMergedResultsTag().exists()).toBe(false);
      expect(findBranchTag().exists()).toBe(false);
      expect(findTagTag().exists()).toBe(false);
    });
  });

  describe('when the pipeline is stuck', () => {
    beforeEach(() => {
      createComponent({ stuck: true });
    });

    it('should render the stuck tag', () => {
      expect(findStuckTag().text()).toContain('stuck');
    });
  });

  describe('when the pipeline is the latest', () => {
    beforeEach(() => {
      createComponent({ latest: true });
    });

    it('should render latest tag', () => {
      expect(findLatestTag().text()).toContain('latest');
    });
  });

  describe('when the configuration is invalid', () => {
    beforeEach(() => {
      createComponent({ yamlErrors: true });
    });

    it('should render a yaml badge with a generic tooltip', () => {
      expect(findYamlTag().text()).toContain('yaml invalid');
      expect(findYamlTag().attributes('title')).toBe(
        'Pipeline could not be created due to CI/CD configuration problems. Validate the configuration on pipeline editor page for the full list of issues.',
      );
    });
  });

  describe('when the config source is Auto DevOps', () => {
    beforeEach(() => {
      createComponent({ configSource: 'AUTO_DEVOPS_SOURCE' });
    });

    it('should render an autodevops badge', () => {
      expect(trimText(findAutoDevopsTag().text())).toBe('Auto DevOps');

      expect(findAutoDevopsTagLink().attributes()).toMatchObject({
        href: '/help/topics/autodevops/_index.md',
        target: '_blank',
      });
    });
  });

  describe('when the pipeline is a detached pipeline', () => {
    beforeEach(() => {
      createComponent({ mergeRequestEventType: 'DETACHED' });
    });

    it('should render a detached badge', () => {
      expect(findDetachedTag().text()).toBe('merge request');
    });
  });

  describe('when pipeline has a failure reason set', () => {
    beforeEach(() => {
      createComponent({ failureReason: 'some reason' });
    });

    it('should render error badge', () => {
      expect(findFailureTag().text()).toContain('error');
      expect(findFailureTag().attributes('title')).toContain('some reason');
    });
  });

  describe('when pipeline was triggered by a schedule', () => {
    beforeEach(() => {
      createComponent({ source: SCHEDULE_ORIGIN });
    });

    it('should render scheduled badge', () => {
      expect(findScheduledTag().exists()).toBe(true);
      expect(findScheduledTag().text()).toContain('scheduled');
    });
  });

  describe('when pipeline was triggered by a trigger', () => {
    beforeEach(() => {
      createComponent({ source: 'trigger' });
    });

    it('should render triggered badge', () => {
      expect(findTriggeredTag().exists()).toBe(true);
      expect(findTriggeredTag().text()).toBe('trigger token');
    });
  });

  describe('fork badge', () => {
    describe('when the project is not a fork', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render the badge', () => {
        expect(findForkTag().exists()).toBe(false);
      });
    });

    describe('when the project is a fork', () => {
      beforeEach(() => {
        createComponent({ project: { ...defaultPipeline.project, isForked: true } });
      });

      it('renders the badge', () => {
        expect(findForkTag().text()).toBe('fork');
      });
    });
  });

  describe('when the pipeline is a merged results pipeline', () => {
    beforeEach(() => {
      createComponent({ mergeRequestEventType: 'MERGED_RESULT' });
    });

    it('should render the merged results badge', () => {
      expect(findMergedResultsTag().text()).toBe('merged results');
    });
  });

  describe('when the pipeline is not a merged results pipeline', () => {
    beforeEach(() => {
      createComponent({ mergeRequestEventType: 'DETACHED' });
    });

    it('should not render the merged results badge', () => {
      expect(findMergedResultsTag().exists()).toBe(false);
    });
  });

  describe('when the pipeline is a branch pipeline', () => {
    beforeEach(() => {
      createComponent({ type: 'branch' });
    });

    it('should render the branch badge', () => {
      expect(findBranchTag().text()).toBe('branch');
    });

    it('should not render the tag badge', () => {
      expect(findTagTag().exists()).toBe(false);
    });
  });

  describe('when the pipeline is a tag pipeline', () => {
    beforeEach(() => {
      createComponent({ type: 'tag' });
    });

    it('should not render the branch badge', () => {
      expect(findBranchTag().exists()).toBe(false);
    });

    it('should render the tag badge', () => {
      expect(findTagTag().text()).toBe('tag');
    });
  });

  describe('when the pipeline is a merge train pipeline', () => {
    beforeEach(() => {
      createComponent({ mergeRequestEventType: 'MERGE_TRAIN' });
    });

    it('should render the train badge', () => {
      expect(findTrainTag().text()).toBe('merge train');
    });

    it('should not render the merged results badge', () => {
      expect(findMergedResultsTag().exists()).toBe(false);
    });
  });

  describe('when the pipeline is not a merge train pipeline', () => {
    beforeEach(() => {
      createComponent({ mergeRequestEventType: 'MERGED_RESULT' });
    });

    it('should not render the train badge', () => {
      expect(findTrainTag().exists()).toBe(false);
    });
  });

  describe.each`
    display  | source
    ${true}  | ${API_ORIGIN}
    ${false} | ${SCHEDULE_ORIGIN}
  `('when the pipeline has a source of $source', ({ display, source }) => {
    beforeEach(() => {
      createComponent({ source });
    });

    it(`should display the api badge: ${display}`, () => {
      if (display) {
        expect(findApiTag().text()).toBe(API_ORIGIN);
      } else {
        expect(findApiTag().exists()).toBe(false);
      }
    });
  });

  describe('when the pipeline is run from agent', () => {
    beforeEach(() => {
      createComponent({ source: AGENT_SESSION_ORIGIN });
    });

    it('should render the agent session badge', () => {
      expect(findAgentSessionTag().text()).toBe('agent session');
    });
  });
});
