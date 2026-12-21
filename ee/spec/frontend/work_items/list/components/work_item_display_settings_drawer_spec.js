import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import {
  DISPLAY_SETTINGS_PAGE_GROUP_BY,
  VIEW_MODE_LIST,
  VIEW_MODE_BOARD,
} from '~/work_items/constants';
import WorkItemDisplaySettingsDrawer from '~/work_items/list/components/work_item_display_settings_drawer.vue';
import WorkItemDisplaySettingsEmptyGroups from '~/work_items/list/components/work_item_display_settings_empty_groups.vue';

// Pin this to the EE view modes regardless of which alias environment the suite runs under
// — the CE/EE difference itself is covered by view_modes_spec.js.
jest.mock('ee_else_ce/work_items/view_modes', () => jest.requireActual('ee/work_items/view_modes'));

const DEFAULT_PROPS = {
  isSignedIn: true,
  open: false,
  fullPath: 'gitlab-org/gitlab',
  workItemTypeId: 'gid://gitlab/WorkItems::Type/8',
  viewMode: VIEW_MODE_LIST,
};

describe('WorkItemDisplaySettingsDrawer (EE)', () => {
  let wrapper;

  const findGroupByRow = () => wrapper.findByTestId('group-by-row');
  const findEmptyGroups = () => wrapper.findComponent(WorkItemDisplaySettingsEmptyGroups);

  const createComponent = ({ props = {} } = {}) => {
    wrapper = shallowMountExtended(WorkItemDisplaySettingsDrawer, {
      propsData: {
        ...DEFAULT_PROPS,
        isBoardEnabled: true,
        ...props,
      },
    });
  };

  describe('group by section', () => {
    describe('when the board is not enabled', () => {
      beforeEach(() => {
        createComponent({ props: { viewMode: VIEW_MODE_BOARD, isBoardEnabled: false } });
      });

      it('does not render the group by row', () => {
        expect(findGroupByRow().exists()).toBe(false);
      });
    });

    it('renders the group by row with the current strategy label in board view mode', () => {
      createComponent({ props: { viewMode: VIEW_MODE_BOARD } });

      expect(findGroupByRow().text()).toContain('Status');
    });

    describe('when the row is clicked', () => {
      beforeEach(async () => {
        createComponent({ props: { viewMode: VIEW_MODE_BOARD } });
        await findGroupByRow().trigger('click');
      });

      it('emits page-change with groupBy', () => {
        expect(wrapper.emitted('page-change')).toEqual([[DISPLAY_SETTINGS_PAGE_GROUP_BY]]);
      });
    });
  });

  describe('empty groups section', () => {
    describe('when the board is not enabled', () => {
      beforeEach(() => {
        createComponent({ props: { viewMode: VIEW_MODE_BOARD, isBoardEnabled: false } });
      });

      it('does not render the row', () => {
        expect(findEmptyGroups().exists()).toBe(false);
      });
    });

    it('renders the row with respective props in board view mode', () => {
      const namespacePreferences = { showEmptyGroups: false };
      createComponent({
        props: {
          viewMode: VIEW_MODE_BOARD,
          namespacePreferences,
        },
      });

      expect(findEmptyGroups().props()).toMatchObject({ namespacePreferences });
    });

    describe('when the row emits updates', () => {
      let payload;

      beforeEach(() => {
        createComponent({ props: { viewMode: VIEW_MODE_BOARD } });
        payload = { showEmptyGroups: false };
        findEmptyGroups().vm.$emit('update-settings', payload);
      });

      it('re-emits update-settings', () => {
        expect(wrapper.emitted('update-settings')).toEqual([[payload]]);
      });
    });
  });
});
