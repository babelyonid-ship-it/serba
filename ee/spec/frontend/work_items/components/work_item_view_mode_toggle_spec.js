import { GlButtonGroup } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { useFakeDate } from 'helpers/fake_date';
import { makeMockUserCalloutDismisser } from 'helpers/mock_user_callout_dismisser';
import { VIEW_MODE_LIST, VIEW_MODE_BOARD, VIEW_MODE_TABLE } from '~/work_items/constants';
import WorkItemViewModeToggle from '~/work_items/components/work_item_view_mode_toggle.vue';
import WorkItemBoardViewPopover from '~/work_items/components/work_item_board_view_popover.vue';

// Pin this to the EE view modes regardless of which alias environment the suite runs under
// — the CE/EE difference itself is covered by view_modes_spec.js.
jest.mock('ee_else_ce/work_items/view_modes', () => jest.requireActual('ee/work_items/view_modes'));

describe('WorkItemViewModeToggle (EE)', () => {
  let wrapper;

  const findToggles = () => wrapper.findAllComponents(GlButtonGroup);
  const findIconButton = (viewMode) => wrapper.findComponentByTestId(`view-mode-icon-${viewMode}`);

  const createComponent = ({ props = {}, provide = {}, dismisserProps = {} } = {}) => {
    wrapper = shallowMountExtended(WorkItemViewModeToggle, {
      propsData: {
        viewMode: VIEW_MODE_LIST,
        isBoardEnabled: true,
        ...props,
      },
      provide: {
        glFeatures: {},
        ...provide,
      },
      stubs: {
        UserCalloutDismisser: makeMockUserCalloutDismisser(dismisserProps),
      },
    });
  };

  describe('when the board is enabled', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the list and board icons', () => {
      expect(findToggles()).toHaveLength(1);
      expect(findIconButton(VIEW_MODE_LIST).exists()).toBe(true);
      expect(findIconButton(VIEW_MODE_BOARD).exists()).toBe(true);
      expect(findIconButton(VIEW_MODE_TABLE).exists()).toBe(false);
    });
  });

  it('renders a board icon button labelled for assistive tech', () => {
    createComponent();

    expect(findIconButton(VIEW_MODE_BOARD).props('icon')).toBe('columns');
    expect(findIconButton(VIEW_MODE_BOARD).attributes('aria-label')).toBe('Board');
    expect(findIconButton(VIEW_MODE_BOARD).attributes('title')).toBe('Board');
  });

  it('renders a list icon button labelled for assistive tech', () => {
    createComponent();

    expect(findIconButton(VIEW_MODE_LIST).props('icon')).toBe('rows');
    expect(findIconButton(VIEW_MODE_LIST).attributes('aria-label')).toBe('List');
    expect(findIconButton(VIEW_MODE_LIST).attributes('title')).toBe('List');
  });

  it('renders no visible text', () => {
    createComponent();

    expect(findToggles().at(0).text()).toBe('');
  });

  describe.each`
    viewMode           | otherMode
    ${VIEW_MODE_LIST}  | ${VIEW_MODE_BOARD}
    ${VIEW_MODE_BOARD} | ${VIEW_MODE_LIST}
  `('when $viewMode is active', ({ viewMode, otherMode }) => {
    beforeEach(() => {
      createComponent({ props: { viewMode } });
    });

    it('selects only the active button', () => {
      expect(findIconButton(viewMode).props('selected')).toBe(true);
      expect(findIconButton(viewMode).attributes('aria-pressed')).toBe('true');
      expect(findIconButton(otherMode).props('selected')).toBe(false);
      expect(findIconButton(otherMode).attributes('aria-pressed')).toBe('false');
    });
  });

  describe.each`
    from               | to
    ${VIEW_MODE_LIST}  | ${VIEW_MODE_BOARD}
    ${VIEW_MODE_BOARD} | ${VIEW_MODE_LIST}
  `('when switching from $from to $to', ({ from, to }) => {
    beforeEach(() => {
      createComponent({ props: { viewMode: from } });

      findIconButton(to).vm.$emit('click');
    });

    it('emits toggle-view-mode', () => {
      expect(wrapper.emitted('toggle-view-mode')).toEqual([[to]]);
    });
  });

  describe('when the board is not enabled', () => {
    beforeEach(() => {
      createComponent({ props: { isBoardEnabled: false } });
    });

    it('omits the board button', () => {
      expect(findToggles()).toHaveLength(0);
    });
  });

  describe('when planningViewTable is also enabled', () => {
    beforeEach(() => {
      createComponent({ provide: { glFeatures: { planningViewTable: true } } });
    });

    it('renders list, board and table buttons', () => {
      expect(findIconButton(VIEW_MODE_LIST).exists()).toBe(true);
      expect(findIconButton(VIEW_MODE_BOARD).exists()).toBe(true);
      expect(findIconButton(VIEW_MODE_TABLE).exists()).toBe(true);
    });

    describe('when the board is not enabled', () => {
      beforeEach(() => {
        createComponent({
          props: { isBoardEnabled: false },
          provide: { glFeatures: { planningViewTable: true } },
        });
      });

      it('omits the board button', () => {
        expect(findToggles()).toHaveLength(1);
        expect(findIconButton(VIEW_MODE_BOARD).exists()).toBe(false);
        expect(findIconButton(VIEW_MODE_TABLE).exists()).toBe(true);
      });
    });
  });

  describe('board view popover', () => {
    useFakeDate(2026, 10, 19);

    const findHotspot = () => wrapper.findByTestId('board-view-hotspot');
    const findPopovers = () => wrapper.findAllComponents(WorkItemBoardViewPopover);

    it('is hidden by default', () => {
      createComponent();

      expect(findHotspot().exists()).toBe(false);
      expect(findPopovers()).toHaveLength(0);
    });

    it('renders the hotspot and a popover for the board button', () => {
      createComponent({ props: { showBoardPopover: true } });

      expect(findHotspot().exists()).toBe(true);
      expect(findPopovers()).toHaveLength(1);
      expect(findPopovers().at(0).props('target')()).toBe(findIconButton(VIEW_MODE_BOARD).element);
    });

    describe.each`
      scenario                       | props                                                    | dismisserProps
      ${'the board is not enabled'}  | ${{ showBoardPopover: true, isBoardEnabled: false }}     | ${{}}
      ${'the callout was dismissed'} | ${{ showBoardPopover: true }}                            | ${{ shouldShowCallout: false }}
      ${'the board view is active'}  | ${{ showBoardPopover: true, viewMode: VIEW_MODE_BOARD }} | ${{}}
    `('when $scenario', ({ props, dismisserProps }) => {
      beforeEach(() => {
        createComponent({ props, dismisserProps });
      });

      it('is hidden', () => {
        expect(findHotspot().exists()).toBe(false);
        expect(findPopovers()).toHaveLength(0);
      });
    });

    describe('when the board view is already active', () => {
      let dismiss;

      beforeEach(() => {
        dismiss = jest.fn();
        createComponent({
          props: { showBoardPopover: true, viewMode: VIEW_MODE_BOARD },
          dismisserProps: { dismiss },
        });
      });

      it('does not dismiss the callout', () => {
        expect(dismiss).not.toHaveBeenCalled();
      });
    });

    describe('when the board button is clicked', () => {
      let dismiss;

      beforeEach(() => {
        dismiss = jest.fn();
        createComponent({ props: { showBoardPopover: true }, dismisserProps: { dismiss } });
        findIconButton(VIEW_MODE_BOARD).vm.$emit('click');
      });

      it('dismisses the callout and emits', () => {
        expect(dismiss).toHaveBeenCalledTimes(1);
        expect(wrapper.emitted('toggle-view-mode')).toEqual([[VIEW_MODE_BOARD]]);
      });
    });

    describe('when another view mode is clicked', () => {
      let dismiss;

      beforeEach(() => {
        dismiss = jest.fn();
        createComponent({ props: { showBoardPopover: true }, dismisserProps: { dismiss } });
        findIconButton(VIEW_MODE_LIST).vm.$emit('click');
      });

      it('keeps the callout', () => {
        expect(dismiss).not.toHaveBeenCalled();
      });
    });

    describe('when the popover is not shown', () => {
      let dismiss;

      beforeEach(() => {
        dismiss = jest.fn();
        createComponent({ dismisserProps: { dismiss } });
        findIconButton(VIEW_MODE_BOARD).vm.$emit('click');
      });

      it('does not dismiss the callout', () => {
        expect(dismiss).not.toHaveBeenCalled();
      });
    });
  });

  describe('board view popover after the end date', () => {
    useFakeDate(2027, 0, 2);

    it('is hidden', () => {
      createComponent({ props: { showBoardPopover: true } });

      expect(wrapper.findComponent(WorkItemBoardViewPopover).exists()).toBe(false);
    });
  });
});
