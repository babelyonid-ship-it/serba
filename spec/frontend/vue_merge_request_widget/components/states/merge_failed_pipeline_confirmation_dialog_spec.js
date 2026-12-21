import { nextTick } from 'vue';
import { shallowMount } from '@vue/test-utils';
import {
  HTTP_STATUS_UNAUTHORIZED,
  HTTP_STATUS_INTERNAL_SERVER_ERROR,
} from '@gitlab/frontend-utils';
import waitForPromises from 'helpers/wait_for_promises';
import Api from '~/api';
import { createAlert } from '~/alert';
import MergeFailedPipelineConfirmationDialog from '~/vue_merge_request_widget/components/states/merge_failed_pipeline_confirmation_dialog.vue';
import { trimText } from 'helpers/text_helper';

jest.mock('~/alert');
jest.mock('~/api');

describe('MergeFailedPipelineConfirmationDialog', () => {
  const mockModalHide = jest.fn();

  let wrapper;

  const GlModal = {
    template: `
      <div>
        <slot></slot>
        <slot name="modal-footer"></slot>
      </div>
    `,
    methods: {
      hide: mockModalHide,
    },
  };

  const createComponent = () => {
    wrapper = shallowMount(MergeFailedPipelineConfirmationDialog, {
      propsData: {
        visible: true,
        targetProjectId: 1,
        iid: 1,
      },
      stubs: {
        GlModal,
      },
      attachTo: document.body,
    });
  };

  const findModal = () => wrapper.findComponent(GlModal);
  const findMergeBtn = () => wrapper.findComponent('[data-testid="merge-unverified-changes"]');
  const findCancelBtn = () => wrapper.findComponent('[data-testid="merge-cancel-btn"]');
  const findRunPipelineButton = () => wrapper.findComponent('[data-testid="run-pipeline-button"]');

  beforeEach(() => {
    createComponent();
  });

  afterEach(() => {
    mockModalHide.mockReset();
  });

  it('should render informational text explaining why merging immediately can be dangerous', () => {
    expect(trimText(wrapper.text())).toContain(
      'The merge checks are incomplete because the latest pipeline failed, the pipeline status cannot be verified, or the merge request target branch was changed. You should run a new pipeline before merging.',
    );
  });

  it('should emit the merge-with-failed-pipeline event', () => {
    findMergeBtn().vm.$emit('click');

    expect(wrapper.emitted('merge-with-failed-pipeline')).toHaveLength(1);
  });

  describe('when the cancel button is clicked', () => {
    beforeEach(() => {
      findCancelBtn().vm.$emit('click');
    });

    it('should emit cancel and call hide', () => {
      expect(wrapper.emitted('cancel')).toHaveLength(1);
      expect(mockModalHide).toHaveBeenCalled();
    });
  });

  describe('when the hide event is emitted', () => {
    beforeEach(() => {
      findModal().vm.$emit('hide');
    });

    it('should emit cancel', () => {
      expect(wrapper.emitted('cancel')).toHaveLength(1);
    });
  });

  describe('when modal is shown', () => {
    beforeEach(() => {
      jest.spyOn(findCancelBtn().element, 'focus');

      findModal().vm.$emit('shown');
    });

    it('will focus the cancel button', () => {
      expect(findCancelBtn().element.focus).toHaveBeenCalled();
    });
  });

  it('calls postMergeRequestPipeline API method', async () => {
    findRunPipelineButton().vm.$emit('click');

    await nextTick();

    expect(findRunPipelineButton().props('loading')).toBe(true);
    expect(Api.postMergeRequestPipeline).toHaveBeenCalledWith(1, { mergeRequestId: 1 });
  });

  describe('when API call fails', () => {
    describe('when user has permission to create a pipeline', () => {
      beforeEach(() => {
        Api.postMergeRequestPipeline.mockRejectedValue({
          response: { status: HTTP_STATUS_INTERNAL_SERVER_ERROR },
        });
      });

      it('returns loading state on button to default state', async () => {
        findRunPipelineButton().vm.$emit('click');

        await waitForPromises();

        expect(findRunPipelineButton().props('loading')).toBe(false);
      });

      it('creates a new alert', async () => {
        findRunPipelineButton().vm.$emit('click');

        await waitForPromises();

        expect(createAlert).toHaveBeenCalledWith({
          message: 'An error occurred while trying to run a new pipeline for this merge request.',
          primaryButton: {
            link: '/help/ci/pipelines/merge_request_pipelines.md',
            text: 'Learn more',
          },
        });
      });
    });

    describe('when user does not have permission to create a pipeline', () => {
      beforeEach(() => {
        Api.postMergeRequestPipeline.mockRejectedValue({
          response: { status: HTTP_STATUS_UNAUTHORIZED },
        });
      });

      it('creates a new alert', async () => {
        findRunPipelineButton().vm.$emit('click');

        await waitForPromises();

        expect(createAlert).toHaveBeenCalledWith({
          message: 'You do not have permission to run a pipeline on this branch.',
          primaryButton: {
            link: '/help/ci/pipelines/merge_request_pipelines.md',
            text: 'Learn more',
          },
        });
      });
    });
  });
});
