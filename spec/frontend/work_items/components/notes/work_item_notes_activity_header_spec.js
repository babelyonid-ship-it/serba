import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { ASC } from '~/notes/constants';
import WorkItemNotesActivityHeader from '~/work_items/components/notes/work_item_notes_activity_header.vue';
import { WORK_ITEM_NOTES_FILTER_ONLY_HISTORY } from '~/work_items/constants';

describe('WorkItemNotesActivityHeader component', () => {
  let wrapper;

  const findActivityLabelH2Heading = () => wrapper.find('h2');
  const findActivityLabelH3Heading = () => wrapper.find('h3');
  const findActivityFilterDropdown = () => wrapper.findComponentByTestId('work-item-filter');
  const findActivitySortDropdown = () => wrapper.findComponentByTestId('work-item-sort');

  const createComponent = ({ useH2 = false } = {}) => {
    wrapper = shallowMountExtended(WorkItemNotesActivityHeader, {
      propsData: {
        disableActivityFilterSort: false,
        useH2,
        workItemId: 'gid://gitlab/WorkItem/123',
        workItemType: 'Task',
      },
    });
  };

  it('renders Activity heading', () => {
    createComponent();

    expect(findActivityLabelH3Heading().text()).toBe('Activity');
  });

  it('renders an h3 heading by default', () => {
    createComponent();

    expect(findActivityLabelH3Heading().exists()).toBe(true);
    expect(findActivityLabelH2Heading().exists()).toBe(false);
  });

  describe('when useH2=true', () => {
    beforeEach(() => {
      createComponent({ useH2: true });
    });

    it('renders an h2 heading', () => {
      expect(findActivityLabelH2Heading().exists()).toBe(true);
      expect(findActivityLabelH3Heading().exists()).toBe(false);
    });
  });

  it('Should have Activity filtering dropdown', () => {
    createComponent();

    expect(findActivityFilterDropdown().exists()).toBe(true);
  });

  it('Should have Activity sorting dropdown', () => {
    createComponent();

    expect(findActivitySortDropdown().exists()).toBe(true);
  });

  describe('Activity Filter', () => {
    describe('when filtering discussions', () => {
      beforeEach(() => {
        createComponent();

        findActivityFilterDropdown().vm.$emit('select', WORK_ITEM_NOTES_FILTER_ONLY_HISTORY);
      });

      it('emits `change-filter`', () => {
        expect(wrapper.emitted('change-filter')).toEqual([[WORK_ITEM_NOTES_FILTER_ONLY_HISTORY]]);
      });
    });
  });

  describe('Activity Sorting', () => {
    describe('when sorting discussions/activity', () => {
      beforeEach(() => {
        createComponent();

        findActivitySortDropdown().vm.$emit('select', ASC);
      });

      it('emits `change-sort`', () => {
        expect(wrapper.emitted('change-sort')).toEqual([[ASC]]);
      });
    });
  });
});
