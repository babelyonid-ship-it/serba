import { nextTick } from 'vue';
import { GlDrawer, GlFormCheckbox } from '@gitlab/ui';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { getContentWrapperHeight } from '~/lib/utils/dom_utils';
import { DRAWER_Z_INDEX } from '~/lib/utils/constants';
import AccessLevelsDrawer from '~/projects/settings/branch_rules/components/access_levels_drawer.vue';
import {
  allowedToMergeDrawerProps,
  editRuleData,
  editRuleDataNoOne,
  customRolesMock,
} from 'ee_else_ce_jest/projects/settings/branch_rules/components/mock_data';

jest.mock('~/lib/utils/dom_utils', () => ({ getContentWrapperHeight: jest.fn() }));

const TEST_HEADER_HEIGHT = '123px';

describe('Edit Access Levels Drawer', () => {
  let wrapper;

  const findDrawer = () => wrapper.findComponent(GlDrawer);
  const findCancelButton = () => wrapper.findComponentByTestId('cancel-btn');
  const findHeader = () => wrapper.find('h2');
  const findSaveButton = () => wrapper.findComponentByTestId('save-allowed-to-merge');
  const findCheckboxes = () => wrapper.findAllComponents(GlFormCheckbox);
  const findAdministratorsCheckbox = () => wrapper.findComponentByTestId('admins-role-checkbox');
  const findMaintainersCheckbox = () => wrapper.findComponentByTestId('maintainers-role-checkbox');
  const findDevelopersAndMaintainersCheckbox = () =>
    wrapper.findComponentByTestId('developers-role-checkbox');
  const findNoOneCheckbox = () => wrapper.findComponentByTestId('no-one-role-checkbox');

  const createComponent = (props = allowedToMergeDrawerProps) => {
    wrapper = shallowMountExtended(AccessLevelsDrawer, {
      propsData: {
        ...props,
      },
    });
  };

  beforeEach(() => {
    window.gon.dot_com = false;
    getContentWrapperHeight.mockReturnValue(TEST_HEADER_HEIGHT);
    createComponent();
  });

  describe('rendering', () => {
    it('renders the correct title', () => {
      expect(findHeader().text()).toBe('Edit allowed to merge');
    });

    it('renders drawer with props', () => {
      expect(findDrawer().props()).toMatchObject({
        open: false,
        headerHeight: TEST_HEADER_HEIGHT,
        zIndex: DRAWER_Z_INDEX,
      });
    });
  });

  describe('when no changes are made', () => {
    it('disables the save button', () => {
      expect(findSaveButton().props('disabled')).toBe(true);
    });
  });

  describe('when save button is clicked', () => {
    beforeEach(() => {
      findSaveButton().vm.$emit('click');
    });

    it('emits an edit rule event', () => {
      expect(wrapper.emitted('edit-rule')).toHaveLength(1);
    });
  });

  describe('when cancel button is clicked', () => {
    beforeEach(() => {
      findCancelButton().vm.$emit('click');
    });

    it('emits a close event', () => {
      expect(wrapper.emitted('close')).toHaveLength(1);
    });
  });

  it('renders checkboxes with expected text', () => {
    expect(findCheckboxes()).toHaveLength(4);
    expect(findAdministratorsCheckbox().text()).toBe('Administrators');
    expect(findMaintainersCheckbox().text()).toBe('Maintainers');
    expect(findDevelopersAndMaintainersCheckbox().text()).toBe('Developers and Maintainers');
    expect(findNoOneCheckbox().text()).toBe('No one');
  });

  it('emits expected data', () => {
    findAdministratorsCheckbox().vm.$emit('input', true);
    findMaintainersCheckbox().vm.$emit('input', true);
    findDevelopersAndMaintainersCheckbox().vm.$emit('input', true);
    findSaveButton().vm.$emit('click');

    expect(wrapper.emitted('edit-rule')).toHaveLength(1);
    expect(wrapper.emitted('edit-rule')[0][0]).toEqual(editRuleData);
  });

  describe('when `No one` is selected', () => {
    beforeEach(async () => {
      createComponent({ ...allowedToMergeDrawerProps, roles: [30, 40, 60], isOpen: true });
      findNoOneCheckbox().vm.$emit('input', true);
      await nextTick();
    });

    it('sets other access level checkboxes to false', () => {
      expect(findAdministratorsCheckbox().attributes('checked')).toBeUndefined();
      expect(findMaintainersCheckbox().attributes('checked')).toBeUndefined();
      expect(findDevelopersAndMaintainersCheckbox().attributes('checked')).toBeUndefined();
      expect(findNoOneCheckbox().attributes('checked')).toBe('true');
    });
  });

  describe('when `No one` is initially selected', () => {
    beforeEach(() => {
      createComponent({ ...allowedToMergeDrawerProps, roles: [0], isOpen: true });
    });

    it('unchecks `No one` after selecting another role', async () => {
      findAdministratorsCheckbox().vm.$emit('input', true);
      await nextTick();

      expect(findNoOneCheckbox().attributes('checked')).toBeUndefined();
      expect(findAdministratorsCheckbox().attributes('checked')).toBe('true');
    });
  });

  describe('when all roles are checked', () => {
    beforeEach(() => {
      findAdministratorsCheckbox().vm.$emit('input', true);
      findMaintainersCheckbox().vm.$emit('input', true);
      findDevelopersAndMaintainersCheckbox().vm.$emit('input', true);
      findNoOneCheckbox().vm.$emit('input', true);
    });

    it('sends `No one` as a role', () => {
      findSaveButton().vm.$emit('click');
      expect(wrapper.emitted('edit-rule')).toHaveLength(1);
      expect(wrapper.emitted('edit-rule')[0][0]).toEqual(editRuleDataNoOne);
    });
  });

  describe('for dot_com', () => {
    beforeEach(() => {
      gon.dot_com = true;
      getContentWrapperHeight.mockReturnValue(TEST_HEADER_HEIGHT);
      createComponent();
    });

    it('does not render a checkbox for Administrators', () => {
      expect(findCheckboxes()).toHaveLength(3);
      expect(findAdministratorsCheckbox().exists()).toBe(false);
    });
  });

  describe('save button with an empty selection', () => {
    const minimalProps = {
      isLoading: false,
      isOpen: false,
      title: 'Edit allowed to merge',
      roles: [],
      users: [],
      groups: [],
      deployKeys: [],
    };

    const findEmptySelectionHint = () => wrapper.findByTestId('empty-selection-hint');
    const findCheckbox = (name) => wrapper.findByRole('checkbox', { name });

    const createFullComponent = async (props = {}) => {
      wrapper = mountExtended(AccessLevelsDrawer, {
        propsData: { ...minimalProps, ...props },
        stubs: { ItemsSelector: true },
      });

      await wrapper.setProps({ isOpen: true });
    };

    describe('when every role is cleared', () => {
      beforeEach(async () => {
        await createFullComponent({ roles: [30] });
        await findCheckbox('Developers and Maintainers').setChecked(false);
      });

      it('disables the save button', () => {
        expect(findSaveButton().props('disabled')).toBe(true);
      });

      it('explains why and links the hint to the save button', () => {
        expect(findEmptySelectionHint().text()).toBe(
          'Select at least one access level, or select No one.',
        );
        expect(findSaveButton().attributes('aria-describedby')).toBe(
          findEmptySelectionHint().attributes('id'),
        );
      });
    });

    describe('when nothing has been changed', () => {
      beforeEach(() => createFullComponent());

      it('does not show the hint or link the save button to it', () => {
        expect(findEmptySelectionHint().exists()).toBe(false);
        expect(findSaveButton().attributes('aria-describedby')).toBeUndefined();
      });
    });

    it.each`
      selection         | props                           | select
      ${'a role'}       | ${{}}                           | ${() => findCheckbox('Maintainers').setChecked(true)}
      ${'No one'}       | ${{}}                           | ${() => findCheckbox('No one').setChecked(true)}
      ${'a deploy key'} | ${{ isPushAccessLevels: true }} | ${() => wrapper.findComponentByTestId('deploy-keys-selector').vm.$emit('change', [{ id: 1 }])}
    `('is enabled with $selection as the only selection', async ({ props, select }) => {
      await createFullComponent(props);
      await select();

      expect(findSaveButton().props('disabled')).toBe(false);
      expect(findEmptySelectionHint().exists()).toBe(false);
    });

    it('is disabled again after the last selection is cleared', async () => {
      await createFullComponent();
      await findCheckbox('Maintainers').setChecked(true);

      expect(findSaveButton().props('disabled')).toBe(false);

      await findCheckbox('Maintainers').setChecked(false);

      expect(findSaveButton().props('disabled')).toBe(true);
    });
  });

  describe('custom role selection', () => {
    // Minimal props: no users/groups/deployKeys so the emitted payload only
    // contains what each test explicitly sets.
    const minimalProps = {
      isLoading: false,
      isOpen: false,
      title: 'Edit allowed to merge',
      roles: [],
      users: [],
      groups: [],
      deployKeys: [],
    };

    // savedMemberRoles: GlobalID form as returned by the EE GraphQL query.
    // Reuse the shared fixture (id + name only — the fields the CE drawer cares about).
    const savedMemberRoles = customRolesMock.map(({ id, name }) => ({ id, name }));

    const openDrawer = async () => {
      wrapper.setProps({ isOpen: true });
      await nextTick();
    };

    describe('when custom roles are selected', () => {
      beforeEach(async () => {
        createComponent(minimalProps);
        // handleCustomRolesSelected is the slot's on-change handler; calling it
        // directly is the only way to drive the ee-custom-roles slot in shallowMount.
        wrapper.vm.handleCustomRolesSelected([1, 2]);
        await nextTick();

        findSaveButton().vm.$emit('click');
      });

      it('includes memberRoleId entries in the `edit-rule` payload', () => {
        expect(wrapper.emitted('edit-rule')[0][0]).toEqual(
          expect.arrayContaining([
            { memberRoleId: 'gid://gitlab/MemberRole/1' },
            { memberRoleId: 'gid://gitlab/MemberRole/2' },
          ]),
        );
      });
    });

    it('places memberRoleId entries before plain accessLevel entries in the payload', async () => {
      createComponent(minimalProps);
      wrapper.vm.handleCustomRolesSelected([1]);
      findMaintainersCheckbox().vm.$emit('input', true);
      await nextTick();

      findSaveButton().vm.$emit('click');

      const emitted = wrapper.emitted('edit-rule')[0][0];
      expect(emitted.findIndex((e) => e.memberRoleId !== undefined)).toBeLessThan(
        emitted.findIndex((e) => e.accessLevel !== undefined),
      );
    });

    it('does not include a plain accessLevel for a custom-role-only selection', async () => {
      createComponent(minimalProps);
      wrapper.vm.handleCustomRolesSelected([1]);
      await nextTick();

      findSaveButton().vm.$emit('click');

      expect(wrapper.emitted('edit-rule')[0][0]).toEqual([
        { memberRoleId: 'gid://gitlab/MemberRole/1' },
      ]);
    });

    describe('when drawer opens', () => {
      beforeEach(async () => {
        createComponent({ ...minimalProps, memberRoles: savedMemberRoles });
        await openDrawer();

        findSaveButton().vm.$emit('click');
      });

      it('preselects saved custom roles from memberRoles prop', () => {
        expect(wrapper.emitted('edit-rule')[0][0]).toEqual(
          expect.arrayContaining([
            { memberRoleId: 'gid://gitlab/MemberRole/1' },
            { memberRoleId: 'gid://gitlab/MemberRole/2' },
          ]),
        );
      });
    });

    describe('when No one is selected', () => {
      beforeEach(async () => {
        createComponent({ ...minimalProps, memberRoles: savedMemberRoles });
        await openDrawer();

        // Emit both `input` (v-model) and `change` (@change handler) to fully simulate a checkbox click.
        findNoOneCheckbox().vm.$emit('input', true);
        findNoOneCheckbox().vm.$emit('change', true);
        await nextTick();

        findSaveButton().vm.$emit('click');
      });

      it('clears custom role selection', () => {
        const emitted = wrapper.emitted('edit-rule')[0][0];
        expect(emitted.some((e) => e.memberRoleId !== undefined)).toBe(false);
        expect(emitted).toEqual([{ accessLevel: 0 }]);
      });
    });

    describe('when drawer is reopened after deselection', () => {
      beforeEach(async () => {
        createComponent({ ...minimalProps, memberRoles: savedMemberRoles });
        await openDrawer();

        wrapper.vm.handleCustomRolesSelected([]);
        await nextTick();

        wrapper.setProps({ isOpen: false });
        await nextTick();
        await openDrawer();

        findSaveButton().vm.$emit('click');
      });

      it('restores saved custom roles', () => {
        expect(wrapper.emitted('edit-rule')[0][0]).toEqual(
          expect.arrayContaining([
            { memberRoleId: 'gid://gitlab/MemberRole/1' },
            { memberRoleId: 'gid://gitlab/MemberRole/2' },
          ]),
        );
      });
    });
  });
});
