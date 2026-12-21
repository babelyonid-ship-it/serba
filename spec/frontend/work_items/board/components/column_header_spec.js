import { GlButton, GlIcon } from '@gitlab/ui';
import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import ColumnHeader from '~/work_items/board/components/column_header.vue';
import { getAdaptiveStatusColor } from '~/lib/utils/color_utils';
import { mockStatus } from '../mock_data';

jest.mock('~/lib/utils/color_utils', () => ({
  getAdaptiveStatusColor: jest.fn(() => '#89888d'),
}));

describe('ColumnHeader', () => {
  let wrapper;

  const findIcons = () => wrapper.findAllComponents(GlIcon);
  const findIconByName = (name) => findIcons().wrappers.find((icon) => icon.props('name') === name);
  const findHeading = () => wrapper.findByTestId('column-header-name');
  const findCount = () => wrapper.findByTestId('column-header-count');
  const findWeight = () => wrapper.findByTestId('column-header-weight');
  const findWeightOverLimit = () => wrapper.findByTestId('column-header-weight-over-limit');
  const findCollapseToggle = () => wrapper.findComponentByTestId('column-collapse-toggle');
  const findHeaderBar = () => wrapper.findByTestId('column-header');
  const findActionsMenu = () => wrapper.findComponentByTestId('column-actions-menu');
  const findActionItems = () => findActionsMenu().props('items');
  const findActionItem = (text) => findActionItems().find((item) => item.text === text);
  const DRAG_HANDLE_CLASS = 'js-board-column-drag-handle';
  const findCreateButton = () => wrapper.findComponentByTestId('column-create-item');

  const createComponent = ({
    props = {},
    stubs = {},
    attachTo,
    directives,
    workItemBoardTotalWeight = true,
    hasIssueWeightsFeature = true,
  } = {}) => {
    wrapper = shallowMountExtended(ColumnHeader, {
      attachTo,
      stubs,
      provide: { glFeatures: { workItemBoardTotalWeight }, hasIssueWeightsFeature },
      propsData: {
        value: mockStatus,
        decoration: { type: 'icon', name: 'status-waiting', color: '#737278' },
        count: 5,
        ...props,
      },
      directives,
    });
  };

  describe('value.name', () => {
    it('renders the value name in the heading', () => {
      createComponent();

      expect(findHeading().text()).toBe('To do');
    });
  });

  describe.each([false, true])('title tooltip with collapsed=%s', (collapsed) => {
    beforeEach(() => {
      createComponent({
        props: {
          collapsed,
          value: {
            ...mockStatus,
            name: 'A long status name that is truncated in the board header',
          },
        },
        directives: { GlTooltip: createMockDirective('gl-tooltip') },
      });
    });

    it('shows the full title on hover', () => {
      expect(findHeading().attributes('title')).toBe(
        'A long status name that is truncated in the board header',
      );
      expect(getBinding(findHeading().element, 'gl-tooltip').modifiers).toEqual({
        hover: true,
      });
    });
  });

  describe('count', () => {
    it('renders the count alongside the work-items icon', () => {
      createComponent({ props: { count: 42 } });

      expect(findCount().text()).toBe('42');
      expect(findIconByName('work-items')).not.toBeUndefined();
    });

    describe('when the count exceeds the limit', () => {
      beforeEach(() => {
        createComponent({ props: { count: 1001 } });
      });

      it('renders the limit with a plus', () => {
        expect(findCount().text()).toBe('1,000+');
      });
    });

    it('renders the exact count at the limit', () => {
      createComponent({ props: { count: 1000 } });

      expect(findCount().text()).toBe('1,000');
    });

    describe('when it is unknown', () => {
      beforeEach(() => {
        createComponent({ props: { count: null } });
      });

      it('hides the count', () => {
        expect(findCount().exists()).toBe(false);
      });
    });
  });

  describe('weight', () => {
    it('renders the total weight alongside the weight icon', () => {
      createComponent({ props: { weight: 1234 } });

      expect(findWeight().find('[aria-hidden="true"]').text()).toBe('1,234');
      expect(findIconByName('weight')).not.toBeUndefined();
    });

    it('labels the total weight for screen readers', () => {
      createComponent({ props: { weight: 8 } });

      expect(findWeight().find('.gl-sr-only').text()).toBe('Total weight: 8');
    });

    it('renders a total weight of zero', () => {
      createComponent({ props: { weight: 0 } });

      expect(findWeight().exists()).toBe(true);
    });

    describe('when the weight is unavailable', () => {
      beforeEach(() => {
        createComponent({ props: { count: 5, weight: null } });
      });

      it('hides the weight but keeps the count', () => {
        expect(findWeight().exists()).toBe(false);
        expect(findCount().exists()).toBe(true);
      });
    });

    describe('when the column is over the count limit', () => {
      const overLimit = { count: 1001, weight: null };
      const tooltip =
        "Total weight isn't calculated for more than 1,000 items. To see it, filter the board.";

      it('renders a dash in place of the total weight, alongside the weight icon', () => {
        createComponent({ props: overLimit });

        expect(findWeight().exists()).toBe(false);
        expect(findWeightOverLimit().find('[aria-hidden="true"]').text()).toBe('–');
        expect(findIconByName('weight')).not.toBeUndefined();
      });

      it('explains the dash in a tooltip that keyboard users can reach', () => {
        createComponent({
          props: overLimit,
          directives: { GlTooltip: createMockDirective('gl-tooltip') },
        });

        expect(getBinding(findWeightOverLimit().element, 'gl-tooltip')).toBeDefined();
        expect(findWeightOverLimit().attributes()).toMatchObject({ title: tooltip, tabindex: '0' });
      });

      it('explains the dash to screen readers', () => {
        createComponent({ props: overLimit });

        expect(findWeightOverLimit().find('.gl-sr-only').text()).toBe(tooltip);
      });

      describe('when collapsed', () => {
        beforeEach(() => {
          createComponent({ props: { ...overLimit, collapsed: true } });
        });

        it('lays the dash out vertically', () => {
          expect(findWeightOverLimit().attributes('style')).toContain('writing-mode: vertical-rl');
        });
      });

      describe('when weights are not licensed', () => {
        beforeEach(() => {
          createComponent({ props: overLimit, hasIssueWeightsFeature: false });
        });

        it('renders no dash', () => {
          expect(findWeightOverLimit().exists()).toBe(false);
        });
      });

      describe('when the workItemBoardTotalWeight flag is off', () => {
        beforeEach(() => {
          createComponent({ props: overLimit, workItemBoardTotalWeight: false });
        });

        it('renders no dash', () => {
          expect(findWeightOverLimit().exists()).toBe(false);
        });
      });
    });

    describe('when the totals timed out, so the count is unknown too', () => {
      beforeEach(() => {
        createComponent({ props: { count: null, weight: null } });
      });

      it('renders no dash', () => {
        expect(findWeightOverLimit().exists()).toBe(false);
      });
    });

    describe('when a column within the limit has no weight', () => {
      beforeEach(() => {
        createComponent({ props: { count: 1000, weight: null } });
      });

      it('renders no dash', () => {
        expect(findWeightOverLimit().exists()).toBe(false);
      });
    });
  });

  describe('collapse toggle', () => {
    describe('when expanded', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders a chevron-down toggle', () => {
        expect(findCollapseToggle().props('icon')).toBe('chevron-down');
        expect(findCollapseToggle().attributes('aria-expanded')).toBe('true');
      });
    });

    describe('when collapsed', () => {
      beforeEach(() => {
        createComponent({ props: { collapsed: true } });
      });

      it('renders a chevron-right toggle and hides the column actions', () => {
        expect(findCollapseToggle().props('icon')).toBe('chevron-right');
        expect(findCollapseToggle().attributes('aria-expanded')).toBe('false');
        expect(findIconByName('ellipsis_v')).toBeUndefined();
        expect(findIconByName('plus')).toBeUndefined();
      });
    });

    describe('when clicked', () => {
      beforeEach(() => {
        createComponent();
        findCollapseToggle().vm.$emit('click');
      });

      it('emits toggle-collapse', () => {
        expect(wrapper.emitted('toggle-collapse')).toHaveLength(1);
      });
    });

    it('points aria-controls at the region it expands and collapses', () => {
      createComponent({ props: { controlsId: 'board-column-body-42' } });

      expect(findCollapseToggle().attributes('aria-controls')).toBe('board-column-body-42');
    });

    describe.each`
      collapsed | label
      ${false}  | ${'Collapse To do column'}
      ${true}   | ${'Expand To do column'}
    `('when collapsed is $collapsed', ({ collapsed, label }) => {
      beforeEach(() => {
        createComponent({ props: { collapsed } });
      });

      it(`names the toggle "${label}" so it says which column it controls`, () => {
        expect(findCollapseToggle().attributes('aria-label')).toBe(label);
      });
    });

    describe('when the column name has an apostrophe', () => {
      beforeEach(() => {
        createComponent({ props: { value: { ...mockStatus, name: "Won't do" } } });
      });

      it('keeps the apostrophe as typed in the toggle name', () => {
        expect(findCollapseToggle().attributes('aria-label')).toBe("Collapse Won't do column");
      });
    });
  });

  describe('drag handle', () => {
    it('does not make the header bar a drag handle by default', () => {
      createComponent();

      expect(findHeaderBar().classes()).not.toContain(DRAG_HANDLE_CLASS);
      expect(findHeaderBar().classes()).not.toContain('gl-cursor-grab');
    });

    describe('when reorderable', () => {
      beforeEach(() => {
        createComponent({ props: { reorderable: true } });
      });

      it('turns the whole header bar into the drag handle', () => {
        expect(findHeaderBar().classes()).toContain(DRAG_HANDLE_CLASS);
        expect(findHeaderBar().classes()).toContain('gl-cursor-grab');
      });
    });

    it('keeps the header bar as the drag handle while collapsed', () => {
      createComponent({ props: { reorderable: true, collapsed: true } });

      expect(findHeaderBar().classes()).toContain(DRAG_HANDLE_CLASS);
    });
  });

  describe('actions menu', () => {
    describe('when the column can neither be hidden nor reordered', () => {
      beforeEach(() => {
        createComponent();
      });

      it('is not rendered', () => {
        expect(findActionsMenu().exists()).toBe(false);
      });
    });

    it('is not rendered while the column is collapsed', () => {
      createComponent({ props: { canHide: true, reorderable: true, collapsed: true } });

      expect(findActionsMenu().exists()).toBe(false);
    });

    describe('when the column can be hidden and reordered', () => {
      beforeEach(() => {
        createComponent({
          props: { canHide: true, reorderable: true, canMoveLeft: true, canMoveRight: true },
        });
      });

      it('renders Hide list above the move items', () => {
        expect(findActionsMenu().exists()).toBe(true);
        expect(findActionItems().map((item) => item.text)).toEqual([
          'Hide list',
          'Move left',
          'Move right',
        ]);
      });
    });

    describe('when the column cannot be reordered', () => {
      beforeEach(() => {
        createComponent({ props: { canHide: true } });
      });

      it('renders only Hide list', () => {
        expect(findActionItems().map((item) => item.text)).toEqual(['Hide list']);
      });
    });

    describe('when the column cannot be hidden', () => {
      beforeEach(() => {
        createComponent({ props: { reorderable: true, canMoveLeft: true, canMoveRight: true } });
      });

      it('renders only the move items', () => {
        expect(findActionItems().map((item) => item.text)).toEqual(['Move left', 'Move right']);
      });
    });

    describe('when Hide list is actioned', () => {
      beforeEach(() => {
        createComponent({ props: { canHide: true, reorderable: true } });
        findActionItem('Hide list').action();
      });

      it('emits hide-column', () => {
        expect(wrapper.emitted('hide-column')).toEqual([[]]);
      });
    });

    it('hides Move left on the first column and Move right on the last', () => {
      createComponent({ props: { reorderable: true, canMoveLeft: false, canMoveRight: true } });

      expect(findActionItems().map((item) => item.text)).toEqual(['Move right']);
    });

    it('hides Move right on the last column and Move left on the first', () => {
      createComponent({ props: { reorderable: true, canMoveLeft: true, canMoveRight: false } });

      expect(findActionItems().map((item) => item.text)).toEqual(['Move left']);
    });

    describe('when an item is actioned', () => {
      beforeEach(() => {
        createComponent({ props: { reorderable: true, canMoveLeft: true, canMoveRight: true } });
        findActionItem('Move left').action();
        findActionItem('Move right').action();
      });

      it('emits move-column with a -1/+1 delta', () => {
        expect(wrapper.emitted('move-column')).toEqual([[-1], [1]]);
      });
    });
  });

  describe('create item button', () => {
    describe('when canCreateWorkItem is true and the column is expanded', () => {
      beforeEach(() => {
        createComponent({ props: { canCreateWorkItem: true } });
      });

      it('renders a plus button', () => {
        expect(findCreateButton().exists()).toBe(true);
        expect(findCreateButton().props('icon')).toBe('plus');
      });
    });

    describe('when the column is collapsed', () => {
      beforeEach(() => {
        createComponent({ props: { canCreateWorkItem: true, collapsed: true } });
      });

      it('is hidden', () => {
        expect(findCreateButton().exists()).toBe(false);
      });
    });

    describe('when clicked', () => {
      beforeEach(() => {
        createComponent({ props: { canCreateWorkItem: true } });
        findCreateButton().vm.$emit('click');
      });

      it('emits create-item', () => {
        expect(wrapper.emitted('create-item')).toHaveLength(1);
      });
    });

    describe('when focusCreateButton turns on', () => {
      beforeEach(async () => {
        createComponent({
          props: { canCreateWorkItem: true },
          stubs: { GlButton },
          attachTo: document.body,
        });
        await wrapper.setProps({ focusCreateButton: true });
        await nextTick();
      });

      it('focuses the create button', () => {
        expect(document.activeElement).toBe(findCreateButton().element);
      });
    });

    describe('when focusCreateButton turns off', () => {
      beforeEach(async () => {
        createComponent({
          props: { canCreateWorkItem: true, focusCreateButton: true },
          stubs: { GlButton },
          attachTo: document.body,
        });
        await wrapper.setProps({ focusCreateButton: false });
        await nextTick();
      });

      it('does not move focus', () => {
        expect(document.activeElement).toBe(document.body);
      });
    });
  });

  describe('vertical layout when collapsed', () => {
    beforeEach(() => {
      createComponent({ props: { collapsed: true, weight: 8 } });
    });

    it('lays the title, count and weight out vertically', () => {
      expect(findHeading().attributes('style')).toContain('writing-mode: vertical-rl');
      expect(findCount().attributes('style')).toContain('writing-mode: vertical-rl');
      expect(findWeight().attributes('style')).toContain('writing-mode: vertical-rl');
    });

    it('rotates the status, count and weight icons to match the vertical text', () => {
      expect(findIconByName('status-waiting').classes()).toContain('gl-rotate-90');
      expect(findIconByName('work-items').classes()).toContain('gl-rotate-90');
      expect(findIconByName('weight').classes()).toContain('gl-rotate-90');
    });
  });

  describe('icon decoration', () => {
    describe('when the decoration is an icon with a name', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders an icon with the decoration name', () => {
        expect(findIconByName('status-waiting')).not.toBeUndefined();
      });

      it('passes the adaptive color as inline style', () => {
        expect(getAdaptiveStatusColor).toHaveBeenCalledWith('#737278');
        expect(findIconByName('status-waiting').element.style.color).toBe('rgb(137, 136, 141)');
      });
    });

    describe('when the decoration has no color', () => {
      it('renders the icon without an inline color style', () => {
        createComponent({
          props: { decoration: { type: 'icon', name: 'status-waiting', color: null } },
        });

        expect(findIconByName('status-waiting').element.style.color).toBe('');
      });
    });

    describe('when the decoration type is not "icon"', () => {
      it('does not render an icon', () => {
        createComponent({ props: { decoration: { type: 'none' } } });

        expect(findIconByName('status-waiting')).toBeUndefined();
      });
    });

    describe('when the decoration name is empty', () => {
      it('does not render an icon', () => {
        createComponent({ props: { decoration: { type: 'icon', name: '' } } });

        expect(findIconByName('status-waiting')).toBeUndefined();
      });
    });
  });
});
