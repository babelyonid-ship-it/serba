import { shallowMount } from '@vue/test-utils';
import RebaseConfirmationDialog from '~/vue_merge_request_widget/components/states/rebase_confirmation_dialog.vue';
import { trimText } from 'helpers/text_helper';

describe('RebaseConfirmationDialog', () => {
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

  const createComponent = (props = {}) => {
    wrapper = shallowMount(RebaseConfirmationDialog, {
      propsData: {
        visible: true,
        ...props,
      },
      stubs: {
        GlModal,
      },
      attachTo: document.body,
    });
  };

  const findModal = () => wrapper.findComponent(GlModal);
  const findRebaseBtn = () => wrapper.findComponent('[data-testid="confirm-rebase"]');
  const findCancelBtn = () => wrapper.findComponent('[data-testid="rebase-cancel-btn"]');

  beforeEach(() => {
    createComponent();
  });

  afterEach(() => {
    mockModalHide.mockReset();
  });

  it('renders rebase confirmation text', () => {
    expect(trimText(wrapper.text())).toContain(
      'This will rebase all commits from the source branch onto the target branch.',
    );
  });

  describe('when rebase button is clicked', () => {
    beforeEach(() => {
      findRebaseBtn().vm.$emit('click');
    });

    it('emits rebaseConfirmed', () => {
      expect(wrapper.emitted('rebase-confirmed')).toHaveLength(1);
    });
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
});
