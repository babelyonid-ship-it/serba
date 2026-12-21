import { shallowMount } from '@vue/test-utils';
import MissingBranchComponent from '~/vue_merge_request_widget/components/states/mr_widget_missing_branch.vue';

let wrapper;

function factory(sourceBranchRemoved) {
  wrapper = shallowMount(MissingBranchComponent, {
    propsData: {
      mr: { sourceBranchRemoved },
    },
    data() {
      return { state: { sourceBranchExists: !sourceBranchRemoved } };
    },
  });
}

describe('MRWidgetMissingBranch', () => {
  describe.each`
    sourceBranchRemoved | branchName
    ${true}             | ${'source'}
    ${false}            | ${'target'}
  `('when sourceBranchRemoved is $sourceBranchRemoved', ({ sourceBranchRemoved, branchName }) => {
    beforeEach(() => {
      factory(sourceBranchRemoved);
    });

    it('should set missing branch name to the branch that is missing', () => {
      expect(wrapper.find('[data-testid="widget-content"]').text()).toContain(branchName);
    });
  });
});
