import { GlEmptyState, GlModal, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import WorkItemTestCaseModal from '~/work_items/components/work_item_test_case_modal.vue';

describe('WorkItemTestCaseModal', () => {
  let wrapper;

  const createComponent = () => {
    wrapper = shallowMountExtended(WorkItemTestCaseModal, {
      stubs: { GlSprintf },
    });
  };

  const findModal = () => wrapper.findComponent(GlModal);
  const findEmptyState = () => wrapper.findComponent(GlEmptyState);

  beforeEach(() => {
    createComponent();
  });

  it('renders a visible modal', () => {
    expect(findModal().props()).toMatchObject({
      modalId: 'work-item-test-case-modal',
      size: 'sm',
      visible: true,
      ariaLabel: 'A new experience for test cases',
    });
    expect(findModal().attributes('hide-footer')).toBe('');
  });

  it('renders the empty state with the migration message', () => {
    expect(findEmptyState().props('title')).toBe('A new experience for test cases');
    expect(findEmptyState().text()).toContain('Test cases are now work items');
  });

  describe('when the modal is hidden', () => {
    beforeEach(() => {
      findModal().vm.$emit('hide');
    });

    it('emits `hide`', () => {
      expect(wrapper.emitted('hide')).toEqual([[]]);
    });
  });
});
