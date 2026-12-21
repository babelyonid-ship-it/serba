import { shallowMount } from '@vue/test-utils';
import MergeTrainFailedPipelineConfirmationDialog from 'ee/vue_merge_request_widget/components/merge_train_failed_pipeline_confirmation_dialog.vue';
import { trimText } from 'helpers/text_helper';

describe('MergeTrainFailedPipelineConfirmationDialog', () => {
  let wrapper;

  const hideDropdown = jest.fn();

  const GlModal = {
    template: `
      <div>
        <slot></slot>
        <slot name="modal-footer"></slot>
      </div>
    `,
    methods: {
      hide: hideDropdown,
    },
  };

  const createComponent = () => {
    wrapper = shallowMount(MergeTrainFailedPipelineConfirmationDialog, {
      propsData: {
        visible: true,
      },
      stubs: {
        GlModal,
      },
      attachTo: document.body,
    });
  };

  const findModal = () => wrapper.findComponent(GlModal);
  const findStartMergeTrainBtn = () => wrapper.findComponent('[data-testid="start-merge-train"]');
  const findCancelBtn = () => wrapper.findComponent({ ref: 'cancelButton' });

  beforeEach(() => {
    createComponent();
  });

  it('should render informational text explaining why merging immediately can be dangerous', () => {
    expect(trimText(wrapper.text())).toContain(
      'The latest pipeline failed for this merge request. Do you still want to merge?',
    );
  });

  it('should emit the start-merge-train event', () => {
    findStartMergeTrainBtn().vm.$emit('click');

    expect(wrapper.emitted('start-merge-train')).toHaveLength(1);
  });

  describe('when the cancel button is clicked', () => {
    beforeEach(() => {
      findCancelBtn().vm.$emit('click');
    });

    it('should emit cancel and call hide', () => {
      expect(wrapper.emitted('cancel')).toHaveLength(1);
      expect(hideDropdown).toHaveBeenCalled();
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
      findCancelBtn().element.focus = jest.fn();

      findModal().vm.$emit('shown');
    });

    it('will focus the cancel button', () => {
      expect(findCancelBtn().element.focus).toHaveBeenCalled();
    });
  });
});
