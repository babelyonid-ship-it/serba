import { GlDrawer } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { assertProps } from 'helpers/assert_props';
import {
  DISPLAY_SETTINGS_PAGE_GROUP_BY,
  DISPLAY_SETTINGS_PAGE_ROOT,
  VIEW_MODE_LIST,
  VIEW_MODE_BOARD,
} from '~/work_items/constants';
import WorkItemDisplaySettingsDrawer from '~/work_items/list/components/work_item_display_settings_drawer.vue';
import WorkItemDisplaySettingsSort from '~/work_items/list/components/work_item_display_settings_sort.vue';
import WorkItemDisplaySettingsMetadata from '~/work_items/list/components/work_item_display_settings_metadata.vue';
import WorkItemDisplaySettingsUserPreferences from '~/work_items/list/components/work_item_display_settings_user_preferences.vue';
import WorkItemDisplaySettingsGroupBy from '~/work_items/list/components/work_item_display_settings_group_by.vue';
import WorkItemDisplaySettingsEmptyGroups from '~/work_items/list/components/work_item_display_settings_empty_groups.vue';

// Pin this to the CE view modes regardless of which alias environment the suite runs
// under (FOSS_ONLY or not) — the CE/EE difference itself is covered by view_modes_spec.js.
jest.mock('ee_else_ce/work_items/view_modes', () => jest.requireActual('~/work_items/view_modes'));

const SORT_OPTIONS = [
  {
    id: 1,
    title: 'Created date',
    sortDirection: { ascending: 'CREATED_ASC', descending: 'CREATED_DESC' },
  },
];

const DEFAULT_PROPS = {
  isSignedIn: true,
  open: false,
  fullPath: 'gitlab-org/gitlab',
  workItemTypeId: 'gid://gitlab/WorkItems::Type/8',
  viewMode: VIEW_MODE_LIST,
};

