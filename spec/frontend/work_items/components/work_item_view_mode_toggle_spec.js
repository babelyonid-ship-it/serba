import { GlButtonGroup } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { VIEW_MODE_LIST, VIEW_MODE_TABLE } from '~/work_items/constants';
import WorkItemViewModeToggle from '~/work_items/components/work_item_view_mode_toggle.vue';

// Pin this to the CE view modes regardless of which alias environment the suite runs
// under (FOSS_ONLY or not) — the CE/EE difference itself is covered by view_modes_spec.js.
jest.mock('ee_else_ce/work_items/view_modes', () => jest.requireActual('~/work_items/view_modes'));

describe('WorkItemViewModeToggle', () => {
  let wrapper;

  const findToggles = () => wrapper.findAllComponents(GlButtonGroup);
  const findIconButton = (viewMode) => wrapper.findComponentByTestId(`view-mode-icon-${viewMode}`);

  const createComponent = ({ props = {}, provide = {} } = {}) => {
    wrapper = shallowMountExtended(WorkItemViewModeToggle, {
      propsData: {
        viewMode: VIEW_MODE_LIST,
        ...props,
      },
      provide: {
        glFeatures: { planningViewTable: false },
        ...provide,
      },
    });
  };

  describe('when the table view mode is disabled', () => {
    beforeEach(() => {
      createComponent();
    });

    it('does not render', () => {
      expect(findToggles()).toHaveLength(0);
    });
  });

  describe('when planningViewTable feature flag is enabled', () => {
    beforeEach(() => {
      createComponent({ provide: { glFeatures: { planningViewTable: true } } });
    });

    it('renders a single icon-only button group', () => {
      expect(findToggles()).toHaveLength(1);
      expect(findToggles().at(0).classes()).not.toContain('@md/panel:gl-hidden');
      expect(findToggles().at(0).text()).toBe('');
    });

    it.each`
      viewMode           | icon       | label
      ${VIEW_MODE_LIST}  | ${'rows'}  | ${'List'}
      ${VIEW_MODE_TABLE} | ${'table'} | ${'Table'}
    `(
      'renders $label as a $icon icon-only button labelled for assistive tech',
      ({ viewMode, icon, label }) => {
        expect(findIconButton(viewMode).props('icon')).toBe(icon);
        expect(findIconButton(viewMode).attributes('aria-label')).toBe(label);
        expect(findIconButton(viewMode).attributes('title')).toBe(label);
      },
    );

    it('marks the list view mode as pressed and selected by default', () => {
      expect(findIconButton(VIEW_MODE_LIST).props('selected')).toBe(true);
      expect(findIconButton(VIEW_MODE_LIST).attributes('aria-pressed')).toBe('true');
      expect(findIconButton(VIEW_MODE_TABLE).props('selected')).toBe(false);
      expect(findIconButton(VIEW_MODE_TABLE).attributes('aria-pressed')).toBe('false');
    });

    it('emits toggle-view-mode with the clicked value', () => {
      findIconButton(VIEW_MODE_TABLE).vm.$emit('click');

      expect(wrapper.emitted('toggle-view-mode')).toEqual([[VIEW_MODE_TABLE]]);
    });

    describe('when the current view mode is table', () => {
      beforeEach(() => {
        createComponent({
          props: { viewMode: VIEW_MODE_TABLE },
          provide: { glFeatures: { planningViewTable: true } },
        });
      });

      it('marks that view mode as pressed and selected', () => {
        expect(findIconButton(VIEW_MODE_TABLE).props('selected')).toBe(true);
        expect(findIconButton(VIEW_MODE_TABLE).attributes('aria-pressed')).toBe('true');
        expect(findIconButton(VIEW_MODE_LIST).props('selected')).toBe(false);
        expect(findIconButton(VIEW_MODE_LIST).attributes('aria-pressed')).toBe('false');
      });

      describe('when list is clicked', () => {
        beforeEach(() => {
          findIconButton(VIEW_MODE_LIST).vm.$emit('click');
        });

        it('emits toggle-view-mode with list', () => {
          expect(wrapper.emitted('toggle-view-mode')).toEqual([[VIEW_MODE_LIST]]);
        });
      });
    });
  });
});
