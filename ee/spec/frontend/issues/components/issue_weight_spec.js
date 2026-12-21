import { shallowMount } from '@vue/test-utils';
import IssueWeight from 'ee_component/issues/components/issue_weight.vue';
import WorkItemAttribute from '~/vue_shared/components/work_item_attribute.vue';

function mountIssueWeight(propsData) {
  return shallowMount(IssueWeight, {
    propsData,
  });
}

describe('IssueWeight', () => {
  let wrapper;
  const findWorkItemAttribute = () => wrapper.findComponent(WorkItemAttribute);

  describe('weight text', () => {
    describe('when weight is 0', () => {
      beforeEach(() => {
        wrapper = mountIssueWeight({
          weight: 0,
        });
      });

      it('shows 0', () => {
        expect(findWorkItemAttribute().props('title')).toBe('0');
      });
    });

    describe('when weight is 5', () => {
      beforeEach(() => {
        wrapper = mountIssueWeight({
          weight: 5,
        });
      });

      it('shows 5', () => {
        expect(findWorkItemAttribute().props('title')).toBe('5');
      });
    });
  });

  it('renders a button', () => {
    wrapper = mountIssueWeight({
      weight: 2,
    });

    expect(findWorkItemAttribute().props('wrapperComponent')).toBe('button');
  });
});
