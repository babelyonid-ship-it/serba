import { GlModal } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import HeaderActions from '~/ci/pipeline_details/header/components/header_actions.vue';
import { BUTTON_TOOLTIP_RETRY, BUTTON_TOOLTIP_CANCEL, BUTTON_TOOLTIP_DELETE } from '~/ci/constants';
import {
  pipelineHeaderRunning,
  pipelineHeaderRunningNoPermissions,
  pipelineHeaderFailed,
  pipelineHeaderFailedNoPermissions,
} from '../../mock_data';

describe('Header actions', () => {
  let wrapper;
  let glModalDirective;

  const findModal = () => wrapper.findComponent(GlModal);
  const findRetryButton = () => wrapper.findComponentByTestId('retry-pipeline');
  const findCancelButton = () => wrapper.findComponentByTestId('cancel-pipeline');
  const findDeleteButton = () => wrapper.findComponentByTestId('delete-pipeline');

  const defaultProps = {
    isRetrying: false,
    isCanceling: false,
    isDeleting: false,
  };

  const createComponent = (props, slots = {}) => {
    glModalDirective = jest.fn();

    wrapper = shallowMountExtended(HeaderActions, {
      propsData: {
        ...props,
        ...defaultProps,
      },
      slots,
      directives: {
        glModal: {
          bind(_, { value }) {
            glModalDirective(value);
          },
        },
      },
    });
  };

  describe('order', () => {
    const failedPipeline = pipelineHeaderFailed.data.project.pipeline;
    const retryableAndCancelablePipeline = {
      ...failedPipeline,
      cancelable: true,
      userPermissions: { ...failedPipeline.userPermissions, cancelPipeline: true },
    };
    const testIds = ['retry-pipeline', 'cancel-pipeline', 'slot-content', 'delete-pipeline'];

    it.each`
      description                   | pipeline                                       | expected
      ${'retryable'}                | ${failedPipeline}                              | ${['retry-pipeline', 'slot-content', 'delete-pipeline']}
      ${'cancelable'}               | ${pipelineHeaderRunning.data.project.pipeline} | ${['cancel-pipeline', 'slot-content', 'delete-pipeline']}
      ${'retryable and cancelable'} | ${retryableAndCancelablePipeline}              | ${['retry-pipeline', 'cancel-pipeline', 'slot-content', 'delete-pipeline']}
    `(
      'renders slot content before delete for a $description pipeline',
      ({ pipeline, expected }) => {
        createComponent({ pipeline }, { default: '<span data-testid="slot-content"></span>' });

        const order = wrapper
          .findAll('[data-testid]')
          .wrappers.map((el) => el.attributes('data-testid'))
          .filter((id) => testIds.includes(id));

        expect(order).toEqual(expected);
      },
    );
  });

  describe('confirmation modal', () => {
    describe('when delete button is clicked', () => {
      beforeEach(() => {
        createComponent({ pipeline: pipelineHeaderFailed.data.project.pipeline });

        findDeleteButton().vm.$emit('click');
      });

      it('should display modal', () => {
        expect(findModal().props('modalId')).toBe('pipeline-delete-modal');
        expect(glModalDirective).toHaveBeenCalledWith('pipeline-delete-modal');
      });
    });
  });

  describe('events', () => {
    it('emits the cancel-pipeline event', () => {
      createComponent({ pipeline: pipelineHeaderRunning.data.project.pipeline });

      findCancelButton().vm.$emit('click');

      expect(wrapper.emitted()).toEqual({
        'cancel-pipeline': [[pipelineHeaderRunning.data.project.pipeline.id]],
      });
    });

    it('emits the delete-pipeline event', () => {
      createComponent({ pipeline: pipelineHeaderFailed.data.project.pipeline });

      findModal().vm.$emit('primary');

      expect(wrapper.emitted()).toEqual({
        'delete-pipeline': [[pipelineHeaderFailed.data.project.pipeline.id]],
      });
    });

    it('emits the retry-pipeline event', () => {
      createComponent({ pipeline: pipelineHeaderFailed.data.project.pipeline });

      findRetryButton().vm.$emit('click');

      expect(wrapper.emitted()).toEqual({
        'retry-pipeline': [[pipelineHeaderFailed.data.project.pipeline.id]],
      });
    });
  });

  describe('tooltips', () => {
    it('displays retry and delete tooltip', () => {
      createComponent({ pipeline: pipelineHeaderFailed.data.project.pipeline });

      expect(findRetryButton().attributes('title')).toBe(BUTTON_TOOLTIP_RETRY);
      expect(findDeleteButton().attributes('title')).toBe(BUTTON_TOOLTIP_DELETE);
    });

    it('displays cancel tooltip', () => {
      createComponent({ pipeline: pipelineHeaderRunning.data.project.pipeline });

      expect(findCancelButton().attributes('title')).toBe(BUTTON_TOOLTIP_CANCEL);
    });
  });

  describe('permissions', () => {
    it('cancel button is not visible', () => {
      createComponent({ pipeline: pipelineHeaderRunningNoPermissions.data.project.pipeline });

      expect(findCancelButton().exists()).toBe(false);
    });

    it('retry button and delete button are not visible', () => {
      createComponent({ pipeline: pipelineHeaderFailedNoPermissions.data.project.pipeline });

      expect(findRetryButton().exists()).toBe(false);
      expect(findDeleteButton().exists()).toBe(false);
    });
  });
});