describe('WorkItemDisplaySettingsDrawer', () => {
  let wrapper;

  const findDrawer = () => wrapper.findComponent(GlDrawer);
  const findSort = () => wrapper.findComponent(WorkItemDisplaySettingsSort);
  const findMetadata = () => wrapper.findComponent(WorkItemDisplaySettingsMetadata);
  const findUserPreferences = () => wrapper.findComponent(WorkItemDisplaySettingsUserPreferences);
  const findGroupByRow = () => wrapper.findByTestId('group-by-row');
  const findGroupByBackButton = () => wrapper.findComponentByTestId('group-by-back-button');
  const findGroupBy = () => wrapper.findComponent(WorkItemDisplaySettingsGroupBy);
  const findEmptyGroups = () => wrapper.findComponent(WorkItemDisplaySettingsEmptyGroups);
  const findTitle = () => wrapper.find('h2');

  const createComponent = ({ props = {} } = {}) => {
    wrapper = shallowMountExtended(WorkItemDisplaySettingsDrawer, {
      propsData: {
        ...DEFAULT_PROPS,
        ...props,
      },
    });
  };

  it.each([
    WorkItemDisplaySettingsDrawer,
    WorkItemDisplaySettingsMetadata,
    WorkItemDisplaySettingsUserPreferences,
  ])('requires sign-in state in $name', (component) => {
    const { isSignedIn, ...props } = DEFAULT_PROPS;

    expect(() => assertProps(component, props)).toThrow('Missing required prop: "isSignedIn"');
  });

  it('passes the open prop through to GlDrawer', () => {
    createComponent({ props: { open: true } });

    expect(findDrawer().props('open')).toBe(true);
  });

  describe('when GlDrawer emits close', () => {
    beforeEach(() => {
      createComponent({ props: { open: true } });
      findDrawer().vm.$emit('close');
    });

    it('emits close', () => {
      expect(wrapper.emitted('close')).toHaveLength(1);
    });
  });

  describe('sort section', () => {
    describe('when sortOptions is empty', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render', () => {
        expect(findSort().exists()).toBe(false);
      });
    });

    it('passes sortOptions and sortKey to the sort component', () => {
      createComponent({
        props: { sortOptions: SORT_OPTIONS, sortKey: 'CREATED_DESC' },
      });

      expect(findSort().props()).toMatchObject({
        sortOptions: SORT_OPTIONS,
        sortKey: 'CREATED_DESC',
      });
    });

    describe('when the sort component emits sort', () => {
      beforeEach(() => {
        createComponent({
          props: { sortOptions: SORT_OPTIONS, sortKey: 'CREATED_DESC' },
        });
        findSort().vm.$emit('sort', 'CREATED_ASC');
      });

      it('re-emits sort', () => {
        expect(wrapper.emitted('sort')).toEqual([['CREATED_ASC']]);
      });
    });
  });

  describe('display settings metadata section', () => {
    it.each([true, false])('passes isSignedIn=%s to the metadata component', (isSignedIn) => {
      const namespacePreferences = { hiddenMetadataKeys: ['weight'] };
      createComponent({
        props: {
          namespacePreferences,
          isServiceDeskList: false,
          isSignedIn,
        },
      });

      expect(findMetadata().props()).toMatchObject({
        namespacePreferences,
        isServiceDeskList: false,
        isSignedIn,
      });
    });

    describe('when the metadata component emits updates', () => {
      let payload;

      beforeEach(() => {
        createComponent();
        payload = { hiddenMetadataKeys: ['weight'] };
        findMetadata().vm.$emit('update-settings', payload);
      });

      it('re-emits update-settings', () => {
        expect(wrapper.emitted('update-settings')).toEqual([[payload]]);
      });
    });
  });

  describe('user preferences section', () => {
    it('renders the user preferences component with respective props', () => {
      const commonPreferences = { shouldOpenItemsInSidePanel: false };
      createComponent({
        props: { commonPreferences, isSavedView: true, isSignedIn: false },
      });

      expect(findUserPreferences().props()).toMatchObject({
        commonPreferences,
        fullPath: 'gitlab-org/gitlab',
        isSavedView: true,
        isSignedIn: false,
        workItemTypeId: 'gid://gitlab/WorkItems::Type/8',
      });
    });

    it('re-emits update-common-settings from the user preferences component', () => {
      createComponent();

      const payload = { shouldOpenItemsInSidePanel: false };
      findUserPreferences().vm.$emit('update-common-settings', payload);

      expect(wrapper.emitted('update-common-settings')).toEqual([[payload]]);
    });
  });

  describe('group by section', () => {
    it('does not render the group by row outside board view mode', () => {
      createComponent({ props: { viewMode: VIEW_MODE_LIST } });

      expect(findGroupByRow().exists()).toBe(false);
    });

    // The board is off unless the parent enables it. See ee/spec for the board-enabled cases.
    it('does not render the group by row in board view mode', () => {
      createComponent({ props: { viewMode: VIEW_MODE_BOARD } });

      expect(findGroupByRow().exists()).toBe(false);
    });

    describe('when the back button is clicked', () => {
      beforeEach(async () => {
        createComponent({
          props: { viewMode: VIEW_MODE_BOARD, page: DISPLAY_SETTINGS_PAGE_GROUP_BY },
        });
        await findGroupByBackButton().vm.$emit('click');
      });

      it('emits page-change with root', () => {
        expect(wrapper.emitted('page-change')).toEqual([[DISPLAY_SETTINGS_PAGE_ROOT]]);
      });
    });

    describe('when the page prop is the group by page', () => {
      beforeEach(() => {
        createComponent({
          props: {
            viewMode: VIEW_MODE_BOARD,
            fullPath: 'gitlab-org/gitlab',
            page: DISPLAY_SETTINGS_PAGE_GROUP_BY,
          },
        });
      });

      it('renders the group by sub-page', () => {
        expect(findTitle().text()).toBe('Group by');
        expect(findGroupBy().props('fullPath')).toBe('gitlab-org/gitlab');
        expect(findMetadata().exists()).toBe(false);
        expect(findSort().exists()).toBe(false);
      });
    });

    describe('when the list can be grouped', () => {
      it.each`
        listGroupBy | label
        ${'none'}   | ${'None'}
        ${'status'} | ${'Status'}
      `('renders the group by row with $label above sort', ({ listGroupBy, label }) => {
        createComponent({
          props: {
            viewMode: VIEW_MODE_LIST,
            canGroupList: true,
            listGroupBy,
            sortOptions: [{ value: 'CREATED_DESC', text: 'Created date' }],
          },
        });

        const children = [...findGroupByRow().element.parentElement.children];

        expect(findGroupByRow().text()).toContain(label);
        expect(children.indexOf(findGroupByRow().element)).toBeLessThan(
          children.indexOf(findSort().element),
        );
      });

      it('lets the group by page select none and re-emits group-by-change', () => {
        createComponent({
          props: {
            viewMode: VIEW_MODE_LIST,
            canGroupList: true,
            listGroupBy: 'status',
            page: DISPLAY_SETTINGS_PAGE_GROUP_BY,
          },
        });

        expect(findGroupBy().props()).toMatchObject({
          canSelectNone: true,
          selectedGroupBy: 'status',
        });

        findGroupBy().vm.$emit('group-by-change', 'none');

        expect(wrapper.emitted('group-by-change')).toEqual([['none']]);
      });
    });

    it('renders whichever page the page prop changes to, since the parent owns it', async () => {
      createComponent({ props: { open: true, viewMode: VIEW_MODE_BOARD } });

      expect(findTitle().text()).toBe('Display options');

      await wrapper.setProps({ page: DISPLAY_SETTINGS_PAGE_GROUP_BY });

      expect(findTitle().text()).toBe('Group by');
      expect(findGroupBy().exists()).toBe(true);

      await wrapper.setProps({ page: DISPLAY_SETTINGS_PAGE_ROOT });

      expect(findTitle().text()).toBe('Display options');
      expect(findGroupBy().exists()).toBe(false);
    });
  });

  describe('empty groups section', () => {
    it('does not render the row outside board view mode', () => {
      createComponent({ props: { viewMode: VIEW_MODE_LIST } });

      expect(findEmptyGroups().exists()).toBe(false);
    });

    // The board is off unless the parent enables it. See ee/spec for the board-enabled cases.
    it('does not render the row in board view mode', () => {
      createComponent({ props: { viewMode: VIEW_MODE_BOARD } });

      expect(findEmptyGroups().exists()).toBe(false);
    });

    describe.each`
      listGroupBy | shown
      ${'none'}   | ${false}
      ${'status'} | ${true}
    `('when the list is grouped by $listGroupBy', ({ listGroupBy, shown }) => {
      beforeEach(() => {
        createComponent({ props: { viewMode: VIEW_MODE_LIST, canGroupList: true, listGroupBy } });
      });

      it('renders the row according to the grouping', () => {
        expect(findEmptyGroups().exists()).toBe(shown);
      });
    });
  });
});
