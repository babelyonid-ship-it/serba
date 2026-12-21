import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import WorkItemRolledUpCount from '~/work_items/components/work_item_links/work_item_rolled_up_count.vue';
import WorkItemRolledUpCountInfo from '~/work_items/components/work_item_links/work_item_rolled_up_count_info.vue';
import { mockRolledUpCountsByType } from 'jest/work_items/mock_data';

describe('Work Item rolled up count', () => {
  let wrapper;

  const createComponent = ({
    infoType = 'badge',
    rolledUpCountsByType = mockRolledUpCountsByType,
    hideCountWhenZero = false,
  } = {}) => {
    wrapper = shallowMountExtended(WorkItemRolledUpCount, {
      propsData: {
        infoType,
        rolledUpCountsByType,
        hideCountWhenZero,
      },
    });
  };

  const findRolledUpCountWrapper = () => wrapper.findByTestId('work-item-rolled-up-count-wrapper');
  const findRolledUpCountBadgeView = () => wrapper.findByTestId('work-item-rolled-up-badge-count');
  const findRolledUpCountDetailedView = () =>
    wrapper.findByTestId('work-item-rolled-up-detailed-count');
  const findBadgePopover = () => wrapper.findByTestId('badge-popover');
  const findDetailedPopover = () => wrapper.findByTestId('detailed-popover');
  const findBadgePopoverWarning = () => wrapper.findByTestId('badge-warning');
  const findBadgePopoverRolledUpCountInfo = () =>
    findBadgePopover().findComponent(WorkItemRolledUpCountInfo);
  const findDetailedPopoverRolledUpCountInfo = () =>
    findDetailedPopover().findComponent(WorkItemRolledUpCountInfo);

  describe('Default', () => {
    it('renders count in `badge` view by default', () => {
      createComponent();

      expect(findRolledUpCountBadgeView().exists()).toBe(true);
      expect(findRolledUpCountDetailedView().exists()).toBe(false);
    });

    describe('when passed appropriate props', () => {
      beforeEach(() => {
        createComponent({ infoType: 'detailed' });
      });

      it('renders count in `detailed` view', () => {
        expect(findRolledUpCountBadgeView().exists()).toBe(false);
        expect(findRolledUpCountDetailedView().exists()).toBe(true);
      });
    });
  });

  describe('badge view', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the badge popover', () => {
      expect(findBadgePopover().exists()).toBe(true);
    });

    it('renders the rolled up count info component', () => {
      expect(findBadgePopoverRolledUpCountInfo().exists()).toBe(true);
    });

    it('renders the default badge popover warning with rolled up counts in header', () => {
      expect(findBadgePopoverWarning().exists()).toBe(true);
      expect(findBadgePopoverWarning().text()).toBe(
        'Roll up totals may reflect child items you don’t have access to.',
      );
    });
  });

  describe('when the rolled up count is zero', () => {
    beforeEach(() => {
      createComponent({ rolledUpCountsByType: [] });
    });

    it('shows a different badge popover warning', () => {
      expect(findBadgePopoverWarning().exists()).toBe(true);
      expect(findBadgePopoverWarning().text()).toBe('No child items are currently assigned.');
    });
  });

  describe('detailed view', () => {
    beforeEach(() => {
      createComponent({ infoType: 'detailed' });
    });

    it('renders the detailed info popover', () => {
      expect(findDetailedPopover().exists()).toBe(true);
    });

    it('renders the rolled up count info component and not badge popover info component', () => {
      expect(findDetailedPopoverRolledUpCountInfo().exists()).toBe(true);
    });
  });

  describe.each`
    hideCount | wrapperVisible | shouldRender
    ${false}  | ${true}        | ${'renders'}
    ${true}   | ${false}       | ${'does not render'}
  `(
    'when total count is zero and `hideCountWhenZero` is $hideCount',
    ({ hideCount, wrapperVisible, shouldRender }) => {
      beforeEach(() => {
        createComponent({
          rolledUpCountsByType: [
            {
              countsByState: {
                all: 0,
                closed: 0,
                __typename: 'WorkItemStateCountsType',
              },
              workItemType: {
                id: 'gid://gitlab/WorkItems::Type/5',
                name: 'Task',
                iconName: 'work-item-task',
                __typename: 'WorkItemType',
              },
              __typename: 'WorkItemTypeCountsByState',
            },
          ],
          hideCountWhenZero: hideCount,
        });
      });

      it(`${shouldRender} the wrapper`, () => {
        expect(findRolledUpCountWrapper().exists()).toBe(wrapperVisible);
      });
    },
  );
});
